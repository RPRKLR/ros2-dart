// The 0.5.0 client features against a REAL rosbridge: statistics, topic
// diagnosis, the read-only client and JSON for types CBOR cannot carry.
//
// Setup:
//   ros2 launch rosbridge_server rosbridge_websocket_launch.xml
//   python3 tool/robot_fixtures/qos_pub.py
//
//   dart run example/real_v050_check.dart [ws://127.0.0.1:9090]
import 'dart:async';

import 'package:ros2_client/ros2_client.dart';

var failed = 0;

void check(String name, bool ok, [Object detail = '']) {
  if (!ok) failed++;
  print('${ok ? 'ok  ' : 'FAIL'}  $name  $detail');
}

Future<void> main(List<String> args) async {
  registerStandardMessages();
  final uri = Uri.parse(args.isNotEmpty ? args.first : 'ws://127.0.0.1:9090');
  final ros = Ros2Client(uri);
  await ros.connect();

  // --- statistics, on a 10 Hz reliable topic
  final sub = ros
      .subscribeJson('/qos/reliable', type: 'std_msgs/msg/String')
      .listen((_) {});
  await Future<void>.delayed(const Duration(seconds: 4));
  final stats = ros.statsFor('/qos/reliable')!;
  check('stats: rate near the published 10 Hz',
      stats.rate > 7 && stats.rate < 13, stats);
  check('stats: bandwidth is counted', stats.bytesPerSecond > 0);

  // --- diagnosis
  Future<TopicHealth> health(String topic) async =>
      (await ros.diagnoseTopic(topic, grace: const Duration(seconds: 1)))
          .health;
  check('diagnose: a delivering topic is receiving',
      await health('/qos/reliable') == TopicHealth.receiving);
  check('diagnose: an unknown topic',
      await health('/qos/no_such_topic') == TopicHealth.noSuchTopic);

  final waiting = ros
      .subscribeJson('/qos/nobody_publishes', type: 'std_msgs/msg/String')
      .listen((_) {});
  final wrongType = ros
      .subscribeJson('/qos/latched_control',
          type: 'geometry_msgs/msg/Point', qos: QosProfile.default_)
      .listen((_) {});
  // Reliable against a best-effort publisher: matched by nothing.
  final wrongQos = ros
      .subscribeJson('/qos/best_effort_control',
          type: 'std_msgs/msg/String', qos: QosProfile.default_)
      .listen((_) {});
  await Future<void>.delayed(const Duration(seconds: 3));
  check('diagnose: nothing publishes',
      await health('/qos/nobody_publishes') == TopicHealth.noPublisher);
  check('diagnose: published as another type',
      await health('/qos/latched_control') == TopicHealth.typeMismatch);
  final silent = await ros.diagnoseTopic('/qos/best_effort_control',
      grace: const Duration(seconds: 1));
  check('diagnose: a QoS mismatch is silent with a publisher',
      silent.health == TopicHealth.silent, silent.explanation);
  await waiting.cancel();
  await wrongType.cancel();
  await wrongQos.cancel();
  await sub.cancel();

  // --- a type with a byte field
  MessageRegistry.register(MessageCodec<JsonMessage>(
    rosType: 'diagnostic_msgs/msg/DiagnosticArray',
    fromJson: (j) => JsonMessage('diagnostic_msgs/msg/DiagnosticArray', j),
    toJson: (m) => m.data,
    cborSafe: false,
  ));
  Future<bool> arrives(Compression? compression) => ros
      .subscribeJson('/qos/diag',
          type: 'diagnostic_msgs/msg/DiagnosticArray', compression: compression)
      .first
      .then((_) => true)
      .timeout(const Duration(seconds: 4), onTimeout: () => false);
  check(
      'byte type: arrives with the CBOR default, as JSON', await arrives(null));
  await Future<void>.delayed(const Duration(seconds: 12)); // unregister_timeout
  check('(control) explicit CBOR delivers nothing',
      !await arrives(Compression.cbor));
  await ros.close();

  // --- read-only, with the browser's idle probe and no pings
  final reader = Ros2Client(
    uri,
    readOnly: true,
    idleProbeInterval: const Duration(seconds: 1),
    transportFactory: (u) => WebSocketTransport(u, pingInterval: null),
    reconnectPolicy: ReconnectPolicy.none,
  );
  final states = <RosConnectionState>[];
  reader.states.listen(states.add);
  await reader.connect();
  check('read-only: advertise refused',
      _throws(() => reader.advertise<Twist>('/cmd_vel')));
  check(
      'read-only: introspection works', (await reader.listTopics()).isNotEmpty);
  await Future<void>.delayed(const Duration(seconds: 8));
  check('read-only: an idle link stays up on rosapi probes', reader.isConnected,
      states);
  await reader.close();

  print(failed == 0 ? '\nall passed' : '\n$failed failed');
}

bool _throws(void Function() f) {
  try {
    f();
    return false;
  } on ReadOnlyClientError {
    return true;
  }
}
