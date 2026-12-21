// Looking back in the 3D view, costmap patches and filler points.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ros2_flutter/ros2_flutter.dart';
import 'package:ros2_flutter/src/viz/displays.dart' show patchGrid;
import 'package:ros2_flutter/viz.dart';

import 'support/fake_client.dart';

/// Keeps what it decoded, and lingers as a decaying cloud does.
class _Probe extends VizDisplay {
  _Probe(String topic, {this.memory = Duration.zero})
      : super(VizDisplayKind.path, name: topic, topic: topic);

  @override
  final Duration memory;
  final seen = <int>[];

  @override
  void clear() {
    super.clear();
    seen.clear();
  }

  @override
  void onMessage(Map<String, Object?> json) {
    if (memory == Duration.zero) seen.clear();
    seen.add(Field.intAt(json, 'n'));
  }

  @override
  void draw(SceneCanvas canvas, VizScene scene) {}
}

void main() {
  setUpAll(registerStandardMessages);

  late FakeTransport transport;
  late Ros2Client client;
  final t0 = DateTime(2026, 1, 1);
  late DateTime now;

  setUp(() async {
    (:client, :transport) = fakeClient();
    await client.connect();
    now = t0;
  });
  tearDown(() => client.close());

  VizScene sceneOf(
    List<VizDisplay> displays, {
    int maxHistoryBytes = 1 << 30,
  }) {
    final scene = VizScene(
      client,
      displays: displays,
      maxHistoryBytes: maxHistoryBytes,
      clock: () => now,
    )..active = true;
    addTearDown(scene.dispose);
    return scene;
  }

  DateTime at(num seconds) =>
      t0.add(Duration(milliseconds: (seconds * 1000).round()));

  Future<void> send(num seconds, String topic, Map<String, Object?> msg) async {
    now = at(seconds);
    transport.publish(topic, msg);
    await Future<void>.delayed(Duration.zero);
  }

  /// The robot's clock runs [offset] seconds off this device's.
  Map<String, Object?> tf(String parent, String child, int second, double x,
          {int offset = 5000}) =>
      {
        'transforms': [
          {
            'header': {
              'stamp': {'sec': second + offset, 'nanosec': 0},
              'frame_id': parent,
            },
            'child_frame_id': child,
            'transform': {
              'translation': {'x': x, 'y': 0.0, 'z': 0.0},
              'rotation': {'x': 0.0, 'y': 0.0, 'z': 0.0, 'w': 1.0},
            },
          },
        ],
      };

  test('rewinds every display and tf together, and keeps recording', () async {
    final fast = _Probe('/fast'), slow = _Probe('/slow');
    final scene = sceneOf([fast, slow]);
    await send(0, '/slow', {'n': 100});
    for (var i = 1; i <= 25; i++) {
      await send(i, '/tf', tf('map', 'base_link', i, i.toDouble()));
      await send(i, '/fast', {'n': i});
    }
    expect(scene.poseOf('base_link').translation.x, 25);

    scene.rewindTo(at(5.5));
    expect(fast.seen, [5]);
    expect(slow.seen, [100]);
    expect(scene.poseOf('base_link').translation.x, 5);

    // Still recording, without disturbing what is shown.
    await send(26, '/tf', tf('map', 'base_link', 26, 26));
    await send(26, '/fast', {'n': 26});
    expect(fast.seen, [5]);
    expect(scene.poseOf('base_link').translation.x, 5);

    scene.goLive();
    expect(scene.viewTime, isNull);
    expect(fast.seen, [26]);
    expect(scene.poseOf('base_link').translation.x, 26);
  });

  test('a moment can be looked at after its history is gone', () async {
    final d = _Probe('/a');
    final scene = sceneOf([d]);
    for (var i = 0; i <= 10; i++) {
      await send(i, '/tf', tf('map', 'base_link', i, i.toDouble()));
      await send(i, '/a', {'n': i});
    }
    scene.rewindTo(at(3));
    for (var i = 11; i <= 120; i++) {
      await send(i, '/tf', tf('map', 'base_link', i, i.toDouble()));
      await send(i, '/a', {'n': i});
    }
    expect(scene.historyStart, at(90));
    expect(d.seen, [3]);
    expect(scene.poseOf('base_link').translation.x, 3);
  });

  test('a frame unknown at that moment is not shown from the future', () async {
    final scene = sceneOf([_Probe('/a')])..chosenFrame = 'map';
    await send(0, '/a', {'n': 0});
    await send(1, '/tf', tf('map', 'base_link', 1, 1));
    await send(10, '/tf', tf('map', 'late', 10, 10));
    scene.rewindTo(at(2));
    expect(scene.poseOf('base_link').translation.x, 1);
    expect(() => scene.poseOf('late'), throwsA(isA<TfException>()));
    scene.rewindTo(at(0.5));
    expect(scene.tryPoseOf('base_link'), isNull);
  });

  test('replays as much as still shows, forwards and back', () async {
    final d = _Probe('/a', memory: const Duration(seconds: 2));
    final scene = sceneOf([d]);
    for (var i = 0; i <= 9; i++) {
      await send(i, '/a', {'n': i});
    }
    scene.rewindTo(at(5));
    expect(d.seen, [3, 4, 5]);
    scene.rewindTo(at(6)); // On from there, not from scratch.
    expect(d.seen, [3, 4, 5, 6]);
    scene.rewindTo(at(4));
    expect(d.seen, [2, 3, 4]);
  });

  test('keeps a latched message however old it is', () async {
    final map = _Probe('/map'), other = _Probe('/a');
    final scene = sceneOf([map, other]);
    await send(0, '/map', {'n': 7});
    for (var i = 1; i <= 100; i++) {
      await send(i, '/a', {'n': i});
    }
    scene.rewindTo(at(80));
    expect(map.seen, [7]);
    expect(other.seen, [80]);
    expect(scene.historyCutShort, isFalse);
  });

  test('stays within its memory, and says so', () async {
    final d = _Probe('/a');
    final scene = sceneOf([d], maxHistoryBytes: 10000);
    for (var i = 0; i <= 20; i++) {
      await send(i, '/a', {'n': i, 'data': 'x' * 1000});
    }
    expect(d.historyBytes, lessThanOrEqualTo(10000));
    expect(scene.historyCutShort, isTrue);
    expect(scene.historyStart!.isAfter(at(10)), isTrue);
    scene.rewindTo(at(0)); // Clamped to what is left.
    expect(d.seen.single, greaterThan(10));
  });

  group('costmap patches', () {
    Map<String, Object?> grid() => {
          'header': {'frame_id': 'map'},
          'info': {'width': 3, 'height': 2, 'resolution': 0.5},
          'data': [0, 0, 0, 0, 0, 0],
        };
    Map<String, Object?> patch(int x, int y, int w, int h, List<int> data) => {
          'header': {'frame_id': 'map'},
          'x': x,
          'y': y,
          'width': w,
          'height': h,
          'data': data,
        };

    test('are applied in place, and refused outside the grid', () {
      final patched = patchGrid(grid(), patch(1, 0, 2, 2, [1, 2, 3, 4]))!;
      expect(patched['data'], [0, 1, 2, 0, 3, 4]);
      expect(patched['info'], grid()['info']);
      expect(patchGrid(grid(), patch(2, 0, 2, 1, [1, 2])), isNull);
      expect(patchGrid(grid(), patch(0, 2, 1, 1, [1])), isNull);
      expect(patchGrid(grid(), patch(-1, 0, 1, 1, [1])), isNull);
      expect(patchGrid(grid(), patch(0, 0, 2, 2, [1])), isNull);
    });

    test('update the shown map, and rewind with it', () async {
      final map = MapDisplay()
        ..topic = '/costmap'
        ..type = 'nav_msgs/msg/OccupancyGrid';
      final scene = sceneOf([map]);
      String text() => map.status.text;

      await send(0, '/costmap_updates', patch(0, 0, 1, 1, [100]));
      expect(text(), startsWith('No messages')); // No grid to apply it to.
      await send(1, '/costmap', grid());
      expect(text(), contains('no cell is occupied'));
      await send(5, '/costmap_updates', patch(0, 0, 1, 1, [100]));
      expect(text(), isNot(contains('no cell is occupied')));
      scene.rewindTo(at(3));
      expect(text(), contains('no cell is occupied'));

      scene.active = false;
      expect(
        [
          for (final f in transport.sent)
            if (f['op'] == 'unsubscribe') f['topic'],
        ],
        containsAll(['/costmap', '/costmap_updates']),
      );
    });
  });

  test('cloud colours stay in step when filler points are skipped', () async {
    final floats = Float32List.fromList([
      0, 0, 0, 999, // Filler, with an intensity that would skew the range.
      1, 0, 0, 10, //
      double.nan, 0, 0, 999, //
      2, 0, 0, 20, //
    ]);
    PointField field(String name, int offset) => PointField(
          name: name,
          offset: offset,
          datatype: PointField.float32,
        );
    final msg = PointCloud2(
      height: 1,
      width: 4,
      pointStep: 16,
      rowStep: 64,
      fields: [
        field('x', 0),
        field('y', 4),
        field('z', 8),
        field('intensity', 12),
      ],
      data: floats.buffer.asUint8List(),
    ).toJson();
    final cloud = _Cloud()
      ..topic = '/points'
      ..type = 'sensor_msgs/msg/PointCloud2'
      ..colorBy.value = 'intensity';
    sceneOf([cloud]);
    await send(
        0, '/points', jsonDecode(jsonEncode(msg)) as Map<String, Object?>);
    expect(cloud.last!.xyz, [1, 0, 0, 2, 0, 0]);
    expect(cloud.last!.bins, [0, heightRamp.length - 1]);
  });
}

class _Cloud extends CloudDisplay {
  PointSet? last;

  @override
  void push(PointSet cloud) {
    last = cloud;
    super.push(cloud);
  }
}
