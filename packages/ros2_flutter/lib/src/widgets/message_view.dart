import 'dart:async';
import 'dart:typed_data';

// Deprecated in Flutter 3.50 for package:material_ui, a separate copy whose
// widgets lose the theme and Material of apps still on this import.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ros2_client/ros2_client.dart';

import '../ros_connection.dart';
import 'common.dart';

/// One topic's newest message as indented fields, like `ros2 topic echo`,
/// with its rate, bandwidth and count, and long arrays shortened.
///
/// Subscribes with `QosProfile.auto`, so a latched topic and a best-effort
/// one both arrive with nothing to choose. When nothing arrives it says why
/// (`diagnoseTopic`). Tapping a number calls [onNumberTap] with its path,
/// for an app to plot it; [onMessage] sees every message, not only the ones
/// shown, which is what a plot needs.
///
/// Needs a [RosConnection] ancestor.
class RosMessageView extends StatefulWidget {
  const RosMessageView({
    required this.topic,
    this.type,
    this.onNumberTap,
    this.highlighted = const {},
    this.onMessage,
    this.maxItems = 24,
    super.key,
  });

  final String topic;

  /// The ROS type, if known; it lets the bridge decode the topic before a
  /// publisher has been seen.
  final String? type;

  /// Called with the path of a tapped number, as [valueAt] takes it.
  final ValueChanged<List<Object>>? onNumberTap;

  /// Paths to mark, as [pathLabel] spells them: the plotted ones.
  final Set<String> highlighted;

  /// Every message as it arrives, paused or not.
  final ValueChanged<Map<String, Object?>>? onMessage;

  /// Array elements shown before the rest are summarised.
  final int maxItems;

  @override
  State<RosMessageView> createState() => _RosMessageViewState();
}

class _RosMessageViewState extends State<RosMessageView> {
  Ros2Client? _client;
  StreamSubscription<JsonMessage>? _sub;
  Timer? _refresh;
  Map<String, Object?>? _latest, _shown;
  TopicDiagnosis? _diagnosis;
  DateTime? _since;
  var _paused = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = RosConnection.of(context);
    if (!identical(client, _client)) {
      _client = client;
      _subscribe();
    }
  }

  @override
  void didUpdateWidget(RosMessageView old) {
    super.didUpdateWidget(old);
    if (old.topic != widget.topic || old.type != widget.type) _subscribe();
  }

  void _subscribe() {
    unawaited(_sub?.cancel());
    _latest = _shown = null;
    _diagnosis = null;
    _since = DateTime.now();
    // A type without a registered codec might hold a `byte` field, which
    // rosbridge drops in CBOR, and nothing here can tell; an echo view is
    // not worth that risk, so such types come as JSON.
    final type = widget.type;
    final known = type != null && MessageRegistry.byRosType(type) != null;
    _sub = _client!
        .subscribeJson(
      widget.topic,
      type: type,
      compression: known ? null : Compression.none,
    )
        .listen((message) {
      _latest = message.data;
      widget.onMessage?.call(message.data);
    });
    _refresh ??= Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      setState(() {
        if (!_paused) _shown = _latest;
      });
      _maybeDiagnose();
    });
  }

  /// Once a topic has been quiet a while, asks why, and again every 15 s.
  void _maybeDiagnose() {
    final since = _since;
    if (_latest != null || since == null) return;
    final quiet = DateTime.now().difference(since);
    if (quiet < const Duration(seconds: 5)) return;
    _since = DateTime.now().add(const Duration(seconds: 10));
    _client!.diagnoseTopic(widget.topic, expectedType: widget.type).then((d) {
      if (mounted && _latest == null) setState(() => _diagnosis = d);
    }, onError: (Object _) {});
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _refresh?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = RosStatusColors.of(context);
    final theme = Theme.of(context);
    final stats = _client?.statsFor(widget.topic);
    final shown = _shown;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Text(
                stats == null ? '—' : '${stats.rate.toStringAsFixed(1)} Hz',
                style: rosTabularFigures.merge(theme.textTheme.titleLarge),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  stats == null
                      ? ''
                      : '${stats.messageCount} received, '
                          '${_kib(stats.bytesPerSecond)}',
                  style: rosTabularFigures.copyWith(color: colors.muted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (shown != null)
                IconButton(
                  tooltip: 'Copy the message',
                  icon: const Icon(Icons.copy),
                  onPressed: () => Clipboard.setData(
                    ClipboardData(
                      text: formatMessage(shown, maxItems: widget.maxItems),
                    ),
                  ),
                ),
              IconButton(
                tooltip: _paused ? 'Resume' : 'Pause',
                icon: Icon(_paused ? Icons.play_arrow : Icons.pause),
                onPressed: () => setState(() => _paused = !_paused),
              ),
            ],
          ),
        ),
        const Divider(),
        Expanded(
          child: shown == null
              ? RosEmptyMessage(
                  'No messages yet',
                  detail: _diagnosis?.explanation,
                )
              : ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    for (final row in messageRows(
                      shown,
                      maxItems: widget.maxItems,
                    ))
                      _RowTile(
                        row: row,
                        highlighted: widget.highlighted.contains(
                          pathLabel(row.path),
                        ),
                        onTap: row.numeric && widget.onNumberTap != null
                            ? () => widget.onNumberTap!(row.path)
                            : null,
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  static String _kib(double bytesPerSecond) =>
      '${(bytesPerSecond / 1024).toStringAsFixed(1)} KiB/s uncompressed';
}

class _RowTile extends StatelessWidget {
  const _RowTile({required this.row, required this.highlighted, this.onTap});
  final MessageRow row;
  final bool highlighted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Container(
        color: highlighted ? scheme.primary.withValues(alpha: 0.12) : null,
        padding: EdgeInsets.fromLTRB(16.0 + row.depth * 16, 3, 16, 3),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: row.value == null ? row.label : '${row.label}: ',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              if (row.value case final value?)
                TextSpan(
                  text: value,
                  style: TextStyle(
                    color: row.numeric ? scheme.primary : scheme.onSurface,
                  ),
                ),
            ],
          ),
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            height: 1.35,
          ),
        ),
      ),
    );
  }
}

