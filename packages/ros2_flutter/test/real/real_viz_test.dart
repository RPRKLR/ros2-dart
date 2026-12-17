// The 3D view against a REAL rosbridge: a latched map published before the
// view opened, a point cloud and a laser scan, placed through a real tf
// tree. Skipped unless asked for.
//
// Setup, with the fixtures in ros2_client/tool/robot_fixtures:
//   ros2 launch rosbridge_server rosbridge_websocket_launch.xml
//   python3 map_pub.py & python3 sensor_pub.py & python3 tf_pub.py &
//   ros2 run tf2_ros static_transform_publisher --frame-id base_link \
//     --child-frame-id lidar &
//
//   flutter test --run-skipped -t real-bridge test/real
@Tags(['real-bridge'])
library;

import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ros2_flutter/ros2_flutter.dart';
import 'package:ros2_flutter/viz.dart';

void main() {
  setUpAll(registerStandardMessages);

  testWidgets('the displays receive and place real data', (tester) async {
    // flutter_test answers every HTTP request with a 400, WebSockets too.
    HttpOverrides.global = null;
    final uri = Uri.parse(
      Platform.environment['ROSBRIDGE'] ?? 'ws://127.0.0.1:9090',
    );
    final client = Ros2Client(uri);
    await tester.runAsync(() => client.connect());

    final map = MapDisplay()
      ..name = 'Map'
      ..topic = '/map'
      ..type = 'nav_msgs/msg/OccupancyGrid';
    final cloud = CloudDisplay()
      ..name = 'Cloud'
      ..topic = '/points'
      ..type = 'sensor_msgs/msg/PointCloud2';
    final scan = ScanDisplay()
      ..name = 'Scan'
      ..topic = '/scan'
      ..type = 'sensor_msgs/msg/LaserScan';
    final missing = PathDisplay()
      ..name = 'Nothing'
      ..topic = '/no_such_plan'
      ..type = 'nav_msgs/msg/Path';
    final scene = VizScene(
      client,
      displays: [GridDisplay(), map, cloud, scan, missing, TfDisplay()],
    )..chosenFrame = 'map';

    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: RosConnection.withClient(
          client: client,
          child: Scaffold(body: RosVizView(scene: scene)),
        ),
      ),
    );
    for (var i = 0; i < 16; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await tester.pump();
    }

    // Read the silent display's status on real time, as an app does: its
    // diagnosis is a rosapi query, and on the test's fake clock the reply
    // would wait for a frame that never comes.
    await tester.runAsync(() async {
      for (var i = 0; i < 10 && missing.status.text.startsWith('No'); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    });

    String describe(VizDisplay d) => '${d.name}: ${d.status}';
    for (final d in scene.displays) {
      // ignore: avoid_print
      print(describe(d));
    }
    expect(map.status.level, VizLevel.ok, reason: describe(map));
    expect(cloud.status.level, VizLevel.ok, reason: describe(cloud));
    expect(scan.status.level, VizLevel.ok, reason: describe(scan));
    // Silent for over five seconds, so asked why: nothing publishes it.
    expect(missing.status.text, contains('/no_such_plan'));
    expect(missing.status.text, isNot(contains('No messages')));
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    scene.dispose();
    await tester.runAsync(() => client.close());
  });
}
