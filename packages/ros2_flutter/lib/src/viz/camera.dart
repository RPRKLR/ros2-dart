import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:ros2_client/ros2_client.dart';

/// An orbit camera in the fixed frame: ROS axes, z up, metres.
///
/// One finger orbits, two pan and pinch in `RosVizView`; [pickFloor] maps a
/// screen position back onto the floor.
class OrbitCamera {
  double focusX = 0, focusY = 0, focusZ = 0;

  /// Heading the camera looks along, radians from +x.
  double yaw = 0.6;

  /// Downward tilt: 0 looks along the floor, pi/2 straight down.
  double pitch = 0.75;

  /// Distance from the eye to the focus point, metres.
  double distance = 7;

  bool orthographic = false;

  static const double near = 0.1;
  static const double minDistance = 0.5, maxDistance = 300;
  static const double _fovY = 50 * math.pi / 180;

  void orbit(double dYaw, double dPitch) {
    yaw = (yaw + dYaw) % (2 * math.pi);
    pitch = (pitch + dPitch).clamp(-0.2, math.pi / 2);
  }

  void zoom(double factor) =>
      distance = (distance / factor).clamp(minDistance, maxDistance);

  /// Focal length in pixels for a viewport of [size].
  static double focalLength(Size size) => size.height / 2 / math.tan(_fovY / 2);

  /// Slides the focus over the floor so it follows a drag of [delta] pixels.
  void pan(Offset delta, Size size) {
    final metres = distance / focalLength(size);
    final cy = math.cos(yaw), sy = math.sin(yaw);
    // Looking along the floor, a vertical drag would cover huge distances.
    final forward = delta.dy * metres / math.max(0.3, math.sin(pitch).abs());
    final right = -delta.dx * metres;
    focusX += cy * forward + sy * right;
    focusY += sy * forward - cy * right;
  }

  VizProjection projection(Size size) {
    final cp = math.cos(pitch), sp = math.sin(pitch);
    final cy = math.cos(yaw), sy = math.sin(yaw);
    final f = focalLength(size);
    // Camera axes in the fixed frame.
    final fx = cp * cy, fy = cp * sy, fz = -sp;
    final rx = sy, ry = -cy;
    final ux = sp * cy, uy = sp * sy, uz = cp;
    final ex = focusX - fx * distance;
    final ey = focusY - fy * distance;
    final ez = focusZ - fz * distance;

    // Screen position is (row0 . p / row2 . p, row1 . p / row2 . p).
    // Orthographic is the same with the depth held at `distance`.
    final d = Float64List(4);
    if (orthographic) {
      d[3] = distance;
    } else {
      d[0] = fx;
      d[1] = fy;
      d[2] = fz;
      d[3] = -(fx * ex + fy * ey + fz * ez);
    }
    final cx = size.width / 2, cyPx = size.height / 2;
    final m = Float64List(12);
    final right = [rx, ry, 0.0, -(rx * ex + ry * ey)];
    final up = [ux, uy, uz, -(ux * ex + uy * ey + uz * ez)];
    for (var i = 0; i < 4; i++) {
      m[i] = f * right[i] + cx * d[i];
      m[4 + i] = -f * up[i] + cyPx * d[i];
      m[8 + i] = d[i];
    }
    return VizProjection(m);
  }

  /// The point on the plane z = [z] under a screen position, or null when
  /// that pixel looks at or above the horizon.
  (double, double)? pickFloor(Offset at, Size size, {double z = 0}) {
    final m = projection(size).m;
    // Two linear equations in x and y, from row0 - sx*row2 = 0 and the same
    // for row1.
    final a = m[0] - at.dx * m[8], b = m[1] - at.dx * m[9];
    final c = -((m[2] - at.dx * m[10]) * z + m[3] - at.dx * m[11]);
    final d = m[4] - at.dy * m[8], e = m[5] - at.dy * m[9];
    final g = -((m[6] - at.dy * m[10]) * z + m[7] - at.dy * m[11]);
    final det = a * e - b * d;
    if (det.abs() < 1e-9) return null;
    final x = (c * e - b * g) / det, y = (a * g - c * d) / det;
    final depth = m[8] * x + m[9] * y + m[10] * z + m[11];
    if (depth < near) return null;
    return (x, y);
  }
}

/// A 3x4 matrix from some frame to homogeneous screen coordinates.
///
/// From [OrbitCamera.projection]; [compose] moves it into another frame.
class VizProjection {
  const VizProjection(this.m);

  /// Row-major: x·w, y·w, w. The w row is the depth in metres.
  final Float64List m;

  /// This projection for points given in the child frame of [t].
  VizProjection compose(RosTransform t) {
    final c = t.toMatrix4();
    final out = Float64List(12);
    for (var row = 0; row < 3; row++) {
      final a = m[row * 4], b = m[row * 4 + 1], d = m[row * 4 + 2];
      for (var col = 0; col < 4; col++) {
        out[row * 4 + col] =
            a * c[col * 4] + b * c[col * 4 + 1] + d * c[col * 4 + 2];
      }
      out[row * 4 + 3] += m[row * 4 + 3];
    }
    return VizProjection(out);
  }

  double depth(double x, double y, double z) =>
      m[8] * x + m[9] * y + m[10] * z + m[11];

  /// Screen position, or null when the point is behind the camera.
  Offset? project(double x, double y, double z) {
    final w = depth(x, y, z);
    if (w < OrbitCamera.near) return null;
    return Offset(
      (m[0] * x + m[1] * y + m[2] * z + m[3]) / w,
      (m[4] * x + m[5] * y + m[6] * z + m[7]) / w,
    );
  }

  /// The homography for the plane z = 0, for `Canvas.transform`.
  ///
  /// The z row is identity rather than zero so the matrix stays invertible.
  Float64List planeMatrix() => Float64List.fromList([
        m[0], m[4], 0, m[8], //
        m[1], m[5], 0, m[9], //
        0, 0, 1, 0, //
        m[3], m[7], 0, m[11],
      ]);
}
