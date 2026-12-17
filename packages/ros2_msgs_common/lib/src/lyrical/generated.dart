// GENERATED CODE - DO NOT EDIT BY HAND.

import 'action_msgs.dart';
import 'control_msgs.dart';
import 'diagnostic_msgs.dart';
import 'geographic_msgs.dart';
import 'geometry_msgs.dart';
import 'lifecycle_msgs.dart';
import 'map_msgs.dart';
import 'nav2_msgs.dart';
import 'nav_msgs.dart';
import 'rcl_interfaces.dart';
import 'shape_msgs.dart';
import 'std_msgs.dart';
import 'tf2_msgs.dart';
import 'trajectory_msgs.dart';
import 'unique_identifier_msgs.dart';
import 'visualization_msgs.dart';

/// Registers every generated message, service and action.
///
/// Call once at startup, before the first subscribe, advertise,
/// service call or action goal. This barrel intentionally does
/// not re-export the types: import the individual libraries
/// listed below, since ROS packages reuse type names.
///
/// * `action_msgs.dart`
/// * `control_msgs.dart`
/// * `diagnostic_msgs.dart`
/// * `geographic_msgs.dart`
/// * `geometry_msgs.dart`
/// * `lifecycle_msgs.dart`
/// * `map_msgs.dart`
/// * `nav2_msgs.dart`
/// * `nav_msgs.dart`
/// * `rcl_interfaces.dart`
/// * `shape_msgs.dart`
/// * `std_msgs.dart`
/// * `tf2_msgs.dart`
/// * `trajectory_msgs.dart`
/// * `unique_identifier_msgs.dart`
/// * `visualization_msgs.dart`
void registerGeneratedMessages() {
  registerActionMsgs();
  registerControlMsgs();
  registerDiagnosticMsgs();
  registerGeographicMsgs();
  registerGeometryMsgs();
  registerLifecycleMsgs();
  registerMapMsgs();
  registerNav2Msgs();
  registerNavMsgs();
  registerRclInterfaces();
  registerShapeMsgs();
  registerStdMsgs();
  registerTf2Msgs();
  registerTrajectoryMsgs();
  registerUniqueIdentifierMsgs();
  registerVisualizationMsgs();
}
