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
/// It remembers the last [history] of every shown display and of tf, and
/// [rewindTo] shows a past moment of it.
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
    this.history = const Duration(seconds: 30),
    this.maxHistoryBytes = 100 * 1024 * 1024,
    @visibleForTesting this.clock = DateTime.now,
  }) : displays = displays ?? defaultVizDisplays() {
    _listen();
  }

  final Ros2Client client;

  /// The kinds the displays panel offers, and [restore] understands.
  final List<VizDisplayKind> kinds;

  /// Called after every edit to the set-up, to save it.
  final VoidCallback? onChanged;

  /// How far back [rewindTo] can go; zero keeps only the present.
  final Duration history;

  /// Roughly how much memory [history] may use. Beyond it the oldest messages
  /// go first and [historyCutShort] says so.
  final int maxHistoryBytes;

  /// Now.
  final DateTime Function() clock;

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
    tf = TfListener(
      client,
      buffer: _started
          ? tf.buffer
          // Longer than the history, since stamps trail arrival.
          : TfBuffer(cacheTime: history + const Duration(seconds: 10)),
    );
    _started = true;
    tf.start();
    _tfSub = tf.updates.listen((_) {
      final now = clock();
      // Tf runs at up to 200 Hz; 20 is enough to look back by.
      if (_tfTimes.isEmpty ||
          now.difference(_tfTimes.last.$1).inMilliseconds >= 50) {
        final stamp = _robotStamp();
        if (stamp != null) _tfTimes.add((now, stamp));
        trimHistory();
      }
      if (_viewTime == null) repaint();
    });
  }

  /// What the robot's clock said when: its stamps need not agree with this
  /// device's clock, and under simulation never do.
  final _tfTimes = <(DateTime, RosTime)>[];

  /// The newest stamp of the moving frame nearest the robot. Not the newest
  /// of all: localization stamps `map -> odom` into the future.
  RosTime? _robotStamp() {
    final buffer = tf.buffer;
    final seen = <String>{}; // A misconfigured robot may publish a cycle.
    for (String? f = baseFrame;
        f != null && seen.add(f);
        f = buffer.parentOf(f)) {
      final stamp = buffer.frameInfo(f)?.lastStamp;
      if (stamp != null) return stamp;
    }
    return buffer.frames
        .map((f) => buffer.frameInfo(f)?.lastStamp)
        .nonNulls
        .firstOrNull;
  }

  DateTime? _viewTime, _historyStart, _historyEnd, _cutAt;

  /// Where every frame was at [viewTime], relative to one of them. Taken once,
  /// so a moment can be looked at for longer than tf is kept.
  Map<String, RosTransform>? _past;

  /// The past moment shown, or `null` for the present.
  DateTime? get viewTime => _viewTime;

  /// The oldest moment [rewindTo] can show, or `null` before anything arrived.
  DateTime? get historyStart => _historyStart;

  /// When something last arrived.
  DateTime? get historyEnd => _historyEnd;

  /// Whether [maxHistoryBytes] is keeping the history shorter than [history].
  bool get historyCutShort =>
      _cutAt != null && _cutAt!.isAfter(clock().subtract(history));

  /// Shows [time], within the history, or the present for `null` and for any
  /// time after the last message. New messages go on being recorded.
  ///
  /// Simulation restarting inside the history loses the transforms from before
  /// it, and the displays that need them say so.
  void rewindTo(DateTime? time) {
    final start = _historyStart, end = _historyEnd;
    if (time != null && (start == null || !time.isBefore(end!))) time = null;
    if (time != null && time.isBefore(start!)) time = start;
    _viewTime = time;
    _past = time == null ? null : _framesAt(time);
    for (final d in displays) {
      d.showAt(time);
    }
    notifyListeners();
    repaint();
  }

  /// Back to the present, and out of a pause.
  void goLive() {
    rewindTo(null);
    paused = false;
  }

  Map<String, RosTransform> _framesAt(DateTime time) {
    // Before any moving frame was heard from, static ones alone resolve.
    var stamp = const RosTime(nanosec: 1000);
    for (final (at, robot) in _tfTimes) {
      if (at.isAfter(time)) break;
      stamp = robot;
    }
    final fixed = fixedFrame;
    final poses = <String, RosTransform>{};
    for (final frame in tf.buffer.frames) {
      try {
        poses[frame] =
            tf.buffer.lookupOrThrow(fixed, frame, time: stamp, holdLast: true);
      } on TfException {
        // Not known then; [poseOf] says so.
      }
    }
    return poses;
  }

  /// The pose of [frame] in [fixedFrame] at the moment shown: now, or
  /// [viewTime]. Throws a [TfException] saying why there is none.
  ///
  /// Displays draw with this rather than with [tf], which knows only the
  /// present.
  RosTransform poseOf(String frame) {
    final past = _past;
    if (past == null) return tf.buffer.lookupOrThrow(fixedFrame, frame);
    final name = TfBuffer.normaliseFrame(frame);
    final fixed = TfBuffer.normaliseFrame(fixedFrame);
    if (name == fixed) return TransformMath.identity;
    final pose = past[name], origin = past[fixed];
    if (pose == null || origin == null) {
      throw TfException(
          'No transform from "$name" to "$fixed" is known for that moment');
    }
    return origin.inverse.compose(pose);
  }

  /// [poseOf], or `null` where it would throw.
  RosTransform? tryPoseOf(String frame) {
    try {
      return poseOf(frame);
    } on TfException {
      return null;
    }
  }

  /// Drops what is older than [history] or over [maxHistoryBytes]. Displays
  /// call it as messages arrive.
  void trimHistory() {
    final now = _historyEnd = clock();
    var start = now.subtract(history);
    final before = _historyStart ??= now;
    if (start.isBefore(before)) start = before;
    void trim() {
      for (final d in displays) {
        d.trimHistory(start);
      }
    }

    trim();
    while (
        displays.fold(0, (sum, d) => sum + d.historyBytes) > maxHistoryBytes) {
      final next = displays.map((d) => d.nextHistoryStart).nonNulls;
      if (next.isEmpty) break;
      start = next.reduce((a, b) => a.isBefore(b) ? a : b);
      _cutAt = start;
      trim();
    }
    _historyStart = start;
    var drop = 0;
    while (
        drop + 1 < _tfTimes.length && !_tfTimes[drop + 1].$1.isAfter(start)) {
      drop++;
    }
    _tfTimes.removeRange(0, drop);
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
        ..forget();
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
    _viewTime = null;
    _past = null;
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
