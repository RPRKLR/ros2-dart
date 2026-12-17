// QosProfile.auto against a REAL rosbridge: the subscribe goes out with no
// qos, and the bridge matches whatever is publishing. Each check also runs a
// fixed profile as the control, so a pass means auto did something a guess
// does not.
//
// Setup:
//   ros2 launch rosbridge_server rosbridge_websocket_launch.xml
//   python3 tool/robot_fixtures/qos_pub.py      # start it fresh for each run
//
//   dart run example/real_qos_auto_check.dart [ws://127.0.0.1:9090]
import 'dart:async';

import 'package:ros2_client/ros2_client.dart';

var failed = 0;

void check(String name, bool ok, [String detail = '']) {
  if (!ok) failed++;
  print('${ok ? 'ok  ' : 'FAIL'}  $name  $detail');
}

Future<bool> arrives(Ros2Client ros, String topic, QosProfile qos,
        {Duration within = const Duration(seconds: 3)}) =>
    ros
        .subscribeJson(topic, type: 'std_msgs/msg/String', qos: qos)
        .first
        .then((_) => true)
        .timeout(within, onTimeout: () => false);

Future<void> main(List<String> args) async {
  final uri = Uri.parse(args.isNotEmpty ? args.first : 'ws://127.0.0.1:9090');
  final ros = Ros2Client(uri);
  await ros.connect();

  // Subscribed, and kept, before the late publisher exists: the bridge's
  // subscription for that topic is then made best-effort and volatile.
  final early = ros
      .subscribeJson('/qos/late_latched', type: 'std_msgs/msg/String')
      .listen((_) {});

  check('auto gets a latched message published before it subscribed',
      await arrives(ros, '/qos/latched', QosProfile.auto));
  check('(control) volatile does not',
      !await arrives(ros, '/qos/latched_control', QosProfile.default_));

  check('auto receives a best-effort publisher',
      await arrives(ros, '/qos/best_effort', QosProfile.auto));
  check('(control) reliable does not',
      !await arrives(ros, '/qos/best_effort_control', QosProfile.default_));

  check('auto receives a reliable publisher',
      await arrives(ros, '/qos/reliable', QosProfile.auto));

  // The limit. The late publisher has published its one latched message by
  // now. A new subscriber shares the bridge's volatile subscription, so it
  // never gets that message, where a fresh transient-local one would.
  await Future<void>.delayed(const Duration(seconds: 8));
  check(
      'limit: a subscriber joining a topic the bridge first subscribed before '
      'its latched publisher existed misses the latched message',
      !await arrives(ros, '/qos/late_latched', QosProfile.auto));
  await early.cancel();

  print(failed == 0 ? '\nall passed' : '\n$failed failed');
  await ros.close();
}
