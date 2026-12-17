import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ros2_flutter/ros2_flutter.dart';
import 'package:ros2_flutter/viz.dart';

const size = Size(400, 800);

void main() {
  group('camera', () {
    test('the focus point is in the middle of the view', () {
      for (final ortho in [false, true]) {
        final camera = OrbitCamera()
          ..focusX = 3
          ..focusY = -2
          ..orthographic = ortho;
        final at = camera.projection(size).project(3, -2, 0)!;
        expect(at.dx, closeTo(200, 1e-6));
        expect(at.dy, closeTo(400, 1e-6));
      }
    });

    test('looking along +x, left (+y) is left and up (+z) is up', () {
      final p = (OrbitCamera()
            ..yaw = 0
            ..pitch = 0)
          .projection(size);
      expect(p.project(0, 1, 0)!.dx, lessThan(200));
      expect(p.project(0, 0, 1)!.dy, lessThan(400));
      expect(p.project(-100, 0, 0), isNull, reason: 'behind the camera');
    });

    test('picking the floor undoes the projection', () {
      for (final ortho in [false, true]) {
        final camera = OrbitCamera()..orthographic = ortho;
        final at = camera.projection(size).project(1.5, -0.7, 0)!;
        final (x, y) = camera.pickFloor(at, size)!;
        expect(x, closeTo(1.5, 1e-6));
        expect(y, closeTo(-0.7, 1e-6));
      }
    });

    test('nothing is picked above the horizon', () {
      final camera = OrbitCamera()..pitch = 0.1;
      expect(camera.pickFloor(const Offset(200, 0), size), isNull);
    });

    test('panning keeps the floor under the fingers', () {
      final camera = OrbitCamera()..pitch = math.pi / 2;
      final before = camera.pickFloor(const Offset(150, 300), size)!;
      camera.pan(const Offset(40, -25), size);
      final after = camera.pickFloor(const Offset(190, 275), size)!;
      expect(after.$1, closeTo(before.$1, 1e-6));
      expect(after.$2, closeTo(before.$2, 1e-6));
    });

    test('compose agrees with transforming the point first', () {
      final t = RosTransform(
        translation: const Vector3(x: 1, y: 2, z: 0.3),
        rotation: Quaternion.fromRpy(0.2, -0.4, 1.1),
      );
      final p = OrbitCamera().projection(size);
      final moved = t.transformPoint(const Point(x: 0.5, y: -0.2, z: 0.1));
      final direct = p.project(moved.x, moved.y, moved.z)!;
      final composed = p.compose(t).project(0.5, -0.2, 0.1)!;
      expect((direct - composed).distance, lessThan(1e-6));
    });
  });

  test('a floor polygon is cut in front of the camera', () {
    final camera = OrbitCamera()
      ..yaw = 0
      ..pitch = 0.2
      ..distance = 2;
    final p = camera.projection(size);
    final cut = SceneCanvas.clipNear(p, [
      (-50, -50),
      (50, -50),
      (50, 50),
      (-50, 50),
    ]);
    expect(cut.length, greaterThanOrEqualTo(3));
    for (final (x, y) in cut) {
      expect(p.depth(x, y, 0), greaterThanOrEqualTo(OrbitCamera.near - 1e-9));
    }
    expect(SceneCanvas.clipNear(p, [(-50, -1), (-40, -1), (-40, 1)]), isEmpty);
  });

  group('grid image', () {
    OccupancyGrid grid(int w, int h, List<int> cells) => OccupancyGrid(
          info: MapMetaData(width: w, height: h, resolution: 0.05),
          data: Int8List.fromList(cells),
        );

    test('unknown is transparent, occupied is bright', () {
      final out = gridPixels(grid(3, 1, [-1, 0, 100]), GridPalette.map, 1);
      expect(out.pixels[3], 0);
      expect(out.pixels[4], lessThan(80));
      expect(out.pixels[8], greaterThan(200));
      expect(out.pixels[11], 255);
    });

    test('opacity is premultiplied', () {
      final out = gridPixels(grid(1, 1, [0]), GridPalette.map, 0.5);
      expect(out.pixels[3], 128);
      expect(out.pixels[0], 25);
    });

    test('shrinking a large grid keeps a thin wall', () {
      final cells = List.filled(64, 0)..[27] = 100;
      final out = gridPixels(grid(8, 8, cells), GridPalette.map, 1, maxSide: 4);
      expect((out.width, out.height), (4, 4));
      // Cell 27 is (3, 3), so block (1, 1).
      expect(out.pixels[(1 * 4 + 1) * 4], greaterThan(200));
    });
  });

  test('every display kind survives saving and loading', () {
    final displays = [
      ...defaultVizDisplays(),
      for (final kind in VizDisplayKind.builtIn) kind.create(),
    ];
    for (final display in displays) {
      display
        ..enabled = !display.enabled
        ..maxRate = 7;
      final copy = VizDisplay.fromJson(
        display.toJson(),
        VizDisplayKind.builtIn,
      )!;
      expect(copy.toJson(), display.toJson());
    }
  });

  test('a saved display of an unknown kind is skipped', () {
    expect(
      VizDisplay.fromJson({'kind': 'hologram'}, VizDisplayKind.builtIn),
      isNull,
    );
  });

  test('every built-in kind has a unique id and makes its own kind', () {
    final ids = {for (final k in VizDisplayKind.builtIn) k.id};
    expect(ids, hasLength(VizDisplayKind.builtIn.length));
    for (final kind in VizDisplayKind.builtIn) {
      expect(kind.create().kind, same(kind));
    }
    expect(
      VizDisplayKind.forType(
        'sensor_msgs/msg/PointCloud2',
        VizDisplayKind.builtIn,
      ),
      VizDisplayKind.cloud,
    );
  });
}
