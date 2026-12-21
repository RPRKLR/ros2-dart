import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ros2_client/ros2_client.dart';

import 'display.dart';
import 'displays.dart';
import 'scene.dart';
import 'scene_canvas.dart';

/// The fields of `visualization_msgs/Marker` that drawing uses, decoded here
/// so this package needs no generated messages.
class VizMarker {
  VizMarker.fromJson(Map<String, Object?> json)
      : header = Field.asMessage(json['header'], Header.fromJson),
        ns = Field.stringAt(json, 'ns'),
        id = Field.intAt(json, 'id'),
        type = Field.intAt(json, 'type'),
        action = Field.intAt(json, 'action'),
        pose = Field.asMessage(json['pose'], Pose.fromJson),
        scale = Field.asMessage(json['scale'], Vector3.fromJson),
        color = Field.asMessage(json['color'], ColorRGBA.fromJson),
        lifetime = Field.asMessage(json['lifetime'], RosDuration.fromJson),
        points = Field.asList(json['points'], Point.fromJson),
        colors = Field.asList(json['colors'], ColorRGBA.fromJson),
        text = Field.stringAt(json, 'text');

  static const arrow = 0, cube = 1, sphere = 2, cylinder = 3;
  static const lineStrip = 4, lineList = 5, cubeList = 6, sphereList = 7;
  static const points_ = 8, textViewFacing = 9, meshResource = 10;
  static const triangleList = 11;
  static const delete = 2, deleteAll = 3;

  final Header header;
  final String ns;
  final int id, type, action;
  final Pose pose;
  final Vector3 scale;
  final ColorRGBA color;
  final RosDuration lifetime;
  final List<Point> points;
  final List<ColorRGBA> colors;
  final String text;
}

class _Shown {
  _Shown(this.marker, DateTime arrived)
      : expires = marker.lifetime.sec == 0 && marker.lifetime.nanosec == 0
            ? null
            : arrived.add(
                Duration(
                  seconds: marker.lifetime.sec,
                  microseconds: marker.lifetime.nanosec ~/ 1000,
                ),
              );
  final VizMarker marker;
  final DateTime? expires;
}

/// `visualization_msgs` markers. Solids are drawn as boxes; meshes are not
/// supported, and the status says so.
class MarkerDisplay extends VizDisplay {
  MarkerDisplay() : super(VizDisplayKind.marker, name: 'Markers');

  final _markers = <(String, int), _Shown>{};

  /// A marker stands until deleted.
  @override
  Duration get memory => const Duration(days: 1);

  /// Those standing from before the recorded history.
  final _base = <(String, int), _Shown>{};

  @override
  void clear() {
    super.clear();
    _markers
      ..clear()
      ..addAll(_base);
  }

  @override
  void forget() {
    _base.clear();
    super.forget();
  }

  @override
  void onForgotten(Map<String, Object?> json) => _apply(json, _base);

  @override
  void onMessage(Map<String, Object?> json) => _apply(json, _markers);

  void _apply(Map<String, Object?> json, Map<(String, int), _Shown> into) {
    final markers = type.endsWith('MarkerArray')
        ? Field.asList(json['markers'], VizMarker.fromJson)
        : [VizMarker.fromJson(json)];
    for (final m in markers) {
      switch (m.action) {
        case VizMarker.deleteAll:
          into.clear();
        case VizMarker.delete:
          into.remove((m.ns, m.id));
        default:
          into[(m.ns, m.id)] = _Shown(m, messageTime);
      }
    }
  }

  static bool _unsupported(VizMarker m) =>
      m.type == VizMarker.meshResource || m.type > VizMarker.triangleList;

  @override
  VizStatus get status {
    final status = super.status;
    final skipped = _markers.values.where((s) => _unsupported(s.marker)).length;
    return status.level == VizLevel.ok && skipped > 0
        ? (
            level: VizLevel.warn,
            text: '$skipped marker(s) of an unsupported type (mesh)',
          )
        : status;
  }

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final now = scene.viewTime ?? scene.clock();
    // Kept while looking back could show them again.
    final gone = scene.clock().subtract(scene.history);
    for (final markers in [_markers, _base]) {
      markers.removeWhere((_, s) => s.expires?.isBefore(gone) ?? false);
    }
    String? error;
    for (final s in _markers.values) {
      if (s.expires?.isBefore(now) ?? false) continue;
      final frame = resolve(scene, s.marker.header.frameId);
      if (frame == null) {
        error = transformError;
        continue;
      }
      _draw(canvas, frame.compose(transformOf(s.marker.pose)), s.marker);
    }
    transformError = error;
  }

  static ui.Color _color(ColorRGBA c) => ui.Color.from(
        alpha: c.a.clamp(0, 1),
        red: c.r.clamp(0, 1),
        green: c.g.clamp(0, 1),
        blue: c.b.clamp(0, 1),
      );

  void _draw(SceneCanvas canvas, RosTransform pose, VizMarker m) {
    final color = _color(m.color);
    final p = canvas.world.compose(pose);
    final at = pose.translation;
    final width = canvas
        .pixels(m.scale.x, canvas.world.depth(at.x, at.y, at.z))
        .clamp(1.0, 40.0);
    switch (m.type) {
      case VizMarker.arrow:
        if (m.points.length >= 2) {
          canvas.polyline(
            p,
            packPoints(m.points.sublist(0, 2)),
            color,
            width: 3,
          );
        } else {
          canvas.arrow(pose, color, length: m.scale.x);
        }
      case VizMarker.cube || VizMarker.sphere || VizMarker.cylinder:
        canvas.boxes([SceneBox(pose, m.scale.x, m.scale.y, m.scale.z, color)]);
      case VizMarker.lineStrip:
        canvas.polyline(p, packPoints(m.points), color, width: width);
      case VizMarker.lineList:
        canvas.segments(p, packPoints(m.points), color, width: width);
      case VizMarker.triangleList:
        for (var i = 0; i + 2 < m.points.length; i += 3) {
          canvas.polyline(
            p,
            packPoints(m.points.sublist(i, i + 3)),
            color,
            width: 1,
            closed: true,
          );
        }
      case VizMarker.cubeList || VizMarker.sphereList || VizMarker.points_:
        for (final (i, point) in m.points.indexed) {
          final where = p.project(point.x, point.y, point.z);
          if (where == null) continue;
          final radius = math.max(
            1.0,
            canvas.pixels(m.scale.x, p.depth(point.x, point.y, point.z)) / 2,
          );
          canvas.canvas.drawCircle(
            where,
            radius,
            ui.Paint()
              ..color = i < m.colors.length ? _color(m.colors[i]) : color,
          );
        }
      case VizMarker.textViewFacing:
        canvas.label(
          at,
          m.text,
          color: color,
          fontSize: canvas
              .pixels(m.scale.z, canvas.world.depth(at.x, at.y, at.z))
              .clamp(8.0, 60.0),
        );
    }
  }
}
