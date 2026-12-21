import 'dart:math' as math;

import 'package:flutter/gestures.dart';
// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import '../widgets/common.dart';
import 'displays.dart' show packPoints;
import 'displays_panel.dart';
import 'display.dart';
import 'scene.dart';
import 'scene_canvas.dart';

/// An RViz-like 3D view of a [VizScene]: point clouds, maps and costmaps,
/// paths, poses, markers and tf, in an orbit camera.
///
/// One finger orbits; two pan, pinch to zoom and twist to turn; the mouse
/// wheel zooms. The tools pause the view, follow the robot, switch to a
/// top-down map, and measure on the floor. On a wide screen the displays
/// panel sits beside the view; otherwise a button opens it.
///
/// Drawn on a `Canvas` with no depth buffer: what is drawn later is on top,
/// which in a debugger keeps a path or a robot from hiding inside a cloud.
/// Marker meshes are not drawn, and spheres and cylinders are drawn as boxes.
///
/// Its chips and buttons take their shape from the theme's `chipTheme` and
/// `iconButtonTheme`, and are rounded when those set none.
class RosVizView extends StatefulWidget {
  const RosVizView({
    required this.scene,
    this.overlays = const [],
    this.defaults,
    this.background = const Color(0xFF0D1014),
    this.panelWidth = 340,
    super.key,
  });

  final VizScene scene;

  /// Widgets stacked over the top-left of the view, under the frame banner:
  /// an app's own status chips.
  final List<Widget> overlays;

  /// What the panel's reset restores; see [RosDisplaysPanel.defaults].
  final List<VizDisplay> Function()? defaults;

  /// Dark by default: point clouds are hard to read on a light one.
  final Color background;

  /// The width of the displays panel beside a wide view.
  final double panelWidth;

  @override
  State<RosVizView> createState() => _RosVizViewState();
}

class _RosVizViewState extends State<RosVizView> {
  VizScene get _scene => widget.scene;
  var _measuring = false;
  final _measured = ValueNotifier<List<(double, double)>>(const []);
  Offset? _lastFocal;
  double _lastScale = 1;
  double _lastRotation = 0;

  @override
  void initState() {
    super.initState();
    _scene
      ..active = true
      ..addListener(_sceneChanged);
  }

  @override
  void didUpdateWidget(RosVizView old) {
    super.didUpdateWidget(old);
    if (identical(old.scene, _scene)) return;
    old.scene
      ..removeListener(_sceneChanged)
      ..active = false;
    _scene
      ..active = true
      ..addListener(_sceneChanged);
  }

  /// The pause button follows the scene, which "Live" also resumes.
  void _sceneChanged() => setState(() {});

  @override
  void dispose() {
    _scene
      ..removeListener(_sceneChanged)
      ..active = false;
    _measured.dispose();
    super.dispose();
  }

  void _onScaleStart(ScaleStartDetails d) {
    _lastFocal = d.localFocalPoint;
    _lastScale = 1;
    _lastRotation = 0;
  }

  /// One finger orbits; two pan, pinch to zoom and twist to turn.
  void _onScaleUpdate(ScaleUpdateDetails d, Size size) {
    final camera = _scene.camera;
    final delta = d.localFocalPoint - (_lastFocal ?? d.localFocalPoint);
    _lastFocal = d.localFocalPoint;
    if (d.pointerCount < 2) {
      camera.orbit(-delta.dx * 0.006, delta.dy * 0.006);
    } else {
      camera
        ..pan(delta, size)
        ..zoom(d.scale / _lastScale)
        ..orbit(d.rotation - _lastRotation, 0);
      if (delta.distance > 0.5 && _scene.follow) _setFollow(false);
      _lastScale = d.scale;
      _lastRotation = d.rotation;
    }
    _scene.repaint();
  }

  void _setFollow(bool value) => setState(() => _scene.follow = value);

  void _tap(Offset at, Size size) {
    if (!_measuring) return;
    final point = _scene.camera.pickFloor(at, size);
    if (point == null) return;
    final old = _measured.value;
    _measured.value = old.length >= 2 ? [point] : [...old, point];
  }

