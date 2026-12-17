import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:ros2_client/ros2_client.dart';

import 'camera.dart';
import 'display.dart';
import 'displays.dart';

/// What a `RosVizView` shows: the displays, the fixed frame and the camera.
///
/// Notifies when the set-up changes. [frames] fires when only the picture
/// does, which with tf running is on every screen refresh.
///
/// Saving is the app's: [toJson] the set-up when [onChanged] says it
/// changed, and [restore] it at start, keyed per robot if it has several.
class VizScene extends ChangeNotifier {
  VizScene(
    this.client, {
    List<VizDisplay>? displays,
    this.kinds = VizDisplayKind.builtIn,
    this.baseFrame = 'base_link',
    this.onChanged,
  }) : displays = displays ?? defaultVizDisplays() {
    _listen();
  }

  final Ros2Client client;

  /// The kinds the displays panel offers, and [restore] understands.
  final List<VizDisplayKind> kinds;

  /// Called after every edit to the set-up, to save it.
  final VoidCallback? onChanged;

  /// The view's own tf, so that pausing can freeze it without stopping other
  /// users of tf. They share one bridge subscription.
  late TfListener tf;
  bool _started = false;
  StreamSubscription<Set<String>>? _tfSub;

  List<VizDisplay> displays;
  final camera = OrbitCamera();

  /// Keep the robot in the middle of the view.
  bool follow = true;

  /// The frame that is the robot: what [follow] centres on.
  String baseFrame;

  /// The frame everything is drawn in, or null to choose automatically.
  String? chosenFrame;

  final _Frames _frames = _Frames();
  Listenable get frames => _frames;
  void repaint() => _frames.fire();

  bool _active = false;
  bool _paused = false;

  void _listen() {
    // After a pause, the same buffer: what was known stays known, static
    // frames included, and the client replays latched /tf_static to a
    // listener joining a subscription another one holds.
    tf = _started ? TfListener(client, buffer: tf.buffer) : TfListener(client);
    _started = true;
    tf.start();
    _tfSub = tf.updates.listen((_) => repaint());
  }

  /// The chosen frame, or the most global one the robot publishes: without
  /// localization there is no `map`, and the view should still work.
  String get fixedFrame {
    if (chosenFrame case final chosen?) return chosen;
    final known = tf.buffer.frames;
    for (final frame in const ['map', 'odom']) {
      if (known.contains(frame)) return frame;
    }
    return tf.buffer.rootFrames.firstOrNull ?? 'map';
  }

  bool get _subscribed => _active && !_paused;

  void _resubscribe(bool wasSubscribed) {
    if (_subscribed == wasSubscribed) return;
    for (final d in displays) {
      _subscribed ? d.attach(this) : d.detach();
    }
  }

  /// Subscribes the displays while the view is on screen and only then.
  /// `RosVizView` sets it.
  set active(bool value) {
    final was = _subscribed;
    _active = value;
    _resubscribe(was);
  }

  bool get paused => _paused;

  /// Freezes the view on the moment it was paused: no messages arrive and
  /// transforms stop moving, while the camera still turns.
  set paused(bool value) {
    if (value == _paused) return;
    final was = _subscribed;
    _paused = value;
    if (value) {
      unawaited(_tfSub?.cancel());
      // Stopping keeps the buffer, so lookups keep answering for that moment.
      unawaited(tf.stop());
    } else {
      _listen();
    }
    _resubscribe(was);
    notifyListeners();
    repaint();
  }

  /// Applies an edit to [display]. Pass [resubscribe] when the topic or the
  /// rate limit changed.
  void changed(VizDisplay display, {bool resubscribe = false}) {
    if (resubscribe) {
      display
        ..detach()
        ..clear();
    }
    if (!display.enabled) {
      display.detach();
    } else if (_subscribed) {
      display.attach(this);
    }
    _edited();
  }

  void add(VizDisplay display) {
    displays.add(display);
    if (_subscribed) display.attach(this);
    _edited();
  }

  void remove(VizDisplay display) {
    display.detach();
    displays.remove(display);
    _edited();
  }

  /// Back to [defaults], or [defaultVizDisplays].
  void reset([List<VizDisplay>? defaults]) =>
      _replace(defaults ?? defaultVizDisplays(), frame: null);

  void _replace(List<VizDisplay> next, {required String? frame}) {
    for (final d in displays) {
      d.detach();
    }
    displays = next;
    chosenFrame = frame;
    if (_subscribed) {
      for (final d in displays) {
        d.attach(this);
      }
    }
    _edited();
  }

  void setFrame(String? frame) {
    chosenFrame = frame;
    _edited();
  }

  void _edited() {
    notifyListeners();
    repaint();
    onChanged?.call();
  }

  /// The set-up, for saving: displays, settings and fixed frame.
  Map<String, Object?> toJson() => {
        'frame': chosenFrame,
        'displays': [for (final d in displays) d.toJson()],
      };

  /// Applies a set-up saved by [toJson]. Displays of kinds not in [kinds]
  /// are skipped; anything unreadable leaves the scene as it is and returns
  /// false.
  bool restore(Map<String, Object?> json) {
    final List<VizDisplay> loaded;
    final String? frame;
    try {
      loaded = [
        for (final d in json['displays']! as List)
          VizDisplay.fromJson((d as Map).cast<String, Object?>(), kinds),
      ].nonNulls.toList();
      frame = json['frame'] as String?;
    } on Object catch (e) {
      debugPrint('Ignoring an unreadable saved view: $e');
      return false;
    }
    _replace(loaded, frame: frame);
    return true;
  }

  @override
  void dispose() {
    active = false;
    unawaited(_tfSub?.cancel());
    unawaited(tf.stop());
    _frames.dispose();
    super.dispose();
  }
}

class _Frames extends ChangeNotifier {
  void fire() => notifyListeners();
}
