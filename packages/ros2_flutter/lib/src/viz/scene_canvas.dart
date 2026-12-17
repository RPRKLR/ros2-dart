import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:ros2_client/ros2_client.dart';

import 'camera.dart';

/// 3D drawing on a 2D [Canvas].
///
/// There is no depth buffer: what is drawn later is on top. For a debugging
/// view that is an advantage, since a path or a robot is never hidden inside
/// the point cloud around it.
class SceneCanvas {
  SceneCanvas(this.canvas, this.size, OrbitCamera camera)
      : world = camera.projection(size),
        _focal = OrbitCamera.focalLength(size);

  final Canvas canvas;
  final Size size;

  /// Where labels went this frame, so later ones do not cover them.
  final _labels = <Rect>[];

  /// Fixed frame to screen.
  final VizProjection world;
  final double _focal;

  /// How many pixels [metres] covers at [depth].
  double pixels(double metres, double depth) =>
      metres * _focal / math.max(depth, OrbitCamera.near);

  /// Draws separate segments; [xyz] holds two points per segment.
  void segments(
    VizProjection p,
    Float32List xyz,
    Color color, {
    double width = 1.5,
  }) {
    final m = p.m;
    final out = Float32List(xyz.length ~/ 6 * 4);
    var n = 0;
    for (var i = 0; i + 5 < xyz.length; i += 6) {
      var ax = xyz[i] + 0.0, ay = xyz[i + 1] + 0.0, az = xyz[i + 2] + 0.0;
      var bx = xyz[i + 3] + 0.0, by = xyz[i + 4] + 0.0, bz = xyz[i + 5] + 0.0;
      var wa = p.depth(ax, ay, az), wb = p.depth(bx, by, bz);
      const near = OrbitCamera.near;
      if (wa.isNaN || wb.isNaN || (wa < near && wb < near)) continue;
      if (wa < near || wb < near) {
        // Cut the segment where it passes behind the camera.
        final t = (near - wa) / (wb - wa);
        final x = ax + (bx - ax) * t;
        final y = ay + (by - ay) * t;
        final z = az + (bz - az) * t;
        if (wa < near) {
          (ax, ay, az, wa) = (x, y, z, near);
        } else {
          (bx, by, bz, wb) = (x, y, z, near);
        }
      }
      out[n++] = (m[0] * ax + m[1] * ay + m[2] * az + m[3]) / wa;
      out[n++] = (m[4] * ax + m[5] * ay + m[6] * az + m[7]) / wa;
      out[n++] = (m[0] * bx + m[1] * by + m[2] * bz + m[3]) / wb;
      out[n++] = (m[4] * bx + m[5] * by + m[6] * bz + m[7]) / wb;
    }
    if (n == 0) return;
    canvas.drawRawPoints(
      ui.PointMode.lines,
      Float32List.sublistView(out, 0, n),
      Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
  }

  /// Draws a connected line through [xyz].
  void polyline(
    VizProjection p,
    Float32List xyz,
    Color color, {
    double width = 2,
    bool closed = false,
  }) {
    final count = xyz.length ~/ 3;
    if (count < 2) return;
    final segmentCount = closed ? count : count - 1;
    final out = Float32List(segmentCount * 6);
    for (var i = 0; i < segmentCount; i++) {
      final a = i * 3, b = (i + 1) % count * 3;
      for (var k = 0; k < 3; k++) {
        out[i * 6 + k] = xyz[a + k];
        out[i * 6 + 3 + k] = xyz[b + k];
      }
    }
    segments(p, out, color, width: width);
  }

  // Reused between clouds and frames; a cloud is tens of thousands of points.
  static var _screen = Float32List(0);
  static var _bins = Uint8List(0);
  static var _sorted = Float32List(0);

  /// Draws points coloured from [ramp].
  ///
  /// [bins] picks each point's colour. Without it the colour comes from the
  /// point's height in the fixed frame, between [minZ] and [maxZ], which is
  /// why [toWorld] is needed as well as the projection.
  void points(
    RosTransform toWorld,
    Float32List xyz, {
    required List<Color> ramp,
    Uint8List? bins,
    double minZ = 0,
    double maxZ = 1,
    double pointSize = 2,
  }) {
    final total = xyz.length ~/ 3;
    if (total == 0) return;
    if (_bins.length < total) {
      _screen = Float32List(total * 2);
      _sorted = Float32List(total * 2);
      _bins = Uint8List(total);
    }
    final m = world.compose(toWorld).m;
    final m0 = m[0], m1 = m[1], m2 = m[2], m3 = m[3];
    final m4 = m[4], m5 = m[5], m6 = m[6], m7 = m[7];
    final m8 = m[8], m9 = m[9], m10 = m[10], m11 = m[11];
    final tf = toWorld.toMatrix4();
    final z0 = tf[2], z1 = tf[6], z2 = tf[10], z3 = tf[14];
    final last = ramp.length - 1;
    final perMetre = ramp.length / math.max(1e-6, maxZ - minZ);
    final width = size.width, height = size.height;
    final counts = Int32List(ramp.length + 1);

    var n = 0;
    for (var i = 0, at = 0; i < total; i++, at += 3) {
      final x = xyz[at], y = xyz[at + 1], z = xyz[at + 2];
      final w = m8 * x + m9 * y + m10 * z + m11;
      if (w < OrbitCamera.near) continue;
      final sx = (m0 * x + m1 * y + m2 * z + m3) / w;
      final sy = (m4 * x + m5 * y + m6 * z + m7) / w;
      if (sx < 0 || sy < 0 || sx > width || sy > height) continue;
      final int bin;
      if (bins != null) {
        bin = math.min(bins[i], last);
      } else {
        final level = (z0 * x + z1 * y + z2 * z + z3 - minZ) * perMetre;
        bin = level <= 0 ? 0 : (level >= last ? last : level.toInt());
      }
      _screen[n * 2] = sx;
      _screen[n * 2 + 1] = sy;
      _bins[n++] = bin;
      counts[bin + 1]++;
    }
    if (n == 0) return;

    // Group by colour, so each colour is a single draw call.
    for (var b = 0; b < ramp.length; b++) {
      counts[b + 1] += counts[b];
    }
    final next = Int32List.fromList(counts);
    for (var i = 0; i < n; i++) {
      final to = next[_bins[i]]++;
      _sorted[to * 2] = _screen[i * 2];
      _sorted[to * 2 + 1] = _screen[i * 2 + 1];
    }
    final paint = Paint()
      ..strokeWidth = pointSize
      ..strokeCap = StrokeCap.square;
    for (var b = 0; b < ramp.length; b++) {
      if (counts[b] == counts[b + 1]) continue;
      canvas.drawRawPoints(
        ui.PointMode.points,
        // Copied: the engine may read the buffer after it has been reused.
        _sorted.sublist(counts[b] * 2, counts[b + 1] * 2),
        paint..color = ramp[b],
      );
    }
  }

  /// Draws [image] on the z = 0 plane of [toWorld], [width] x [height] metres
  /// from the origin, image row 0 at y = 0.
  void floorImage(
    RosTransform toWorld,
    ui.Image image,
    double width,
    double height,
  ) {
    final p = world.compose(toWorld);
    final corners = clipNear(p, [
      (0, 0),
      (width, 0),
      (width, height),
      (0, height),
    ]);
    if (corners.length < 3) return;
    final positions = Float32List(corners.length * 2);
    final texture = Float32List(corners.length * 2);
    for (var i = 0; i < corners.length; i++) {
      final (x, y) = corners[i];
      positions[i * 2] = x;
      positions[i * 2 + 1] = y;
      texture[i * 2] = x / width * image.width;
      texture[i * 2 + 1] = y / height * image.height;
    }
    final vertices = ui.Vertices.raw(
      VertexMode.triangleFan,
      positions,
      textureCoordinates: texture,
    );
    canvas
      ..save()
      ..transform(p.planeMatrix())
      ..drawVertices(
        vertices,
        BlendMode.srcOver,
        Paint()
          ..shader = ui.ImageShader(
            image,
            TileMode.clamp,
            TileMode.clamp,
            _identity,
            filterQuality: FilterQuality.none,
          ),
      )
      ..restore();
    vertices.dispose();
  }

  static final _identity = Float64List.fromList(const [
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
    0,
    0,
    0,
    0,
    1,
  ]);

  /// Cuts a convex polygon on the z = 0 plane at the near plane, because a
  /// vertex behind the camera projects to a mirrored position.
  static List<(double, double)> clipNear(
    VizProjection p,
    List<(double, double)> polygon,
  ) {
    const near = OrbitCamera.near;
    final out = <(double, double)>[];
    for (var i = 0; i < polygon.length; i++) {
      final (ax, ay) = polygon[i];
      final (bx, by) = polygon[(i + 1) % polygon.length];
      final wa = p.depth(ax, ay, 0), wb = p.depth(bx, by, 0);
      if (wa >= near) out.add((ax, ay));
      if ((wa >= near) != (wb >= near)) {
        final t = (near - wa) / (wb - wa);
        out.add((ax + (bx - ax) * t, ay + (by - ay) * t));
      }
    }
    return out;
  }

  /// Draws solid boxes, far faces first.
  void boxes(Iterable<SceneBox> boxes) {
    final faces = <(double, Path, Color)>[];
    for (final box in boxes) {
      final p = world.compose(box.pose);
      final hx = box.sx / 2, hy = box.sy / 2, hz = box.sz / 2;
      final corners = List<Offset?>.generate(
        8,
        (i) => p.project(
          i & 1 == 0 ? -hx : hx,
          i & 2 == 0 ? -hy : hy,
          i & 4 == 0 ? -hz : hz,
        ),
      );
      if (corners.contains(null)) continue;
      for (final (a, b, c, d, nx, ny, nz) in _faces) {
        final pa = corners[a]!, pb = corners[b]!, pc = corners[c]!;
        final pd = corners[d]!;
        // Screen y points down, so a face towards the viewer winds negative.
        final winding = (pb.dx - pa.dx) * (pc.dy - pa.dy) -
            (pb.dy - pa.dy) * (pc.dx - pa.dx);
        if (winding >= 0) continue;
        final normal = box.pose.rotation.rotate(Vector3(x: nx, y: ny, z: nz));
        final light =
            (0.66 + 0.10 * normal.x + 0.07 * normal.y + 0.27 * normal.z).clamp(
          0.0,
          1.0,
        );
        faces.add((
          p.depth(nx * hx, ny * hy, nz * hz),
          Path()..addPolygon([pa, pb, pc, pd], true),
          Color.lerp(
            const Color(0xFF000000),
            box.color,
            light,
          )!
              .withValues(alpha: box.color.a),
        ));
      }
    }
    faces.sort((a, b) => b.$1.compareTo(a.$1));
    final paint = Paint();
    for (final (_, path, color) in faces) {
      canvas.drawPath(path, paint..color = color);
    }
  }

  // Corner indices are bit fields (x=1, y=2, z=4), counter-clockwise seen
  // from outside, followed by the outward normal.
  static const _faces = [
    (1, 3, 7, 5, 1.0, 0.0, 0.0),
    (0, 4, 6, 2, -1.0, 0.0, 0.0),
    (2, 6, 7, 3, 0.0, 1.0, 0.0),
    (0, 1, 5, 4, 0.0, -1.0, 0.0),
    (4, 5, 7, 6, 0.0, 0.0, 1.0),
    (0, 2, 3, 1, 0.0, 0.0, -1.0),
  ];

  /// An arrow along +x of [pose], lying in its xy plane.
  void arrow(
    RosTransform pose,
    Color color, {
    double length = 0.6,
    double width = 3,
  }) {
    final head = length * 0.3;
    segments(
      world.compose(pose),
      Float32List.fromList([
        0, 0, 0, length, 0, 0, //
        length, 0, 0, length - head, head * 0.6, 0, //
        length, 0, 0, length - head, -head * 0.6, 0,
      ]),
      color,
      width: width,
    );
  }

  /// Red, green and blue axes along x, y and z of [pose].
  void axes(RosTransform pose, {double length = 0.3, double width = 2.5}) {
    final p = world.compose(pose);
    segments(
      p,
      Float32List.fromList([0, 0, 0, length, 0, 0]),
      axisX,
      width: width,
    );
    segments(
      p,
      Float32List.fromList([0, 0, 0, 0, length, 0]),
      axisY,
      width: width,
    );
    segments(
      p,
      Float32List.fromList([0, 0, 0, 0, 0, length]),
      axisZ,
      width: width,
    );
  }

  /// Text facing the viewer at a fixed-frame position.
  void label(
    Vector3 at,
    String text, {
    Color color = const Color(0xFFD5DAE0),
    double fontSize = 11,
  }) {
    final where = world.project(at.x, at.y, at.z);
    if (where == null || !(Offset.zero & size).inflate(80).contains(where)) {
      return;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          shadows: const [Shadow(blurRadius: 3), Shadow(blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final box = (where + const Offset(5, -14)) & painter.size;
    // First come, first drawn: the displays listed first win.
    if (!_labels.any((placed) => placed.overlaps(box))) {
      _labels.add(box);
      painter.paint(canvas, box.topLeft);
    }
    painter.dispose();
  }
}

/// A solid box for [SceneCanvas.boxes]: a robot model's links, a marker.
class SceneBox {
  const SceneBox(this.pose, this.sx, this.sy, this.sz, this.color);

  /// Centre of the box, in the fixed frame.
  final RosTransform pose;
  final double sx, sy, sz;
  final Color color;
}

/// The x axis colour, as RViz: red.
const axisX = Color(0xFFEF5B5B);

/// The y axis colour: green.
const axisY = Color(0xFF5FCB71);

/// The z axis colour: blue.
const axisZ = Color(0xFF5B93F5);

/// Colours from low to high, evenly spread in hue so that neighbouring heights
/// stay distinguishable on a dark background.
final List<Color> heightRamp = _sample(const [
  Color(0xFF4B6BFB),
  Color(0xFF22B8E6),
  Color(0xFF2FD08A),
  Color(0xFFE8D33F),
  Color(0xFFF58A3C),
  Color(0xFFEE4D5A),
], 32);

List<Color> _sample(List<Color> stops, int count) => [
      for (var i = 0; i < count; i++) _at(stops, i / (count - 1)),
    ];

Color _at(List<Color> stops, double t) {
  final scaled = t * (stops.length - 1);
  final low = scaled.floor().clamp(0, stops.length - 2);
  return Color.lerp(stops[low], stops[low + 1], scaled - low)!;
}
