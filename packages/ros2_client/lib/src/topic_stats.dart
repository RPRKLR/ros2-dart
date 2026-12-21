import 'dart:collection';

import 'package:meta/meta.dart';

/// How a subscribed topic is doing, as this client sees it.
///
/// From `Ros2Client.statsFor` or `Ros2Client.watchStats`. Counts start when
/// the client subscribes to the topic and cover every listener it has on it.
@immutable
final class TopicStats {
  const TopicStats({
    required this.topic,
    required this.messageCount,
    required this.rate,
    required this.bytesPerSecond,
    required this.lastMessageAt,
    required this.droppedCount,
    required this.decodeErrors,
    required this.throttleRate,
    required this.window,
    this.subscribedAt,
  });

  final String topic;

  /// When the bridge was last asked for this topic: on subscribing, and again
  /// on every reconnect and resume. `null` while that has yet to happen.
  ///
  /// A latched publisher sends its history right after this, old messages
  /// that look new. Compare a message's own stamp with it to tell them apart.
  final DateTime? subscribedAt;

  /// Messages received from the bridge since subscribing.
  final int messageCount;

  /// Messages per second over the last [window]. Falls to zero within one
  /// window of the topic going quiet, rather than freezing at its last rate.
  /// For a throttled topic this is the rate delivered, not the rate
  /// published; see [throttleRate].
  final double rate;

  /// Bytes per second received over the last [window], counting each frame
  /// as it arrived: JSON text, or the CBOR binary, or a reassembled
  /// fragmented message.
  ///
  /// **Uncompressed.** With WebSocket compression the link carries less, by
  /// an amount the platform does not reveal: a lidar shown here at 6 Mbit/s
  /// has been measured on a link carrying 1.1 in all.
  final double bytesPerSecond;

  /// When the latest message arrived, or `null` if none has.
  final DateTime? lastMessageAt;

  /// Messages discarded by backpressure, never decoded, over all listeners.
  final int droppedCount;

  /// Messages that arrived but could not be decoded as the listener's type.
  final int decodeErrors;

  /// The bridge's `throttle_rate` for the topic in milliseconds, or `null`.
  final int? throttleRate;

  /// The span [rate] and [bytesPerSecond] are measured over.
  final Duration window;

  /// Whether the bridge is asked to send this topic at a reduced rate.
  bool get isThrottled => throttleRate != null && throttleRate! > 0;

  @override
  String toString() => 'TopicStats($topic: ${rate.toStringAsFixed(1)} Hz, '
      '${(bytesPerSecond / 1024).toStringAsFixed(1)} KiB/s, '
      '$messageCount received, $droppedCount dropped, '
      '$decodeErrors undecodable${isThrottled ? ', throttled' : ''})';
}

/// The running counts behind a [TopicStats], one per subscribed topic.
@internal
final class TopicCounter {
  TopicCounter(this.topic, {this.throttleRate, DateTime? now})
      : _since = now ?? DateTime.now();

  static const window = Duration(seconds: 5);

  final String topic;
  final int? throttleRate;
  final DateTime _since;

  int messageCount = 0;
  int decodeErrors = 0;
  DateTime? subscribedAt;

  /// Drops by listeners that have since gone, which would otherwise vanish
  /// from the total with them.
  int retiredDrops = 0;
  DateTime? lastMessageAt;

  /// (arrival, bytes) for the messages inside [window].
  final _recent = Queue<(DateTime, int)>();

  void record(int bytes, [DateTime? at]) {
    final now = at ?? DateTime.now();
    messageCount++;
    lastMessageAt = now;
    _recent.add((now, bytes));
    _trim(now);
  }

  void _trim(DateTime now) {
    while (_recent.isNotEmpty && now.difference(_recent.first.$1) > window) {
      _recent.removeFirst();
    }
  }

  TopicStats snapshot(int liveDrops, [DateTime? at]) {
    final now = at ?? DateTime.now();
    _trim(now);
    // Over the window, or over the time since subscribing when that is
    // shorter, so the first seconds do not read low.
    final elapsed = now.difference(_since);
    final span = (elapsed < window ? elapsed : window).inMicroseconds /
        Duration.microsecondsPerSecond;
    final bytes = _recent.fold<int>(0, (sum, e) => sum + e.$2);
    return TopicStats(
      topic: topic,
      messageCount: messageCount,
      rate: span <= 0 ? 0 : _recent.length / span,
      bytesPerSecond: span <= 0 ? 0 : bytes / span,
      lastMessageAt: lastMessageAt,
      droppedCount: retiredDrops + liveDrops,
      decodeErrors: decodeErrors,
      throttleRate: throttleRate,
      window: window,
      subscribedAt: subscribedAt,
    );
  }
}
