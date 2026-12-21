// Client behaviour added in 0.5.0: automatic QoS, JSON for types rosbridge
// cannot send in CBOR, per-subscription statistics, topic diagnosis and the
// read-only client.
import 'dart:async';
import 'dart:convert';

import 'package:ros2_client/ros2_client.dart';
import 'package:ros2_client/src/codegen/cbor_safety.dart';
import 'package:ros2_client/src/codegen/interface_parser.dart';
import 'package:ros2_client/src/codegen/library_writer.dart';
import 'package:ros2_client/src/topic_stats.dart';
import 'package:test/test.dart';

import 'fake_bridge.dart';

void main() {
  setUpAll(registerStandardMessages);

  late FakeBridge bridge;
  late Ros2Client ros;

  Future<void> connect({bool readOnly = false}) async {
    bridge = FakeBridge();
    ros = Ros2Client(
      Uri.parse('ws://fake:9090'),
      transportFactory: (_) => bridge,
      reconnectPolicy: ReconnectPolicy.none,
      readOnly: readOnly,
    );
    await ros.connect();
  }

  tearDown(() async {
    await ros.close();
  });

  group('QosProfile.auto', () {
    test('sends no qos, so the bridge matches the publishers', () async {
      await connect();
      final sub =
          ros.subscribe<Odometry>('/odom', qos: QosProfile.auto).listen((_) {});
      await Future<void>.delayed(Duration.zero);
      final frame = bridge.lastOf('subscribe')!;
      expect(frame.containsKey('qos'), isFalse);
      await sub.cancel();
    });

    test('is the default for subscribeJson, not for subscribe', () async {
      await connect();
      final a = ros.subscribeJson('/a').listen((_) {});
      final b = ros.subscribe<Odometry>('/b').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      final frames = {for (final f in bridge.opsOf('subscribe')) f['topic']: f};
      expect(frames['/a']!.containsKey('qos'), isFalse);
      expect(frames['/b']!['qos'], isA<Map<String, Object?>>());
      await a.cancel();
      await b.cancel();
    });

    test('is refused for an advertise', () async {
      await connect();
      expect(() => ros.advertise<Twist>('/cmd_vel', qos: QosProfile.auto),
          throwsArgumentError);
    });
  });

  group('readOnly', () {
    test('refuses everything that could act on the robot', () async {
      await connect(readOnly: true);
      expect(() => ros.advertise<Twist>('/cmd_vel'),
          throwsA(isA<ReadOnlyClientError>()));
      expect(() => ros.publishOnce<Twist>('/cmd_vel', const Twist()),
          throwsA(isA<ReadOnlyClientError>()));
      expect(
          () => ros.sendGoal<double, double, double>('/spin', 1.0,
              codec: ActionCodec<double, double, double>(
                actionType: 'x/action/Spin',
                encodeGoal: (g) => {'g': g},
                decodeFeedback: (_) => 0,
                decodeResult: (_) => 0,
              )),
          throwsA(isA<ReadOnlyClientError>()));
      await expectLater(ros.callServiceJson('/reset', const {}),
          throwsA(isA<ReadOnlyClientError>()));
      await expectLater(
          ros.setParam('/node:p', 1), throwsA(isA<ReadOnlyClientError>()));
      await Future<void>.delayed(Duration.zero);
      for (final op in [
        'advertise',
        'publish',
        'send_action_goal',
        'call_service'
      ]) {
        expect(bridge.opsOf(op), isEmpty, reason: op);
      }
    });

    test('still subscribes and queries rosapi', () async {
      await connect(readOnly: true);
      final sub = ros.subscribe<Odometry>('/odom').listen((_) {});
      final topics = ros.callServiceJson('/rosapi/topics', const {});
      await Future<void>.delayed(Duration.zero);
      expect(bridge.opsOf('subscribe'), hasLength(1));
      final call = bridge.lastOf('call_service')!;
      expect(call['service'], '/rosapi/topics');
      bridge.emit('{"op":"service_response","id":"${call['id']}",'
          '"service":"/rosapi/topics","result":true,'
          '"values":{"topics":[],"types":[]}}');
      expect(await topics, contains('topics'));
      await sub.cancel();
    });

    test('probes an idle link with rosapi, never a publish', () async {
      bridge = FakeBridge();
      ros = Ros2Client(
        Uri.parse('ws://fake:9090'),
        transportFactory: (_) => bridge,
        reconnectPolicy: ReconnectPolicy.none,
        readOnly: true,
        idleProbeInterval: const Duration(milliseconds: 30),
      );
      await ros.connect();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(bridge.opsOf('advertise'), isEmpty);
      expect(bridge.opsOf('publish'), isEmpty);
      final probes = bridge
          .opsOf('call_service')
          .where((c) => c['service'] == '/rosapi/get_time');
      expect(probes, isNotEmpty);
      // Two unanswered probes are a dead link, as for the publishing probe.
      expect(ros.state, isNot(RosConnectionState.connected));
    });
  });

  group('CBOR-unsafe types', () {
    // A stand-in for a generated codec of a type with a `byte` field.
    final unsafe = MessageCodec<JsonMessage>(
      rosType: 'test_msgs/msg/WithByte',
      fromJson: (json) => JsonMessage('test_msgs/msg/WithByte', json),
      toJson: (m) => m.data,
      cborSafe: false,
    );

    test('subscribe in JSON unless told otherwise', () async {
      await connect();
      final a = ros.subscribe<JsonMessage>('/a', codec: unsafe).listen((_) {});
      final b = ros.subscribe<Odometry>('/b').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      final frames = {for (final f in bridge.opsOf('subscribe')) f['topic']: f};
      expect(frames['/a']!['compression'], 'none');
      expect(frames['/b']!['compression'], 'cbor');
      await a.cancel();
      await b.cancel();
    });

    test('an explicit CBOR is honoured, with a warning', () async {
      await connect();
      final statuses = <RosStatus>[];
      final st = ros.status.listen(statuses.add);
      final a = ros
          .subscribe<JsonMessage>('/a',
              codec: unsafe, compression: Compression.cbor)
          .listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(bridge.lastOf('subscribe')!['compression'], 'cbor');
      expect(statuses.map((s) => s.message), contains(contains('byte')));
      await a.cancel();
      await st.cancel();
    });

    test('subscribeJson looks the type up in the registry', () async {
      MessageRegistry.register(unsafe);
      await connect();
      final a = ros
          .subscribeJson('/a', type: 'test_msgs/msg/WithByte')
          .listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(bridge.lastOf('subscribe')!['compression'], 'none');
      await a.cancel();
    });

    test('the generator marks byte types, nested ones included', () {
      final writer = LibraryWriter(
        package: 'test_msgs',
        messages: [
          InterfaceParser.parseMessage('byte level',
              package: 'test_msgs', name: 'WithByte'),
          InterfaceParser.parseMessage('WithByte[] items',
              package: 'test_msgs', name: 'Holder'),
          InterfaceParser.parseMessage('char c\nuint8[] data',
              package: 'test_msgs', name: 'Plain'),
        ],
      );
      final byteTypes = CborSafety.byteTypes(writer.messages);
      expect(byteTypes, {'test_msgs/WithByte', 'test_msgs/Holder'});
      final code = LibraryWriter(
        package: 'test_msgs',
        messages: writer.messages,
        byteTypes: byteTypes,
      ).write();
      String registration(String name) {
        final i = code.indexOf("rosType: 'test_msgs/msg/$name'");
        return code.substring(i, code.indexOf('));', i));
      }

      expect(registration('WithByte'), contains('cborSafe: false'));
      expect(registration('Holder'), contains('cborSafe: false'));
      expect(registration('Plain'), isNot(contains('cborSafe')));
    });
  });

  group('statistics', () {
    String frame(String topic, Object msg) =>
        jsonEncode({'op': 'publish', 'topic': topic, 'msg': msg});

    test('counts messages and the bytes they arrived as', () async {
      await connect();
      final sub = ros.subscribeJson('/chatter').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(ros.statsFor('/chatter')!.messageCount, 0);
      final f = frame('/chatter', {'data': 'x' * 100});
      for (var i = 0; i < 4; i++) {
        bridge.emit(f);
      }
      await Future<void>.delayed(Duration.zero);
      final stats = ros.statsFor('/chatter')!;
      expect(stats.messageCount, 4);
      expect(stats.lastMessageAt, isNotNull);
      expect(stats.rate, greaterThan(0));
      // bytes/s over the same span as the rate: four frames' worth.
      expect(stats.bytesPerSecond / stats.rate, closeTo(f.length, 1e-6));
      expect(ros.statsFor('/other'), isNull);
      await sub.cancel();
      expect(ros.statsFor('/chatter'), isNull);
    });

    test('rate falls to zero once a topic goes quiet', () {
      final t0 = DateTime(2026);
      final counter = TopicCounter('/t', now: t0);
      for (var i = 0; i < 10; i++) {
        counter.record(10, t0.add(Duration(milliseconds: 500 + i * 100)));
      }
      // 10 messages over the first 1.5 s.
      expect(
          counter.snapshot(0, t0.add(const Duration(milliseconds: 1500))).rate,
          closeTo(10 / 1.5, 1e-9));
      // A window after the last message, none are left.
      final later = counter.snapshot(0, t0.add(const Duration(seconds: 8)));
      expect(later.rate, 0);
      expect(later.messageCount, 10);
    });

    test('reports backpressure drops, decode errors and throttling', () async {
      await connect();
      final quiet = ros
          .subscribe<Odometry>('/odom',
              throttleRate: 200, backpressure: Backpressure.latest)
          .listen((_) {});
      quiet.pause();
      await Future<void>.delayed(Duration.zero);
      for (var i = 0; i < 5; i++) {
        bridge.emit(frame('/odom', {}));
      }
      await Future<void>.delayed(Duration.zero);
      // Latest keeps one of the five; the rest are dropped undecoded.
      quiet.resume();
      // A message of the wrong shape: a string where a Header belongs.
      await Future<void>.delayed(Duration.zero);
      bridge.emit(frame('/odom', {'header': 'not a header'}));
      await Future<void>.delayed(Duration.zero);
      final stats = ros.statsFor('/odom')!;
      expect(stats.messageCount, 6);
      expect(stats.droppedCount, 4);
      expect(stats.decodeErrors, 1);
      expect(stats.isThrottled, isTrue);
      expect(stats.throttleRate, 200);
      await quiet.cancel();
    });
  });

  group('diagnoseTopic', () {
    /// Answers the next /rosapi/publishers and /rosapi/topic_type calls.
    Future<TopicDiagnosis> diagnose(String topic,
        {required List<String> publishers, required String type}) async {
      final result = ros.diagnoseTopic(topic);
      await Future<void>.delayed(Duration.zero);
      for (final call in bridge.opsOf('call_service')) {
        final values = switch (call['service']) {
          '/rosapi/publishers' => {'publishers': publishers},
          '/rosapi/topic_type' => {'type': type},
          _ => null,
        };
        if (values == null) continue;
        bridge.emit(jsonEncode({
          'op': 'service_response',
          'id': call['id'],
          'service': call['service'],
          'result': true,
          'values': values,
        }));
      }
      bridge.sent.clear();
      // A silent topic is followed by a look at the bridge's distro.
      await Future<void>.delayed(Duration.zero);
      final distro = bridge.lastOf('call_service');
      if (distro != null) {
        bridge.emit(jsonEncode({
          'op': 'service_response',
          'id': distro['id'],
          'service': distro['service'],
          'result': true,
          'values': {'version': 2, 'distro': 'jazzy'},
        }));
        bridge.sent.clear();
      }
      return result;
    }

    test('a receiving topic needs no query', () async {
      await connect();
      final sub = ros.subscribeJson('/chatter').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      bridge.emit(jsonEncode({
        'op': 'publish',
        'topic': '/chatter',
        'msg': {'data': 'hi'}
      }));
      await Future<void>.delayed(Duration.zero);
      bridge.sent.clear();
      final d = await ros.diagnoseTopic('/chatter');
      expect(d.health, TopicHealth.receiving);
      expect(bridge.opsOf('call_service'), isEmpty);
      await sub.cancel();
    });

    test('tells the silent cases apart', () async {
      await connect();
      final sub = ros.subscribe<Odometry>('/odom').listen((_) {});
      await Future<void>.delayed(Duration.zero);

      expect((await diagnose('/odom', publishers: [], type: '')).health,
          TopicHealth.noSuchTopic);
      expect(
          (await diagnose('/odom',
                  publishers: [], type: 'nav_msgs/msg/Odometry'))
              .health,
          TopicHealth.noPublisher);
      final mismatch = await diagnose('/odom',
          publishers: ['/ekf'], type: 'geometry_msgs/msg/PoseStamped');
      expect(mismatch.health, TopicHealth.typeMismatch);
      expect(mismatch.explanation, contains('geometry_msgs/msg/PoseStamped'));
      // The short spelling is the same type, not a mismatch.
      final silent = await diagnose('/odom',
          publishers: ['/ekf'], type: 'nav_msgs/Odometry');
      expect(silent.health, TopicHealth.silent);
      expect(silent.explanation, contains('/ekf publishes /odom'));
      await sub.cancel();
    });
  });

  group('latched topics shared by two listeners', () {
    String frame(String topic, Object msg) =>
        jsonEncode({'op': 'publish', 'topic': topic, 'msg': msg});

    test('a later transient-local listener gets what was latched', () async {
      await connect();
      final first = <String>[];
      final a = ros
          .subscribe<StringMsg>('/latched', qos: QosProfile.transientLocal)
          .listen((m) => first.add(m.data));
      await Future<void>.delayed(Duration.zero);
      bridge.emit(frame('/latched', {'data': 'one'}));
      bridge.emit(frame('/latched', {'data': 'two'}));
      await Future<void>.delayed(Duration.zero);
      expect(first, ['one', 'two']);

      // Joins the existing bridge subscription: the bridge sends nothing new.
      final second = <String>[];
      final b = ros
          .subscribe<StringMsg>('/latched',
              qos: const QosProfile(
                  depth: 1, durability: Durability.transientLocal))
          .listen((m) => second.add(m.data));
      await Future<void>.delayed(Duration.zero);
      expect(bridge.opsOf('subscribe'), hasLength(1));
      // Up to the bridge subscription's depth (transientLocal: 1).
      expect(second, ['two']);
      await a.cancel();
      await b.cancel();
    });

    test('a volatile topic is not replayed', () async {
      await connect();
      final a = ros.subscribe<StringMsg>('/chatter').listen((_) {});
      await Future<void>.delayed(Duration.zero);
      bridge.emit(frame('/chatter', {'data': 'old'}));
      await Future<void>.delayed(Duration.zero);
      final second = <String>[];
      final b = ros
          .subscribe<StringMsg>('/chatter')
          .listen((m) => second.add(m.data));
      await Future<void>.delayed(Duration.zero);
      expect(second, isEmpty);
      await a.cancel();
      await b.cancel();
    });
  });
}
