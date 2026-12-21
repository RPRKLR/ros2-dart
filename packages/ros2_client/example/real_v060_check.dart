// The 0.6.0 client features against a REAL rosbridge: reading a node's
// parameters read-only, holding subscriptions, and measuring the link.
//
// Setup:
//   ros2 launch rosbridge_server rosbridge_websocket_launch.xml
//   ros2 run turtlesim turtlesim_node
//
//   dart run example/real_v060_check.dart [ws://127.0.0.1:9090]
import 'dart:async';

import 'package:ros2_client/ros2_client.dart';

var failed = 0;

void check(String name, bool ok, [Object? detail = '']) {
  if (!ok) failed++;
  print('${ok ? 'ok  ' : 'FAIL'}  $name  $detail');
}

Future<void> main(List<String> args) async {
  final ros = Ros2Client(
    Uri.parse(args.isNotEmpty ? args.first : 'ws://127.0.0.1:9090'),
    readOnly: true,
  );
  await ros.connect();

  final params = await ros.nodeParameters('/turtlesim');
  check('parameters keep their types',
      params['background_r'] == 69 && params['use_sim_time'] == false, params);
  check('and match rosapi, one at a time',
      await ros.getParam('/turtlesim:background_g') == params['background_g']);

  final link = LinkMonitor(ros, every: const Duration(milliseconds: 200));
  await link.changes.firstWhere((_) => link.delay != null);
  check('link is measured', link.health == LinkHealth.good, link.delay);
  link.dispose();

  var count = 0;
  final sub = ros.subscribeJson('/turtle1/pose').listen((_) => count++);
  Future<int> received() async {
    // Past what was already on its way.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    count = 0;
    await Future<void>.delayed(const Duration(seconds: 1));
    return count;
  }

  final before = await received();
  ros.holdSubscriptions();
  final held = await received();
  ros.releaseSubscriptions();
  final after = await received();
  check('held subscriptions go quiet and come back',
      before > 20 && held == 0 && after > 20, '$before, $held, $after msgs/s');

  await sub.cancel();
  await ros.close();
  print(failed == 0 ? '\nall passed' : '\n$failed failed');
}
