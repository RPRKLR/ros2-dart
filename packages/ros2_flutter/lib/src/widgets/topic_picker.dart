// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import 'common.dart';

/// The robot's live topics whose type [accepts] allows, sorted by name, with
/// a filter. Tapping one calls [onPicked], or pops the route with its
/// [TopicInfo] when there is none, as [showRosTopicPicker] uses it.
class RosTopicPicker extends StatefulWidget {
  const RosTopicPicker({
    required this.client,
    required this.title,
    this.accepts,
    this.onPicked,
    super.key,
  });

  /// Called with the topic tapped; by default the route is popped with it.
  final ValueChanged<TopicInfo>? onPicked;

  final Ros2Client client;
  final String title;

  /// Which types to offer; `null` offers every topic.
  final bool Function(String type)? accepts;

  @override
  State<RosTopicPicker> createState() => _RosTopicPickerState();
}

class _RosTopicPickerState extends State<RosTopicPicker> {
  late final Future<List<TopicInfo>> _topics =
      widget.client.listTopics(timeout: const Duration(seconds: 10)).then(
            (all) => [
              for (final t in all)
                if (widget.accepts?.call(t.type) ?? true) t,
            ]..sort((a, b) => a.name.compareTo(b.name)),
          );
  var _filter = '';

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Filter',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _filter = v.toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder(
              future: _topics,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return RosEmptyMessage(
                    'Could not list topics',
                    detail: '${snapshot.error}',
                  );
                }
                final topics = snapshot.data;
                if (topics == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                final shown = [
                  for (final t in topics)
                    if (_filter.isEmpty ||
                        t.name.toLowerCase().contains(_filter) ||
                        t.type.toLowerCase().contains(_filter))
                      t,
                ];
                if (shown.isEmpty) {
                  return RosEmptyMessage(
                    'No matching topics',
                    detail: topics.isEmpty && widget.accepts != null
                        ? 'The robot publishes no type this can show.'
                        : null,
                  );
                }
                return ListView(
                  children: [
                    for (final topic in shown)
                      ListTile(
                        title: Text(topic.name),
                        subtitle: Text(topic.type),
                        onTap: () => widget.onPicked != null
                            ? widget.onPicked!(topic)
                            : Navigator.pop(context, topic),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      );
}

/// Shows a [RosTopicPicker] in a bottom sheet and returns the topic picked,
/// or `null` if none was.
Future<TopicInfo?> showRosTopicPicker(
  BuildContext context, {
  required Ros2Client client,
  required String title,
  bool Function(String type)? accepts,
}) =>
    showModalBottomSheet<TopicInfo>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: RosTopicPicker(client: client, title: title, accepts: accepts),
      ),
    );
