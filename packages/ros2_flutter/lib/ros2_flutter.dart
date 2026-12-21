/// Flutter widgets for ROS 2, built on `package:ros2_client`.
///
/// Wrap your app in a [RosConnection] and the rest of the widgets find the
/// client automatically:
///
/// ```dart
/// RosConnection(
///   uri: Uri.parse('ws://192.168.1.10:9090'),
///   child: Scaffold(
///     body: Column(children: [
///       const Expanded(child: RosLaserScanView()),
///       RosTopicBuilder<BatteryState>(
///         topic: '/battery_state',
///         // NaN: the robot cannot measure its charge, and many say so.
///         builder: (context, b) => Text(b == null || b.percentage.isNaN
///             ? '—'
///             : '${(b.percentage * 100).round()}%'),
///       ),
///       const TeleopJoystick(),
///     ]),
///   ),
/// )
/// ```
library;

export 'package:ros2_client/ros2_client.dart';

export 'src/ros_connection.dart' show RosConnection, RosConnectionBuilder;
export 'src/ros_stream_builder.dart' show RosTopicBuilder;
export 'src/widgets/camera_view.dart' show RosCameraView, RosRawImageView;
export 'src/widgets/connection_status.dart' show RosConnectionStatus;
export 'src/widgets/diagnostics_panel.dart'
    show RosDiagnosticEntry, RosDiagnosticLevel, RosDiagnosticsPanel;
export 'src/widgets/laser_scan_view.dart' show RosLaserScanView;
export 'src/widgets/common.dart'
    show RosEmptyMessage, RosStatusColors, rosTabularFigures;
export 'src/widgets/link_status.dart' show RosLinkStatus;
export 'src/widgets/live_plot.dart' show RosLivePlot, RosTimeSeries;
export 'src/widgets/log_view.dart' show RosLogLine, RosLogStore, RosLogView;
export 'src/widgets/map_view.dart' show RosMapView;
export 'src/widgets/message_view.dart'
    show
        MessageRow,
        RosMessageView,
        formatMessage,
        messageRows,
        pathLabel,
        valueAt;
export 'src/widgets/parameters_view.dart' show RosParametersView;
export 'src/widgets/teleop_joystick.dart' show TeleopJoystick, TeleopPad;
export 'src/widgets/tf_tree_view.dart' show RosTfTreeView;
export 'src/widgets/topic_picker.dart' show RosTopicPicker, showRosTopicPicker;
export 'src/widgets/tf_frame_builder.dart' show TfFrameBuilder;