  void _setTopDown(bool topDown) {
    _scene.camera
      ..pitch = topDown ? math.pi / 2 : 0.75
      ..orthographic = topDown;
    if (topDown) _scene.camera.yaw = math.pi / 2;
    _scene.repaint();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;
          return Row(
            children: [
              Expanded(child: _view(context, wide)),
              if (wide)
                SizedBox(
                  width: widget.panelWidth,
                  child: Material(
                    child: RosDisplaysPanel(
                      scene: _scene,
                      defaults: widget.defaults,
                    ),
                  ),
                ),
            ],
          );
        },
      );

  Widget _view(BuildContext context, bool wide) {
    final topDown = _scene.camera.orthographic;
    return Stack(
      fit: StackFit.expand,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return Listener(
              onPointerSignal: (event) {
                if (event is PointerScrollEvent) {
                  _scene.camera.zoom(math.exp(-event.scrollDelta.dy * 0.0015));
                  _scene.repaint();
                }
              },
              child: GestureDetector(
                onScaleStart: _onScaleStart,
                onScaleUpdate: (d) => _onScaleUpdate(d, size),
                onTapUp: (d) => _tap(d.localPosition, size),
                child: ClipRect(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: size,
                      painter: _ScenePainter(
                        _scene,
                        _measured,
                        widget.background,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Positioned(
          left: 12,
          top: 12,
          right: 76,
          child: _FrameBanner(scene: _scene),
        ),
        Positioned(
          right: 12,
          top: 12,
          child: Column(
            children: _gapped([
              if (!wide)
                _ToolButton(
                  icon: Icons.layers_outlined,
                  tooltip: 'Displays',
                  onPressed: _openPanel,
                ),
              _ToolButton(
                icon: _scene.paused ? Icons.play_arrow : Icons.pause,
                tooltip: _scene.paused ? 'Resume' : 'Pause',
                selected: _scene.paused,
                onPressed: () => _scene.paused = !_scene.paused,
              ),
              _ToolButton(
                icon: Icons.my_location,
                tooltip: 'Follow the robot',
                selected: _scene.follow,
                onPressed: () {
                  _setFollow(!_scene.follow);
                  _scene.repaint();
                },
              ),
              _ToolButton(
                icon: Icons.map_outlined,
                tooltip: 'Top-down view',
                selected: topDown,
                onPressed: () => _setTopDown(!topDown),
              ),
              _ToolButton(
                icon: Icons.straighten,
                tooltip: 'Measure on the floor',
                selected: _measuring,
                onPressed: () {
                  setState(() => _measuring = !_measuring);
                  _measured.value = const [];
                },
              ),
            ]),
          ),
        ),
        if (widget.overlays.isNotEmpty)
          Positioned(
            left: 12,
            top: 52,
            right: 76,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _gapped(widget.overlays),
            ),
          ),
        if (_scene.history > Duration.zero)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _Timeline(scene: _scene),
          ),
        if (_measuring)
          Positioned(
            left: 12,
            bottom: 72,
            child: ValueListenableBuilder(
              valueListenable: _measured,
              builder: (context, points, _) => _Chip(switch (points) {
                [final a, final b] => '${_distance(a, b).toStringAsFixed(2)} m',
                [(final x, final y)] =>
                  'x ${x.toStringAsFixed(2)}, y ${y.toStringAsFixed(2)}: '
                      'tap the second point',
                _ => 'Tap two points on the floor',
              }),
            ),
          ),
      ],
    );
  }

  void _openPanel() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        // Keep the scene visible while its settings change.
        barrierColor: Colors.transparent,
        builder: (context) => SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.55,
          child: RosDisplaysPanel(scene: _scene, defaults: widget.defaults),
        ),
      );
}

/// [children] with an 8-pixel gap between each; `Column.spacing` needs a
/// newer Flutter than this package supports.
List<Widget> _gapped(List<Widget> children) => [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) const SizedBox(height: 8),
        child,
      ],
    ];

