// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import '../ros_connection.dart';
import 'common.dart';

/// One node's parameters, read-only, filtered by name or value.
///
/// Read once, when shown; the refresh button reads them again. Works on a
/// read-only client.
///
/// Needs a [RosConnection] ancestor.
class RosParametersView extends StatefulWidget {
  const RosParametersView({required this.node, super.key});

  /// Fully qualified, such as `/controller_server`.
  final String node;

  @override
  State<RosParametersView> createState() => _RosParametersViewState();
}

class _RosParametersViewState extends State<RosParametersView> {
  Ros2Client? _client;
  late Future<Map<String, Object?>> _parameters;
  var _filter = '';

  void _read() {
    _parameters = _client!.nodeParameters(widget.node);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = RosConnection.of(context);
    if (identical(client, _client)) return;
    _client = client;
    _read();
  }

  @override
  void didUpdateWidget(RosParametersView old) {
    super.didUpdateWidget(old);
    if (old.node != widget.node) _read();
  }

  static String _text(Object? value) => switch (value) {
        null => 'not set',
        '' => "''",
        Iterable() => '[${value.join(', ')}]',
        _ => '$value',
      };

  @override
  Widget build(BuildContext context) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    autocorrect: false,
                    decoration: const InputDecoration(
                      hintText: 'Filter by name or value',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => setState(() => _filter = v.toLowerCase()),
                  ),
                ),
                IconButton(
                  tooltip: 'Read again',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => setState(_read),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: FutureBuilder(
              future: _parameters,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return RosEmptyMessage(
                    'Could not read the parameters',
                    detail: '${snapshot.error}',
                  );
                }
                final shown = [
                  for (final MapEntry(:key, :value) in snapshot.data!.entries)
                    if ('$key\n${_text(value)}'.toLowerCase().contains(_filter))
                      (key, _text(value)),
                ];
                if (shown.isEmpty) {
                  return const RosEmptyMessage('No parameters');
                }
                return ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => ListTile(
                    dense: true,
                    title: Text(shown[i].$1),
                    subtitle: SelectableText(shown[i].$2),
                  ),
                );
              },
            ),
          ),
        ],
      );
}
