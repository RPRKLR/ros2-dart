// A small debugger: the robot's topics with `ros2 topic echo`, the tf tree,
// and /rosout.
// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_flutter/ros2_flutter.dart';

class InspectPage extends StatelessWidget {
  const InspectPage({required this.logs, super.key});

  /// Owned above this page, so /rosout keeps collecting on other tabs.
  final RosLogStore logs;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(
          children: [
            const TabBar(
              tabs: [
                Tab(text: 'Topics'),
                Tab(text: 'TF'),
                Tab(text: 'Logs'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  const _Topics(),
                  const RosTfTreeView(),
                  RosLogView(store: logs),
                ],
              ),
            ),
          ],
        ),
      );
}

/// Every topic; tapping one echoes it.
class _Topics extends StatelessWidget {
  const _Topics();

  @override
  Widget build(BuildContext context) {
    final client = RosConnection.of(context);
    return RosTopicPicker(
      client: client,
      title: 'Topics',
      onPicked: (topic) => Navigator.push(
        context,
        MaterialPageRoute<void>(
          // A pushed route is outside the RosConnection of the home page.
          builder: (_) => RosConnection.withClient(
            client: client,
            child: Scaffold(
              appBar: AppBar(title: Text(topic.name)),
              body: RosMessageView(topic: topic.name, type: topic.type),
            ),
          ),
        ),
      ),
    );
  }
}
