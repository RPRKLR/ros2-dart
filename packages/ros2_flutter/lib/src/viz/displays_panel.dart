// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../widgets/common.dart';
import '../widgets/topic_picker.dart';
import 'display.dart';
import 'scene.dart';

Color _levelColor(RosStatusColors colors, VizLevel level) => switch (level) {
      VizLevel.off || VizLevel.waiting => colors.muted,
      VizLevel.ok => colors.ok,
      VizLevel.warn => colors.warn,
      VizLevel.error => colors.error,
    };

/// A [VizScene]'s displays with their live status, and their settings:
/// add, hide, remove, choose a topic, rate-limit, and each display's options.
class RosDisplaysPanel extends StatelessWidget {
  const RosDisplaysPanel({required this.scene, this.defaults, super.key});

  final VizScene scene;

  /// What "Reset" restores; `defaultVizDisplays` if not given.
  final List<VizDisplay> Function()? defaults;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: scene,
        builder: (context, _) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Displays',
                      style: Theme.of(context).textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  // A long frame name shortens rather than pushing the
                  // buttons off the panel.
                  Flexible(child: _FrameMenu(scene: scene)),
                  IconButton(
                    tooltip: 'Add a display',
                    icon: const Icon(Icons.add),
                    onPressed: () => _add(context),
                  ),
                  PopupMenuButton<void>(
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        onTap: () => scene.reset(defaults?.call()),
                        child: const Text('Reset to the default displays'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  for (final display in scene.displays)
                    _DisplayTile(
                      key: ObjectKey(display),
                      scene: scene,
                      display: display,
                    ),
                ],
              ),
            ),
          ],
        ),
      );

  Future<void> _add(BuildContext context) async {
    final topic = await showRosTopicPicker(
      context,
      client: scene.client,
      title: 'Add a display for',
      accepts: (type) => VizDisplayKind.forType(type, scene.kinds) != null,
    );
    final kind =
        topic == null ? null : VizDisplayKind.forType(topic.type, scene.kinds);
    if (topic == null || kind == null) return;
    scene.add(
      kind.create()
        ..name = topic.name
        ..topic = topic.name
        ..type = topic.type
        ..maxRate = kind.defaultMaxRate,
    );
  }
}

class _FrameMenu extends StatelessWidget {
  const _FrameMenu({required this.scene});
  final VizScene scene;

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        tooltip: 'Fixed frame',
        // An empty value stands for automatic: a menu reports null as cancel.
        onSelected: (v) => scene.setFrame(v.isEmpty ? null : v),
        itemBuilder: (_) => [
          CheckedPopupMenuItem(
            value: '',
            checked: scene.chosenFrame == null,
            child: const Text('Automatic'),
          ),
          for (final frame in scene.tf.buffer.frames.toList()..sort())
            CheckedPopupMenuItem(
              value: frame,
              checked: scene.chosenFrame == frame,
              child: Text(frame),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            'Frame: ${scene.chosenFrame ?? 'auto'}',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      );
}

class _DisplayTile extends StatelessWidget {
  const _DisplayTile({required this.scene, required this.display, super.key});
  final VizScene scene;
  final VizDisplay display;

  @override
  Widget build(BuildContext context) => ExpansionTile(
        shape: const Border(),
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(display.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: StreamBuilder(
          stream: Stream<void>.periodic(const Duration(milliseconds: 500)),
          builder: (context, _) {
            final (:level, :text) = display.status;
            return Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: rosTabularFigures.copyWith(
                color: _levelColor(RosStatusColors.of(context), level),
                fontSize: 12,
              ),
            );
          },
        ),
        trailing: Switch(
          value: display.enabled,
          onChanged: (on) => scene.changed(display..enabled = on),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          if (display.needsTopic) ..._topicSettings(context),
          for (final option in display.options)
            _OptionEditor(
                option: option, onChanged: () => scene.changed(display)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => scene.remove(display),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('Remove'),
            ),
          ),
        ],
      );

