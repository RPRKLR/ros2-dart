import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ros2_client/ros2_client.dart';

/// Owns a [Ros2Client] and exposes it to the widget subtree.
///
/// Handles the lifecycle most apps get wrong: connecting on mount, closing on
/// dispose, and reconnecting when the app returns from the background (mobile
/// platforms silently kill sockets while suspended).
class RosConnection extends StatefulWidget {
  /// Builds and owns a client for [uri], closing it when this widget is
  /// disposed.
  const RosConnection({
    required Uri this.uri,
    required this.child,
    this.reconnectPolicy = const ReconnectPolicy(),
    this.defaultCompression = Compression.cbor,
    this.reconnectOnResume = true,
    this.pauseWhenHidden = false,
    this.keepWhenHidden = const {},
    this.hiddenGrace = const Duration(seconds: 5),
    super.key,
  })  : client = null,
        closeClientOnDispose = true;

  /// Uses a client you construct and control.
  ///
  /// Useful when the client outlives the widget tree, when it is owned by a
  /// state-management layer, and in widget tests, where injecting a client
  /// with a fake transport avoids real network I/O.
  ///
  /// The client is *not* closed on dispose unless [closeClientOnDispose] is
  /// set, since the caller owns it.
  const RosConnection.withClient({
    required Ros2Client this.client,
    required this.child,
    this.closeClientOnDispose = false,
    this.reconnectOnResume = true,
    this.pauseWhenHidden = false,
    this.keepWhenHidden = const {},
    this.hiddenGrace = const Duration(seconds: 5),
    super.key,
  })  : uri = null,
        reconnectPolicy = const ReconnectPolicy(),
        defaultCompression = Compression.cbor;

  /// Set when built with the default constructor.
  final Uri? uri;

  /// Set when built with [RosConnection.withClient].
  final Ros2Client? client;

  /// Whether dispose closes the client.
  final bool closeClientOnDispose;
  final Widget child;
  final ReconnectPolicy reconnectPolicy;

  /// What subscriptions ask for when they do not say. CBOR, as for
  /// `Ros2Client`: over JSON rosbridge sends `inf` and `nan` alike as `null`,
  /// and `uint8[]` as base64, a quarter larger. Until 0.5.0 this defaulted to
  /// [Compression.none], so `RosConnection(uri:)` quietly got the worse one.
  ///
  /// Unused by [RosConnection.withClient], whose client has its own.
  final Compression defaultCompression;

  /// Reconnect when the app is resumed from the background.
  final bool reconnectOnResume;

  /// Stop receiving topics while the app is hidden, and take them up again
  /// when it is back: a phone in a pocket need not download the lidar.
  ///
  /// Streams stay open and go quiet meanwhile. Latched topics deliver again
  /// on return; see `TopicStats.subscribedAt`.
  final bool pauseWhenHidden;

  /// Topics [pauseWhenHidden] leaves running, such as those behind alerts.
  final Set<String> keepWhenHidden;

  /// How long the app must be hidden first, so a glance at another app does
  /// not drop and restart everything.
  final Duration hiddenGrace;

  /// The nearest client above [context].
  ///
  /// Throws if there is no [RosConnection] ancestor — use [maybeOf] when that
  /// is a legitimate state.
  static Ros2Client of(BuildContext context) {
    final client = maybeOf(context);
    if (client == null) {
      throw FlutterError(
        'RosConnection.of() found no RosConnection ancestor.\n'
        'Wrap the widget tree above this point in a RosConnection.',
      );
    }
    return client;
  }

  static Ros2Client? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RosScope>()?.client;

  /// The [TfListener] shared by everything under the nearest [RosConnection],
  /// started on first use and stopped when the connection is disposed.
  ///
  /// Sharing matters: `/tf` on a real robot runs at 50-200 Hz, so a listener
  /// per widget would multiply both the bridge traffic and the decode cost by
  /// the number of widgets on screen.
  static TfListener tfOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_RosScope>();
    if (scope == null) {
      throw FlutterError(
        'RosConnection.tfOf() found no RosConnection ancestor.\n'
        'Wrap the widget tree above this point in a RosConnection.',
      );
    }
    return scope.state._sharedTf();
  }

  @override
  State<RosConnection> createState() => _RosConnectionState();
}

