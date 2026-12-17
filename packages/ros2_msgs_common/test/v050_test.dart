// What 0.5.0 adds to every distro: rcl_interfaces and map_msgs, and codecs
// that say when rosbridge cannot send them in CBOR.
import 'package:ros2_client/ros2_client.dart';
import 'package:ros2_msgs_common/lyrical/diagnostic_msgs.dart';
import 'package:ros2_msgs_common/lyrical/map_msgs.dart';
import 'package:ros2_msgs_common/lyrical/rcl_interfaces.dart';
import 'package:ros2_msgs_common/ros2_msgs_common.dart';
import 'package:test/test.dart';

void main() {
  setUpAll(() {
    registerStandardMessages();
    registerLyricalMessages();
  });

  test('types with a byte field are marked, so they come as JSON', () {
    // Measured on rosbridge 2.7.1 and 4.2.1: dropped in CBOR.
    expect(MessageRegistry.of<DiagnosticArray>().cborSafe, isFalse);
    expect(MessageRegistry.of<ParameterEvent>().cborSafe, isFalse);
    // Delivered in CBOR on both.
    expect(MessageRegistry.of<Log>().cborSafe, isTrue);
    expect(MessageRegistry.of<KeyValue>().cborSafe, isTrue);
    // The name lookup keeps the flag.
    expect(
        MessageRegistry.byRosType('diagnostic_msgs/msg/DiagnosticStatus')!
            .cborSafe,
        isFalse);
  });

  test('rcl_interfaces/Log decodes a /rosout message', () {
    final log = Log.fromJson(const {
      'stamp': {'sec': 5, 'nanosec': 0},
      'level': 30,
      'name': 'planner',
      'msg': 'No valid path',
      'file': 'planner.cpp',
      'function': 'plan',
      'line': 42,
    });
    expect(log.level, Log.warn);
    expect(log.name, 'planner');
    expect(log.line, 42);
  });

  test('map_msgs/OccupancyGridUpdate carries a patch of a costmap', () {
    final update = OccupancyGridUpdate.fromJson(const {
      'x': 10,
      'y': 20,
      'width': 2,
      'height': 1,
      'data': [0, 100],
    });
    expect((update.x, update.y, update.width, update.height), (10, 20, 2, 1));
    expect(update.data, [0, 100]);
  });
}
