import 'dart:convert';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ros2_flutter/ros2_flutter.dart';
import 'package:ros2_flutter/viz.dart';

import 'support/fake_client.dart';

/// Answers every pending rosapi call the way an empty graph would, except
/// [publishers] and [types] by topic.
void answerRosapi(
  FakeTransport transport, {
  Map<String, List<String>> publishers = const {},
  Map<String, String> types = const {},
}) {
  for (final call in transport.sent.where((f) => f['op'] == 'call_service')) {
    final topic = (call['args'] as Map?)?['topic'];
    final values = switch (call['service']) {
      '/rosapi/publishers' => {'publishers': publishers[topic] ?? <String>[]},
      '/rosapi/topic_type' => {'type': types[topic] ?? ''},
      '/rosapi/get_ros_version' => {'version': 2, 'distro': 'jazzy'},
      '/rosapi/topics' => {
          'topics': types.keys.toList(),
          'types': types.values.toList(),
        },
      _ => null,
    };
    if (values == null) continue;
    transport.emit({
      'op': 'service_response',
      'id': call['id'],
      'service': call['service'],
      'result': true,
      'values': values,
    });
  }
  transport.sent.removeWhere((f) => f['op'] == 'call_service');
}

void main() {
  setUpAll(registerStandardMessages);

  late FakeTransport transport;
  late Ros2Client client;

  setUp(() => (:client, :transport) = fakeClient());
  tearDown(() => client.close());

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: RosConnection.withClient(
          client: client,
          child: Scaffold(body: child),
        ),
      ),
    );
    await tester.pump();
  }

  test('RosConnection defaults to CBOR, as Ros2Client does', () {
    final a = RosConnection(uri: Uri.parse('ws://x'), child: const SizedBox());
    expect(a.defaultCompression, Compression.cbor);
    final b = RosConnection.withClient(client: client, child: const SizedBox());
    expect(b.defaultCompression, Compression.cbor);
  });

  group('RosVizView', () {
    testWidgets('subscribes the shown displays, with automatic QoS', (
      tester,
    ) async {
      final scene = VizScene(client);
      addTearDown(scene.dispose);
      await pump(tester, RosVizView(scene: scene));

      final subscribed = {
        for (final f in transport.sent)
          if (f['op'] == 'subscribe') f['topic']: f,
      };
      // Enabled defaults with a topic; the hidden global costmap is not.
      expect(subscribed.keys, containsAll(['/map', '/local_costmap/costmap']));
      expect(subscribed.keys, isNot(contains('/global_costmap/costmap')));
      expect(subscribed['/map']!.containsKey('qos'), isFalse);
      expect(find.byType(RosDisplaysPanel), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      final unsubscribed = {
        for (final f in transport.sent)
          if (f['op'] == 'unsubscribe') f['topic'],
      };
      expect(unsubscribed, containsAll(['/map', '/local_costmap/costmap']));
    });

    testWidgets('a silent display says why', (tester) async {
      VizDisplay.diagnoseAfter = Duration.zero;
      addTearDown(() => VizDisplay.diagnoseAfter = const Duration(seconds: 5));
      final scene = VizScene(
        client,
        displays: [
          PathDisplay()
            ..name = 'Plan'
            ..topic = '/plan'
            ..type = 'nav_msgs/msg/Path',
        ],
      );
      addTearDown(scene.dispose);
      await pump(tester, RosVizView(scene: scene));

      // The panel refreshes statuses twice a second.
      await tester.pump(const Duration(milliseconds: 600));
      answerRosapi(
        transport,
        publishers: {
          '/plan': ['/planner_server']
        },
        types: {'/plan': 'nav_msgs/msg/Path'},
      );
      await tester.pump();
      answerRosapi(transport); // Silent, so asked for the distro too.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.textContaining('/planner_server publishes /plan'), findsOne);
    });
  });

  testWidgets('the 3D view gets static frames another listener already has', (
    tester,
  ) async {
    await pump(tester, const RosTfTreeView());
    transport.publish('/tf_static', {
      'transforms': [
        {
          'header': {
            'stamp': {'sec': 0, 'nanosec': 0},
            'frame_id': 'base_link',
          },
          'child_frame_id': 'laser',
          'transform': {
            'translation': {'x': 0.2, 'y': 0.0, 'z': 0.0},
            'rotation': {'x': 0.0, 'y': 0.0, 'z': 0.0, 'w': 1.0},
          },
        },
      ],
    });
    await tester.pump();

    final scene = VizScene(client, displays: []);
    addTearDown(scene.dispose);
    await tester.pump();
    expect(scene.tf.buffer.parentOf('laser'), 'base_link');

    scene.paused = true;
    scene.paused = false;
    await tester.pump();
    expect(scene.tf.buffer.parentOf('laser'), 'base_link');
  });

  group('VizScene', () {
    test('saves and restores, custom kinds included', () {
      List<SceneBox> body(RosTransform base, JointState? joints) => [
            SceneBox(base, 0.6, 0.3, 0.2, const Color(0xFFFFFFFF)),
          ];
      final robot = VizDisplayKind.robotModel(body, label: 'My robot');
      final kinds = [...VizDisplayKind.builtIn, robot];
      var saves = 0;
      final scene = VizScene(client, kinds: kinds, onChanged: () => saves++);
      addTearDown(scene.dispose);
      scene
        ..add(robot.create()..topic = '/joint_states')
        ..setFrame('odom');
      expect(saves, 2);
      final saved = jsonDecode(jsonEncode(scene.toJson()));

      final other = VizScene(client, kinds: kinds, displays: []);
      addTearDown(other.dispose);
      expect(other.restore((saved as Map).cast()), isTrue);
      expect(other.chosenFrame, 'odom');
      expect(other.displays.last.kind, same(robot));
      expect(other.displays.last.topic, '/joint_states');

      // Without the custom kind it is skipped, not an error.
      final plain = VizScene(client, displays: []);
      addTearDown(plain.dispose);
      expect(plain.restore(saved.cast()), isTrue);
      expect(plain.displays.any((d) => d.kind.id == 'robot'), isFalse);
    });
  });

  group('RosMessageView', () {
    testWidgets('shows fields, shortens arrays and reports tapped numbers', (
      tester,
    ) async {
      final tapped = <List<Object>>[];
      await pump(
        tester,
        RosMessageView(topic: '/odom', onNumberTap: tapped.add, maxItems: 3),
      );
      transport.publish('/odom', {
        'pose': {
          'position': {'x': 1.5, 'y': 0.0},
        },
        'ranges': [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0],
      });
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('1.50000'), findsOneWidget);
      expect(find.textContaining('9 values'), findsOneWidget);
      await tester.tap(find.textContaining('1.50000'));
      expect(tapped, [
        ['pose', 'position', 'x'],
      ]);
      expect(pathLabel(tapped.single), 'pose.position.x');
    });

    testWidgets('asks for JSON for a type it has no codec for', (
      tester,
    ) async {
      await pump(
        tester,
        const RosMessageView(
          topic: '/diag',
          type: 'diagnostic_msgs/msg/DiagnosticArray',
        ),
      );
      await pump(
        tester,
        const RosMessageView(topic: '/odom', type: 'nav_msgs/msg/Odometry'),
      );
      final compression = {
        for (final f in transport.sent)
          if (f['op'] == 'subscribe') f['topic']: f['compression'],
      };
      expect(compression['/diag'], 'none');
      expect(compression['/odom'], 'cbor');
    });

    test('formatMessage reads like ros2 topic echo', () {
      expect(
        formatMessage({
          'header': {'frame_id': 'map'},
          'data': [1, 2, 3, 4],
        }, maxItems: 2),
        'header:\n  frame_id: map\ndata: [1, 2, … 4 values]\n',
      );
    });
  });

  group('RosTfTreeView', () {
    testWidgets('shows static frames, rates and a split tree', (tester) async {
      await pump(tester, const RosTfTreeView());
      Map<String, Object?> tf(String parent, String child, int nanosec) => {
            'transforms': [
              {
                'header': {
                  'stamp': {'sec': 1, 'nanosec': nanosec},
                  'frame_id': parent,
                },
                'child_frame_id': child,
                'transform': {
                  'translation': {'x': 0.0, 'y': 0.0, 'z': 0.0},
                  'rotation': {'x': 0.0, 'y': 0.0, 'z': 0.0, 'w': 1.0},
                },
              },
            ],
          };
      for (var i = 0; i < 5; i++) {
        transport.publish('/tf', tf('odom', 'base_link', i * 100000000));
      }
      transport.publish('/tf_static', tf('camera_mount', 'camera', 0));
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.text('10 Hz'), findsOneWidget);
      expect(find.text('static'), findsOneWidget);
      expect(find.textContaining('split into 2 parts'), findsOneWidget);
    });
  });

  group('RosLogView', () {
    testWidgets('filters by level and text', (tester) async {
      final store = RosLogStore(client);
      addTearDown(store.dispose);
      await pump(tester, RosLogView(store: store));
      await tester.pump();
      for (final (level, node, msg) in [
        (10, 'planner', 'debug detail'),
        (20, 'planner', 'planning'),
        (40, 'controller', 'no valid control'),
      ]) {
        transport.publish('/rosout', {
          'stamp': {'sec': 1, 'nanosec': 0},
          'level': level,
          'name': node,
          'msg': msg,
        });
      }
      // Delivered during the first frame; shown in the next.
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('debug detail'), findsNothing);
      expect(find.textContaining('planning'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'controller');
      await tester.pump();
      expect(find.textContaining('planning'), findsNothing);
      expect(find.textContaining('no valid control'), findsOneWidget);
    });
  });
}