class _RosConnectionState extends State<RosConnection>
    with WidgetsBindingObserver {
  late Ros2Client _client;
  TfListener? _tf;

  /// Running from the app being hidden until its subscriptions are held.
  Timer? _hiding;

  /// Whether they are held by this widget, not by the app for its own reasons.
  bool _holding = false;

  void _hold() {
    if (_client.isHoldingSubscriptions) return;
    _holding = true;
    _client.holdSubscriptions(except: widget.keepWhenHidden);
  }

  void _release() {
    _hiding?.cancel();
    _hiding = null;
    if (_holding) _client.releaseSubscriptions();
    _holding = false;
  }

  /// Built lazily so apps that never touch TF never subscribe to `/tf`.
  TfListener _sharedTf() {
    var tf = _tf;
    if (tf == null) {
      tf = TfListener(_client);
      _tf = tf;
      tf.start();
    }
    return tf;
  }

  void _disposeTf() {
    _tf?.stop();
    _tf = null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _client = _build();
    _connect();
  }

  Ros2Client _build() =>
      widget.client ??
      Ros2Client(
        widget.uri!,
        reconnectPolicy: widget.reconnectPolicy,
        defaultCompression: widget.defaultCompression,
      );

  void _connect() {
    // Connection failures are already routed into the reconnect loop and the
    // states stream; swallowing here keeps them off the zone error handler.
    _client.connect().catchError((Object _) {});
  }

  @override
  void didUpdateWidget(RosConnection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uri != widget.uri || oldWidget.client != widget.client) {
      _release();
      final old = _client;
      _disposeTf();
      _client = _build();
      _connect();
      // dispose() honours closeClientOnDispose; so must this, or swapping the
      // client leaves the old socket, its reconnect timer and every one of its
      // subscriptions alive for the life of the app.
      //
      // Not yet, though: descendants rebind to the new client later in this
      // frame, and a teleop widget sends its last stop to the old robot as it
      // does. Closing first would drop that stop and leave the robot moving.
      if (oldWidget.client == null || oldWidget.closeClientOnDispose) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.close());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _release();
    } else if (state != AppLifecycleState.inactive && widget.pauseWhenHidden) {
      _hiding ??= Timer(widget.hiddenGrace, _hold);
    }
    if (!widget.reconnectOnResume) return;
    if (state == AppLifecycleState.resumed && !_client.isConnected) {
      _connect();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release(); // The client may outlive this widget.
    _disposeTf();
    if (widget.client == null || widget.closeClientOnDispose) {
      _client.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _RosScope(client: _client, state: this, child: widget.child);
}

class _RosScope extends InheritedWidget {
  const _RosScope({
    required this.client,
    required this.state,
    required super.child,
  });

  final Ros2Client client;
  final _RosConnectionState state;

  @override
  bool updateShouldNotify(_RosScope oldWidget) => oldWidget.client != client;
}

/// Rebuilds as the connection state changes.
///
/// ```dart
/// RosConnectionBuilder(
///   builder: (context, state) => switch (state) {
///     RosConnectionState.connected => const RobotView(),
///     RosConnectionState.reconnecting => const Text('Reconnecting…'),
///     _ => const Text('Offline'),
///   },
/// )
/// ```
class RosConnectionBuilder extends StatelessWidget {
  const RosConnectionBuilder({required this.builder, super.key});

  final Widget Function(BuildContext context, RosConnectionState state) builder;

  @override
  Widget build(BuildContext context) {
    final client = RosConnection.of(context);
    return StreamBuilder<RosConnectionState>(
      stream: client.states,
      initialData: client.state,
      builder: (context, snapshot) =>
          builder(context, snapshot.data ?? RosConnectionState.disconnected),
    );
  }
}
