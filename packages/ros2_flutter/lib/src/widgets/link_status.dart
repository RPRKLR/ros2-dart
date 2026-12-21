import 'dart:async';

// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import '../ros_connection.dart';
import 'common.dart';

/// How well the link works, measured rather than read off the socket: a dot
/// and the round trip, "1.2 s late" on a link that trails the robot, and
/// "no answer" on one that is open and dead.
///
/// `RosConnectionStatus` says whether the socket is open and counts down to
/// the next retry; this says whether to believe what is on screen. For the
/// numbers alone, use a `LinkMonitor`.
///
/// Needs a [RosConnection] ancestor.
class RosLinkStatus extends StatefulWidget {
  const RosLinkStatus({super.key});

  @override
  State<RosLinkStatus> createState() => _RosLinkStatusState();
}

class _RosLinkStatusState extends State<RosLinkStatus> {
  Ros2Client? _client;
  LinkMonitor? _link;
  StreamSubscription<void>? _changes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = RosConnection.of(context);
    if (identical(client, _client)) return;
    _stop();
    _client = client;
    final link = _link = LinkMonitor(client);
    _changes = link.changes.listen((_) => setState(() {}));
  }

  void _stop() {
    unawaited(_changes?.cancel());
    _link?.dispose();
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = RosStatusColors.of(context);
    final link = _link!;
    final color = switch (link.health) {
      LinkHealth.good => colors.ok,
      LinkHealth.slow || LinkHealth.connecting => colors.warn,
      LinkHealth.stuck || LinkHealth.offline => colors.error,
    };
    final label = switch ((link.health, link.delay)) {
      (LinkHealth.offline, _) => 'offline',
      (LinkHealth.connecting, _) => 'connecting',
      (LinkHealth.stuck, _) => 'no answer',
      (_, null) => 'connected',
      (_, final d?) when d.inMilliseconds < 1000 => '${d.inMilliseconds} ms',
      (_, final d?) => '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s late',
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 6),
        Text(label, style: rosTabularFigures.copyWith(color: color)),
      ],
    );
  }
}