/// One line of a message: a field, or a heading for nested fields.
@immutable
class MessageRow {
  const MessageRow(
    this.path,
    this.depth,
    this.label,
    this.value, {
    this.numeric = false,
  });

  /// Where the field is, as [valueAt] takes it: keys and list indices.
  final List<Object> path;
  final int depth;
  final String label;

  /// `null` for a heading.
  final String? value;
  final bool numeric;
}

/// [message] as rows, long arrays shortened to [maxItems].
List<MessageRow> messageRows(
  Map<String, Object?> message, {
  int maxItems = 24,
}) {
  final out = <MessageRow>[];
  void add(Object key, Object? value, List<Object> path, int depth) {
    final label = key is int ? '[$key]' : '$key';
    switch (value) {
      case Map():
        out.add(MessageRow(path, depth, label, null));
        for (final MapEntry(key: k, value: v) in value.entries) {
          add(k as Object, v, [...path, k], depth + 1);
        }
      case List()
          when value.isNotEmpty &&
              (value.first is Map || value.first is List || value.length <= 8):
        out.add(MessageRow(path, depth, label, null));
        for (final (i, v) in value.take(maxItems).indexed) {
          add(i, v, [...path, i], depth + 1);
        }
        if (value.length > maxItems) {
          out.add(
            MessageRow(
              path,
              depth + 1,
              '… ${value.length - maxItems} more',
              null,
            ),
          );
        }
      case TypedData() || List():
        out.add(
          MessageRow(
            path,
            depth,
            label,
            _inlineList(value as List<Object?>, maxItems) ?? '[]',
          ),
        );
      case num():
        out.add(
          MessageRow(
            path,
            depth,
            label,
            value is double ? _number(value) : '$value',
            numeric: true,
          ),
        );
      default:
        out.add(MessageRow(path, depth, label, '$value'));
    }
  }

  for (final MapEntry(:key, :value) in message.entries) {
    add(key, value, [key], 0);
  }
  return out;
}

/// The value at [path] in [message], or `null` when the message has none
/// there.
Object? valueAt(Object? message, List<Object> path) {
  var at = message;
  for (final step in path) {
    at = switch ((at, step)) {
      (final Map m, final String key) => m[key],
      (final List l, final int i) when i < l.length => l[i],
      _ => null,
    };
    if (at == null) return null;
  }
  return at;
}

/// [path] spelled as in code: `pose.position.x`, `ranges[3]`.
String pathLabel(List<Object> path) =>
    path.map((p) => p is int ? '[$p]' : '.$p').join().replaceFirst('.', '');

/// [message] as indented `key: value` lines, like `ros2 topic echo`, with
/// arrays longer than [maxItems] cut short.
String formatMessage(Map<String, Object?> message, {int maxItems = 24}) {
  final out = StringBuffer();

  String? inline(Object? v) => switch (v) {
        Map() => null,
        TypedData() || List() => _inlineList(v as List<Object?>, maxItems),
        final double d => _number(d),
        _ => '$v',
      };

  void write(Object? value, String indent) {
    if (value is Map) {
      for (final MapEntry(:key, value: v) in value.entries) {
        final text = inline(v);
        if (text != null) {
          out.writeln('$indent$key: $text');
        } else {
          out.writeln('$indent$key:');
          write(v, '$indent  ');
        }
      }
    } else if (value is List) {
      for (final item in value.take(maxItems)) {
        out.writeln('$indent-');
        write(item, '$indent  ');
      }
      if (value.length > maxItems) {
        out.writeln('$indent… ${value.length - maxItems} more');
      }
    }
  }

  write(message, '');
  return out.toString();
}

/// [list] on one line, or `null` when it holds messages rather than values.
String? _inlineList(List<Object?> list, int maxItems) {
  if (list.isNotEmpty && (list.first is Map || list.first is List)) return null;
  final shown = list
      .take(maxItems)
      .map((v) => v is double ? _number(v) : '$v')
      .join(', ');
  return list.length > maxItems
      ? '[$shown, … ${list.length} values]'
      : '[$shown]';
}

String _number(double v) {
  if (!v.isFinite || v == 0) return '$v';
  return v.abs() < 1e-4 || v.abs() >= 1e9
      ? v.toStringAsExponential(4)
      : v.toStringAsFixed(5);
}