  List<Widget> _topicSettings(BuildContext context) => [
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(display.topic.isEmpty ? 'Choose a topic' : display.topic),
          subtitle: Text(display.type),
          trailing: const Icon(Icons.edit_outlined, size: 18),
          onTap: () async {
            final topic = await showRosTopicPicker(
              context,
              client: scene.client,
              title: 'Topic for ${display.name}',
              accepts: display.kind.types.contains,
            );
            if (topic == null) return;
            scene.changed(
              display
                ..topic = topic.name
                ..type = topic.type,
              resubscribe: true,
            );
          },
        ),
        _NumberSlider(
          label: 'Rate limit',
          value: display.maxRate,
          min: 0,
          max: 30,
          step: 1,
          format: (v) => v == 0 ? 'none' : '${v.round()} Hz',
          // Each change is a new subscription, so not on every drag step.
          onEnd: (v) => scene.changed(display..maxRate = v, resubscribe: true),
        ),
      ];
}

class _OptionEditor extends StatelessWidget {
  const _OptionEditor({required this.option, required this.onChanged});
  final VizOption<Object> option;
  final VoidCallback onChanged;

  static const _swatches = [
    0xFF4ADE80, 0xFFFFB020, 0xFF38BDF8, 0xFF7CC4FF, //
    0xFFE879F9, 0xFFF472B6, 0xFFFF6B6B, 0xFFFFFFFF,
  ];

  @override
  Widget build(BuildContext context) => switch (option) {
        final VizNumberOption o => _NumberSlider(
            label: o.label,
            value: o.value,
            min: o.min,
            max: o.max,
            step: o.step,
            format: (v) =>
                '${v.toStringAsFixed(o.step < 0.1 || o.step == 0.25 ? 2 : o.step < 1 ? 1 : 0)} ${o.unit}'
                    .trim(),
            onChanged: (v) {
              o.value = v;
              onChanged();
            },
          ),
        final VizSwitchOption o => _Labelled(
            o.label,
            Switch(
              value: o.value,
              onChanged: (v) {
                o.value = v;
                onChanged();
              },
            ),
          ),
        final VizChoiceOption o => _Labelled(
            o.label,
            DropdownButton<String>(
              value: o.value,
              underline: const SizedBox(),
              items: [
                for (final MapEntry(:key, :value) in o.choices.entries)
                  DropdownMenuItem(value: key, child: Text(value)),
              ],
              onChanged: (v) {
                if (v == null) return;
                o.value = v;
                onChanged();
              },
            ),
          ),
        final VizColorOption o => _Labelled(
            o.label,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final c in _swatches)
                  InkWell(
                    onTap: () {
                      o.value = c;
                      onChanged();
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 10,
                      ),
                      child: Container(
                        width: 20,
                        height: 20,
                        decoration: BoxDecoration(
                          color: Color(c),
                          shape: BoxShape.circle,
                          border: Border.all(
                            width: 2,
                            color: o.value == c
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      };
}

class _Labelled extends StatelessWidget {
  const _Labelled(this.label, this.child);
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: RosStatusColors.of(context).muted),
              ),
            ),
            child,
          ],
        ),
      );
}

class _NumberSlider extends StatefulWidget {
  const _NumberSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.format,
    this.onChanged,
    this.onEnd,
  });

  final String label;
  final double value, min, max, step;
  final String Function(double) format;
  final ValueChanged<double>? onChanged, onEnd;

  @override
  State<_NumberSlider> createState() => _NumberSliderState();
}

class _NumberSliderState extends State<_NumberSlider> {
  late double _value = widget.value;

  @override
  void didUpdateWidget(_NumberSlider old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _value = widget.value;
  }

  @override
  Widget build(BuildContext context) => Row(
        children: [
          SizedBox(
            width: 104,
            child: Text(
              widget.label,
              style: TextStyle(color: RosStatusColors.of(context).muted),
            ),
          ),
          Expanded(
            child: Slider(
              value: _value.clamp(widget.min, widget.max),
              min: widget.min,
              max: widget.max,
              divisions: ((widget.max - widget.min) / widget.step).round(),
              onChanged: (v) {
                setState(() => _value = v);
                widget.onChanged?.call(v);
              },
              onChangeEnd: widget.onEnd,
            ),
          ),
          SizedBox(
            width: 56,
            child: Text(
              widget.format(_value),
              textAlign: TextAlign.end,
              style: rosTabularFigures,
            ),
          ),
        ],
      );
}
