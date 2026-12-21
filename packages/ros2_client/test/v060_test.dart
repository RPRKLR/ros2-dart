// Client behaviour added in 0.6.0: skipping filler points, subscription
// starts, held subscriptions, link health, parameter reads and naming a ROS
// version mismatch.
import 'dart:convert';
import 'dart:typed_data';

import 'package:ros2_client/ros2_client.dart';
import 'package:test/test.dart';

import 'fake_bridge.dart';

void main() {
  setUpAll(registerStandardMessages);

  late FakeBridge bridge;
  late Ros2Client ros;

  Future<void> connect({bool readOnly = false, Duration? idleProbe}) async {
    bridge = FakeBridge();
    ros = Ros2Client(
      Uri.parse('ws://fake:9090'),
      transportFactory: (_) => bridge,
      reconnectPolicy: ReconnectPolicy.none,
      readOnly: readOnly,
      idleProbeInterval: idleProbe,
    );
    await ros.connect();
    addTearDown(ros.close);
  }

  Future<void> settle([int ms = 0]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  /// Answers every call waiting for [service], and forgets it was made.
  void answer(String service, Map<String, Object?> values) {
    final calls = bridge
        .opsOf('call_service')
        .where((c) => c['service'] == service)
        .toList();
    expect(calls, isNotEmpty, reason: 'nobody called $service');
    for (final call in calls) {
      bridge.sent.remove(call);
      bridge.emit(jsonEncode({
        'op': 'service_response',
        'id': call['id'],
        'service': service,
        'result': true,
        'values': values,
      }));
    }
  }

  List<Object?> topicsOf(String op) =>
      [for (final f in bridge.opsOf(op)) f['topic']];

  test('xyz can skip points at the origin, and says which it kept', () {
    final data = Float32List.fromList([
      0, 0, 0, 9, //
      1, 2, 3, 10, //
      0, 0, 0, 9, //
      0, 0, 5, 11, //
    ]);
    final cloud = PointCloud2(
      height: 1,
      width: 4,
      pointStep: 16,
      rowStep: 64,
      fields: const [
        PointField(name: 'x', offset: 0, datatype: PointField.float32),
        PointField(name: 'y', offset: 4, datatype: PointField.float32),
        PointField(name: 'z', offset: 8, datatype: PointField.float32),
      ],
      data: data.buffer.asUint8List(),
    );
    final kept = <int>[];
    expect(cloud.reader().xyz(skipZero: true, kept: kept), [1, 2, 3, 0, 0, 5]);
    expect(kept, [1, 3]);
    expect(cloud.reader().xyz(), hasLength(12));
  });

  group('holdSubscriptions', () {
    test('drops all but the exceptions, and brings them back', () async {
      await connect();
      final subs = [
        for (final t in ['/cloud', '/alerts'])
          ros.subscribeJson(t).listen((_) {}),
      ];
      await settle();
      bridge.sent.clear();

      ros.holdSubscriptions(except: {'/alerts'});
      expect(topicsOf('unsubscribe'), ['/cloud']);

      // Subscribed and cancelled while held: the bridge hears of neither.
      final late = ros.subscribeJson('/late').listen((_) {});
      final gone = ros.subscribeJson('/gone').listen((_) {});
      await gone.cancel();
      expect(topicsOf('subscribe'), isEmpty);
      expect(topicsOf('unsubscribe'), ['/cloud']);

      ros.releaseSubscriptions();
      expect(topicsOf('subscribe'), ['/cloud', '/late']);
      for (final s in [...subs, late]) {
        await s.cancel();
      }
    });

    test('keeps the idle probe, or a hidden app would look offline', () async {
      await connect(idleProbe: const Duration(hours: 1));
      await settle();
      ros.holdSubscriptions();
      expect(topicsOf('unsubscribe'), isEmpty);
    });
  });

  test('subscribedAt moves when a subscription starts again', () async {
    await connect();
    final sub = ros.subscribeJson('/goals').listen((_) {});
    final first = ros.statsFor('/goals')!.subscribedAt!;
    await settle(5);
    ros
      ..holdSubscriptions()
      ..releaseSubscriptions();
    expect(ros.statsFor('/goals')!.subscribedAt!.isAfter(first), isTrue);
    await sub.cancel();
  });

  test('a restarted latched topic is not replayed twice', () async {
    await connect();
    const qos = QosProfile(depth: 5, durability: Durability.transientLocal);
    void deliver() => bridge.emit(jsonEncode({
          'op': 'publish',
          'topic': '/latched',
          'msg': {'data': 'one'}
        }));
    final a = ros.subscribe<StringMsg>('/latched', qos: qos).listen((_) {});
    deliver();
    await settle();
    ros
      ..holdSubscriptions()
      ..releaseSubscriptions();
    deliver(); // The publisher's history, again.
    await settle();
    final late = <String>[];
    final b = ros
        .subscribe<StringMsg>('/latched', qos: qos)
        .listen((m) => late.add(m.data));
    await settle();
    expect(late, ['one']);
    await a.cancel();
    await b.cancel();
  });

  group('LinkMonitor', () {
    test('good, slow and stuck, but never stuck without rosapi', () async {
      await connect();
      final link = LinkMonitor(
        ros,
        every: const Duration(milliseconds: 10),
        timeout: const Duration(milliseconds: 60),
        slowAfter: const Duration(milliseconds: 35),
      );
      addTearDown(link.dispose);

      Future<void> asked([int times = 1]) async {
        while (bridge.opsOf('call_service').length < times) {
          await settle(1);
        }
      }

      // Asked again only once the first question timed out unanswered.
      final watch = Stopwatch()..start();
      await asked(2);
      expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(55));
      expect(link.health, LinkHealth.good);
      expect(link.delay, isNull);

      answer('/rosapi/get_time', const {});
      await settle();
      expect(link.health, LinkHealth.good);
      expect(link.delay, isNotNull);

      await asked();
      await settle(40);
      answer('/rosapi/get_time', const {});
      await settle();
      expect(link.health, LinkHealth.slow);

      await asked(2);
      expect(link.health, LinkHealth.stuck);
    });

    test('a refusal is an answer: the link is not stuck', () async {
      await connect();
      final link = LinkMonitor(ros, every: const Duration(milliseconds: 5));
      addTearDown(link.dispose);
      await settle();
      answer('/rosapi/get_time', const {});
      while (bridge.opsOf('call_service').isEmpty) {
        await settle(1);
      }
      final call = bridge.lastOf('call_service')!;
      bridge.emit(jsonEncode({
        'op': 'service_response',
        'id': call['id'],
        'service': call['service'],
        'result': false,
        'values': 'Service does not exist',
      }));
      await settle();
      expect(link.health, LinkHealth.good);
      expect(link.delay, isNull);
    });

    test('does not stop the idle probe finding a dead link', () async {
      await connect(idleProbe: const Duration(milliseconds: 40));
      final link = LinkMonitor(
        ros,
        every: const Duration(milliseconds: 5),
        timeout: const Duration(seconds: 5),
      );
      addTearDown(link.dispose);
      await settle(400);
      expect(ros.isConnected, isFalse);
    });
  });

  group('nodeParameters', () {
    test('reads typed values on a read-only client', () async {
      await connect(readOnly: true);
      final result = ros.nodeParameters('/controller');
      answer('/controller/list_parameters', {
        'result': {
          'names': ['use_sim_time', 'gains', 'rate', 'unset', 'blob'],
        },
      });
      await settle();
      expect(bridge.lastOf('call_service')!['args'], {
        'names': ['blob', 'gains', 'rate', 'unset', 'use_sim_time'],
      });
      // uint8[], so base64. A byte array asked for would silence the rest.
      answer('/controller/get_parameter_types', {
        'types': base64Encode([5, 8, 3, 0, 1]),
      });
      await settle();
      expect(bridge.lastOf('call_service')!['args'], {
        'names': ['gains', 'rate', 'unset', 'use_sim_time'],
      });
      answer('/controller/get_parameters', {
        'values': [
          {
            'type': 8,
            'double_array_value': [0.5, 1.5]
          },
          {'type': 3, 'double_value': 20.0, 'integer_value': 0},
          {'type': 0},
          {'type': 1, 'bool_value': true},
        ],
      });
      expect(await result, {
        'gains': [0.5, 1.5],
        'rate': 20.0,
        'unset': null,
        'use_sim_time': true,
      });
    });

    test('an empty answer to named parameters is an error', () async {
      await connect();
      final result = ros.nodeParameters('/n');
      answer('/n/list_parameters', {
        'result': {
          'names': ['a'],
        },
      });
      await settle();
      // Refused, as by a bridge that allows only the other two.
      final types = bridge.lastOf('call_service')!;
      bridge.emit(jsonEncode({
        'op': 'service_response',
        'id': types['id'],
        'service': types['service'],
        'result': false,
        'values': 'refused',
      }));
      await settle();
      final failed = expectLater(result, throwsA(isA<ServiceCallException>()));
      // What rclcpp sends when any one name is undeclared.
      answer('/n/get_parameters', {'values': <Object?>[]});
      await failed;
    });

    test('a read-only client still cannot set one', () async {
      await connect(readOnly: true);
      for (final s in ['set_parameters', 'set_parameters_atomically']) {
        await expectLater(ros.callServiceJson('/n/$s', const {}),
            throwsA(isA<ReadOnlyClientError>()));
      }
    });
  });

  test('a silent topic names the bridge distro as a possible cause', () async {
    await connect();
    final sub = ros.subscribeJson('/feedback', type: 'a/msg/B').listen((_) {});
    final result = ros.diagnoseTopic('/feedback');
    await settle();
    answer('/rosapi/publishers', {
      'publishers': ['/nav']
    });
    answer('/rosapi/topic_type', {'type': 'a/msg/B'});
    await settle();
    answer('/rosapi/get_ros_version', {'version': 2, 'distro': 'lyrical'});
    final d = await result;
    expect(d.bridgeDistro, 'lyrical');
    expect(d.explanation, contains('another ROS version'));
    expect(d.explanation, contains('(lyrical)'));
    await sub.cancel();
  });

  test('a diagnosis stands without the distro', () async {
    await connect();
    final result =
        ros.diagnoseTopic('/t', timeout: const Duration(milliseconds: 40));
    await settle();
    answer('/rosapi/publishers', {
      'publishers': ['/nav']
    });
    answer('/rosapi/topic_type', {'type': 'a/msg/B'});
    expect((await result).health, TopicHealth.silent);
  });

  test('holdLast answers as of a moment, never from after it', () {
    final buffer = TfBuffer();
    for (final sec in [100, 101]) {
      buffer.setTransform(RosTransformStamped(
        header: Header(frameId: 'map', stamp: RosTime(sec: sec)),
        childFrameId: 'odom',
        transform: RosTransform(translation: Vector3(x: sec - 100.0)),
      ));
    }
    double at(int sec) => buffer
        .lookupOrThrow('map', 'odom', time: RosTime(sec: sec), holdLast: true)
        .translation
        .x;
    expect(at(105), 1);
    expect(at(100), 0);
    expect(() => at(98), throwsA(isA<TfException>()));
  });
}
