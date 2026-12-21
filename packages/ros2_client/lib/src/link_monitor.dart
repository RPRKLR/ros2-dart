import 'dart:async';

import 'client.dart';
import 'messages/service.dart' show ServiceCallException;
import 'transport/transport.dart' show RosConnectionState;

/// How well a connection is working, beyond whether its socket is open.
enum LinkHealth {
  offline,
  connecting,

  /// Answers promptly, or, on a bridge without `rosapi`, cannot be measured.
  good,

  /// Answers, late enough that what is shown trails the robot.
  slow,

  /// Open, and has stopped answering.
  stuck,
}

/// Measures a client's link instead of trusting its socket.
///
/// `RosConnectionState.connected` says only that the socket is open. On a
/// link slower than the robot's data, messages queue at the bridge and the
/// app shows the past, seconds of it, still "connected". This times a small
/// request every few seconds; the answer waits in the same queue.
///
/// ```dart
/// final link = LinkMonitor(ros);
/// link.changes.listen((_) => print('${link.health} ${link.delay}'));
/// ```
///
/// A bridge serving one call at a time (`call_services_in_new_thread` off, the
/// default before rosbridge 4) also reads as [LinkHealth.stuck] while a long
/// call holds it up, which it is.
final class LinkMonitor {
  LinkMonitor(
    this._client, {
    Duration every = const Duration(seconds: 2),
    this.timeout = const Duration(seconds: 4),
    this.slowAfter = const Duration(milliseconds: 400),
  }) {
    _states = _client.states.listen((_) {
      _delay = null;
      _missed = false;
      _changed();
      unawaited(_measure());
    });
    _timer = Timer.periodic(every, (_) => unawaited(_measure()));
  }

  final Ros2Client _client;

  /// How long to wait for one answer.
  final Duration timeout;

  /// The round trip above which the link counts as slow.
  final Duration slowAfter;

  late final StreamSubscription<RosConnectionState> _states;
  late final Timer _timer;
  final _changes = StreamController<void>.broadcast();

  Duration? _delay;
  bool _missed = false;

  /// Whether this bridge has ever answered. One that never has lacks
  /// `rosapi`, which is not a fault of the link.
  bool _answers = false;
  bool _measuring = false;

  /// The last round trip, or `null` before one completes on this connection.
  Duration? get delay => _delay;

  /// Fires after every measurement and connection state change.
  Stream<void> get changes => _changes.stream;

  LinkHealth get health => switch (_client.state) {
        RosConnectionState.connected => _missed && _answers
            ? LinkHealth.stuck
            : (_delay ?? Duration.zero) > slowAfter
                ? LinkHealth.slow
                : LinkHealth.good,
        RosConnectionState.connecting ||
        RosConnectionState.reconnecting =>
          LinkHealth.connecting,
        _ => LinkHealth.offline,
      };

  /// One at a time: on a link this slow, more would only add to the queue.
  Future<void> _measure() async {
    if (_measuring || !_client.isConnected) return;
    _measuring = true;
    try {
      _delay = await _client.ping(timeout: timeout);
      _missed = false;
      _answers = true;
    } on ServiceCallException {
      // An answer all the same: the bridge is there, and rosapi is not.
      _delay = null;
      _missed = false;
    } on Object {
      _missed = _client.isConnected;
    } finally {
      _measuring = false;
    }
    _changed();
  }

  void _changed() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _timer.cancel();
    unawaited(_states.cancel());
    unawaited(_changes.close());
  }
}
