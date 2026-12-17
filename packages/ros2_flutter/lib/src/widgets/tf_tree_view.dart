import 'dart:async';
import 'dart:math' as math;

// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:ros2_client/ros2_client.dart';

import '../ros_connection.dart';
import 'common.dart';

/// The tf tree: each frame under its parent, with its transform, its update
/// rate, and how long ago a frame that stopped updating last moved.
///
/// A frame whose publisher stopped is the usual reason a view freezes, and
/// a tree split in two is the usual reason a lookup fails; both are shown.
/// Uses the [RosConnection]'s shared listener unless given [tf].
class RosTfTreeView extends StatefulWidget {
  const RosTfTreeView({this.tf, this.staleAfter, super.key});

  final TfListener? tf;

  /// How long a dynamic frame may go without an update before it is shown
  /// as stopped. Defaults to two seconds.
  final Duration? staleAfter;

  @override
  State<RosTfTreeView> createState() => _RosTfTreeViewState();
}

class _RosTfTreeViewState extends State<RosTfTreeView> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  List<Widget> _subtree(TfBuffer buffer, String frame, int depth) {
    final children = [
      for (final f in buffer.frames)
        if (buffer.parentOf(f) == frame) f,
    ]..sort();
    final parent = buffer.parentOf(frame);
    return [
      _FrameRow(
        info: buffer.frameInfo(frame),
        depth: depth,
        fromParent: parent == null ? null : buffer.lookup(parent, frame),
        staleAfter: widget.staleAfter ?? const Duration(seconds: 2),
      ),
      for (final child in children) ..._subtree(buffer, child, depth + 1),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final buffer = (widget.tf ?? RosConnection.tfOf(context)).buffer;
    final roots = buffer.rootFrames.toList()..sort();
    if (roots.isEmpty) {
      return const RosEmptyMessage(
        'No transforms yet',
        detail: 'Nothing has arrived on /tf or /tf_static.',
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        if (roots.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'The tree is split into ${roots.length} parts: '
              '${roots.join(', ')}. Nothing can be transformed between them.',
              style: TextStyle(color: RosStatusColors.of(context).warn),
            ),
          ),
        for (final root in roots) ..._subtree(buffer, root, 0),
      ],
    );
  }
}

class _FrameRow extends StatelessWidget {
  const _FrameRow({
    required this.info,
    required this.depth,
    required this.fromParent,
    required this.staleAfter,
  });

  final TfFrameInfo? info;
  final int depth;
  final RosTransform? fromParent;
  final Duration staleAfter;

  @override
  Widget build(BuildContext context) {
    final colors = RosStatusColors.of(context);
    final info = this.info;
    final isRoot = info?.parent == null;
    final t = fromParent;
    var detail = isRoot ? 'root' : 'no transform';
    if (t != null) {
      final (:roll, :pitch, :yaw) = t.rotation.rpy;
      String m(double v) => v.toStringAsFixed(3);
      String deg(double v) => (v * 180 / math.pi).toStringAsFixed(1);
      detail = 'xyz ${m(t.translation.x)}  ${m(t.translation.y)}  '
          '${m(t.translation.z)} m\n'
          'rpy ${deg(roll)}  ${deg(pitch)}  ${deg(yaw)}°';
    }

    final (String? trailing, Color color) = switch (info) {
      null || TfFrameInfo(parent: null) => (null, colors.muted),
      TfFrameInfo(isStatic: true) => ('static', colors.muted),
      TfFrameInfo(:final lastReceivedAt?, :final rate) => () {
          final age = DateTime.now().difference(lastReceivedAt);
          return age > staleAfter
              ? ('stopped ${age.inSeconds} s ago', colors.warn)
              : (rate == null ? 'updating' : '${rate.round()} Hz', colors.ok);
        }(),
      _ => (null, colors.muted),
    };

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.only(left: 16.0 + depth * 20, right: 16),
      title: Text(info?.frame ?? '', style: const TextStyle(fontSize: 15)),
      subtitle: Text(
        detail,
        style: rosTabularFigures.copyWith(color: colors.muted),
      ),
      trailing: trailing == null
          ? null
          : Text(trailing, style: rosTabularFigures.copyWith(color: color)),
    );
  }
}
