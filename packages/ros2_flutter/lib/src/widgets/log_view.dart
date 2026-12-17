import 'dart:async';

// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import 'common.dart';

/// One line of `/rosout`: the fields of `rcl_interfaces/Log` a person reads.
@immutable
class RosLogLine {
  RosLogLine.fromJson(Map<String, Object?> json)
      : time = Field.asMessage(json['stamp'], RosTime.fromJson).toDateTime(),
        level = Field.intAt(json, 'level'),
        node = Field.stringAt(json, 'name'),
        message = Field.stringAt(json, 'msg');

  final DateTime time;

  /// `rcl_interfaces/Log` levels: 10 debug, 20 info, 30 warn, 40 error,
  /// 50 fatal.
  final int level;
  final String node, message;
}

/// Collects `/rosout` for as long as it lives, keeping the newest [keep].
///
/// Owned by the app, above the page that shows it, so lines keep arriving
/// while another page is open. Dispose it to unsubscribe.
class RosLogStore extends ChangeNotifier {
  RosLogStore(Ros2Client client, {this.topic = '/rosout', this.keep = 2000}) {
    _sub = client
        .subscribeJson(topic, type: 'rcl_interfaces/msg/Log')
        .listen((message) {
      lines.add(RosLogLine.fromJson(message.data));
      if (lines.length > keep) lines.removeRange(0, lines.length - keep);
      notifyListeners();
    });
  }

  final String topic;
  final int keep;
  late final StreamSubscription<JsonMessage> _sub;

  /// Oldest first.
  final lines = <RosLogLine>[];

  void clear() {
    lines.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}

/// A [RosLogStore]'s lines, newest first, filtered by level and by text in
/// the node name or message.
class RosLogView extends StatefulWidget {
  const RosLogView({required this.store, this.minLevel = 20, super.key});

  final RosLogStore store;

  /// The lowest level shown at first: 20, info.
  final int minLevel;

  @override
  State<RosLogView> createState() => _RosLogViewState();
}

class _RosLogViewState extends State<RosLogView> {
  late var _minLevel = widget.minLevel;
  var _filter = '';

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Filter by node or text',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _filter = v.toLowerCase()),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _minLevel,
                  underline: const SizedBox(),
                  items: const [
                    DropdownMenuItem(value: 10, child: Text('Debug')),
                    DropdownMenuItem(value: 20, child: Text('Info')),
                    DropdownMenuItem(value: 30, child: Text('Warn')),
                    DropdownMenuItem(value: 40, child: Text('Error')),
                  ],
                  onChanged: (v) => setState(() => _minLevel = v ?? _minLevel),
                ),
                IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.store.clear,
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.store,
              builder: (context, _) {
                final lines = [
                  for (final l in widget.store.lines.reversed)
                    if (l.level >= _minLevel &&
                        (_filter.isEmpty ||
                            l.node.toLowerCase().contains(_filter) ||
                            l.message.toLowerCase().contains(_filter)))
                      l,
                ];
                if (lines.isEmpty) {
                  return RosEmptyMessage(
                    widget.store.lines.isEmpty
                        ? 'Nothing on ${widget.store.topic} yet'
                        : 'No lines match',
                  );
                }
                // Newest first, so a new line never moves what is being read
                // off the bottom.
                return ListView.builder(
                  itemCount: lines.length,
                  itemBuilder: (context, i) => _LogRow(lines[i]),
                );
              },
            ),
          ),
        ],
      );
}

class _LogRow extends StatelessWidget {
  const _LogRow(this.line);
  final RosLogLine line;

  @override
  Widget build(BuildContext context) {
    final colors = RosStatusColors.of(context);
    final color = switch (line.level) {
      >= 40 => colors.error,
      >= 30 => colors.warn,
      _ => colors.muted,
    };
    final time = line.time.toIso8601String();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: SelectableText.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${time.substring(11, 23)}  ${line.node}\n',
              style: rosTabularFigures.copyWith(color: color, fontSize: 12),
            ),
            TextSpan(
              text: line.message,
              style: TextStyle(
                fontSize: 13.5,
                color: line.level >= 30
                    ? color
                    : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