double _distance((double, double) a, (double, double) b) =>
    math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.measured, this.background)
      : super(repaint: Listenable.merge([scene.frames, measured]));

  final VizScene scene;
  final ValueNotifier<List<(double, double)>> measured;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    if (scene.follow) {
      final base = scene.tryPoseOf(scene.baseFrame);
      if (base != null) {
        scene.camera
          ..focusX = base.translation.x
          ..focusY = base.translation.y;
      }
    }
    final view = SceneCanvas(canvas, size, scene.camera);
    for (final display in scene.displays) {
      if (display.enabled) display.draw(view, scene);
    }
    _drawMeasurement(view);
  }

  void _drawMeasurement(SceneCanvas view) {
    const color = Color(0xFFFFFFFF);
    final points = measured.value;
    for (final (x, y) in points) {
      final at = view.world.project(x, y, 0);
      if (at != null) {
        view.canvas.drawCircle(at, 5, Paint()..color = color);
      }
    }
    if (points case [final a, final b]) {
      view.polyline(
        view.world,
        packPoints([Point(x: a.$1, y: a.$2), Point(x: b.$1, y: b.$2)]),
        color,
      );
      view.label(
        Vector3(x: (a.$1 + b.$1) / 2, y: (a.$2 + b.$2) / 2),
        '${_distance(a, b).toStringAsFixed(2)} m',
        color: color,
        fontSize: 14,
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.scene != scene ||
      old.measured != measured ||
      old.background != background;
}

/// Says what the view is drawn in, and when that frame does not exist.
class _FrameBanner extends StatelessWidget {
  const _FrameBanner({required this.scene});
  final VizScene scene;

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: Stream<void>.periodic(const Duration(milliseconds: 500)),
        builder: (context, _) {
          final known = scene.tf.buffer.frames;
          final frame = scene.fixedFrame;
          // Waiting for tf at all is not a missing frame, and no warning.
          final missing = known.isNotEmpty && !known.contains(frame);
          if (scene.viewTime case final time?) {
            final ago = scene.clock().difference(time).inSeconds;
            return Align(
              alignment: Alignment.topLeft,
              child: _Chip(
                'The past: $ago s ago',
                color: RosStatusColors.of(context).warn,
              ),
            );
          }
          if (scene.paused) {
            return const Align(
              alignment: Alignment.topLeft,
              child: _Chip('Paused. Messages are not shown until you resume.'),
            );
          }
          return Align(
            alignment: Alignment.topLeft,
            child: _Chip(
              known.isEmpty
                  ? 'Waiting for /tf'
                  : missing
                      ? 'Frame "$frame" is not being published'
                      : 'Frame: $frame',
              color: missing ? RosStatusColors.of(context).warn : null,
            ),
          );
        },
      );
}

/// Scrubs through the scene's history, and back to the present.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.scene});
  final VizScene scene;

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: Stream<void>.periodic(const Duration(milliseconds: 500)),
        builder: (context, _) => ListenableBuilder(
          listenable: scene,
          builder: (context, _) {
            final start = scene.historyStart, end = scene.historyEnd;
            if (start == null || end == null) return const SizedBox();
            final length = end.difference(start).inMilliseconds / 1000;
            if (length < 1) return const SizedBox();
            final time = scene.viewTime;
            final at = time == null
                ? length
                : (time.difference(start).inMilliseconds / 1000)
                    .clamp(0.0, length);
            return Row(
              children: [
                _Chip('−${length.round()} s'),
                Expanded(
                  child: Slider(
                    max: length,
                    value: at,
                    semanticFormatterCallback: (v) =>
                        '${(length - v).round()} seconds ago',
                    onChanged: (v) => scene.rewindTo(
                      // The right end is the present, which has moved on
                      // since this was built.
                      v >= length
                          ? null
                          : start
                              .add(Duration(milliseconds: (v * 1000).round())),
                    ),
                  ),
                ),
                if (scene.historyCutShort)
                  const Tooltip(
                    message: 'Shorter than usual: this data fills the memory '
                        'set aside for it',
                    child: Icon(Icons.info_outline, size: 18),
                  ),
                FilledButton(
                  onPressed:
                      time == null && !scene.paused ? null : scene.goLive,
                  child: const Text('Live'),
                ),
              ],
            );
          },
        ),
      );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: scheme.surface.withValues(alpha: 0.85),
        shape: ChipTheme.of(context).shape ??
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          text,
          style: rosTabularFigures.copyWith(
            color: color ?? scheme.onSurface,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        fixedSize: const Size(48, 48),
        // Null leaves it to the theme.
        shape: IconButtonTheme.of(context).style?.shape != null
            ? null
            : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        backgroundColor:
            selected ? scheme.primary : scheme.surface.withValues(alpha: 0.85),
        foregroundColor: selected ? scheme.onPrimary : scheme.onSurface,
      ),
    );
  }
}
