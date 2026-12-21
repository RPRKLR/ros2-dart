import '../messages/geometry_msgs.dart';
import '../messages/std_msgs.dart';
import 'transform_math.dart';

/// Thrown when a transform cannot be resolved.
final class TfException implements Exception {
  TfException(this.message);
  final String message;

  @override
  String toString() => 'TfException: $message';
}

/// One timestamped sample of a frame's transform relative to its parent.
final class _Sample {
  const _Sample(this.stampMicros, this.transform);

  /// Microseconds since epoch. Deliberately not nanoseconds: `sec * 1e9`
  /// exceeds 2^53 for real epoch times and would lose precision on the web,
  /// where Dart ints are doubles.
  final int stampMicros;
  final RosTransform transform;
}

/// History of one frame relative to its parent.
final class _FrameHistory {
  _FrameHistory(this.parent);

  String parent;

  /// Ascending by timestamp.
  final List<_Sample> samples = [];

  /// Set for `/tf_static`, which is latched and valid at any time.
  RosTransform? staticTransform;

  /// Wall-clock time of the latest transform received for this frame,
  /// accepted or not: what says a publisher stopped, whatever its stamps say.
  DateTime? lastReceivedAt;

  /// Transforms received for this frame, including ones the buffer refused.
  int received = 0;

  bool get isStatic => staticTransform != null;

  /// Consecutive samples rejected for being implausibly far from the rest.
  int _outlierRejects = 0;

  /// How many in a row before the jump is accepted as a real clock change.
  static const int _outlierRejectLimit = 10;

  /// Consecutive arrivals stamped before the newest sample held, in arrival
  /// order.
  final List<_Sample> _backwardRun = [];

  /// How many arrivals in a row must go back in time before the clock is
  /// taken to have restarted.
  ///
  /// Small, because one publisher's stamps for one frame reach the bridge in
  /// order: a run of older stamps is a clock that went back, not reordering.
  static const int _backwardRunLimit = 3;

  /// Adds a sample, returning false if it was rejected as a clock outlier.
  ///
  /// [clockMicros] is the stamp of the latest sample the buffer accepted for
  /// any frame: the best evidence of what time it is now.
  ///
  /// One sample from a node whose clock is a minute fast would otherwise
  /// anchor the trim window a minute into the future, dropping every good
  /// sample already held *and* every good sample that arrives afterwards —
  /// the buffer never recovers, and the UI silently stops updating with no
  /// diagnostic. Clock skew between a robot and a bridge is routine.
  ///
  /// So a sample more than [cacheTime] away from the newest held, in either
  /// direction, is refused — unless the rest of the tree agrees with it. A
  /// frame that is only published now and then (a detected marker, a docking
  /// station) is not an outlier when it reappears: every other frame is
  /// already at that time. Refusing it, as this once did, hid the first nine
  /// samples after every gap and all but one in ten of a slow publisher's.
  ///
  /// If refused samples keep coming, the clock really has moved and the
  /// buffer re-baselines onto it rather than rejecting good data forever.
  /// Backwards is the common case: sim time restarts from zero on every
  /// Gazebo restart. A jump back *within* the window is caught by its own
  /// rule — a run of arrivals each older than the newest held — because
  /// those samples are not outliers by distance: a reset early in a run, or
  /// `ros2 bag play --loop` on a short bag, otherwise left the pre-restart
  /// samples answering "latest" and interpolated across the restart.
  bool insert(_Sample sample, Duration cacheTime, int? clockMicros) {
    final window = cacheTime.inMicroseconds;
    if (samples.isNotEmpty &&
        (sample.stampMicros - samples.last.stampMicros).abs() > window) {
      final corroborated = clockMicros != null &&
          (sample.stampMicros - clockMicros).abs() <= window;
      if (!corroborated && ++_outlierRejects < _outlierRejectLimit) {
        return false;
      }
      samples.clear();
      _backwardRun.clear();
    }
    _outlierRejects = 0;

    if (samples.isNotEmpty && sample.stampMicros < samples.last.stampMicros) {
      _backwardRun.add(sample);
      if (_backwardRun.length >= _backwardRunLimit) {
        // The clock went back: what came before no longer applies.
        samples
          ..clear()
          ..addAll(_backwardRun..sort(_byStamp));
        _backwardRun.clear();
        return true;
      }
    } else {
      _backwardRun.clear();
    }

    // Usually append; a late-arriving sample needs an ordered insert.
    if (samples.isEmpty || sample.stampMicros >= samples.last.stampMicros) {
      samples.add(sample);
    } else {
      var i = samples.length - 1;
      while (i > 0 && samples[i - 1].stampMicros > sample.stampMicros) {
        i--;
      }
      samples.insert(i, sample);
    }

    final cutoff = samples.last.stampMicros - window;
    var drop = 0;
    while (drop < samples.length - 1 && samples[drop].stampMicros < cutoff) {
      drop++;
    }
    if (drop > 0) samples.removeRange(0, drop);
    return true;
  }

  static int _byStamp(_Sample a, _Sample b) =>
      a.stampMicros.compareTo(b.stampMicros);

  /// The transform at [micros], interpolating between the bracketing samples.
  ///
  /// Returns `null` if the time lies outside the buffered window by more than
  /// [tolerance].
  ///
  /// [holdLast] answers with the last sample for any time after it.
  RosTransform? at(int? micros, Duration tolerance, {bool holdLast = false}) {
    final staticValue = staticTransform;
    // Dynamic samples win when there are any. A frame published on both /tf
    // and /tf_static is a robot-side mistake, but answering from the latched
    // value while live data sits unread in the buffer is the dangerous way to
    // resolve it: the marker stops moving and nothing says why.
    if (samples.isEmpty) return staticValue;
    if (holdLast && micros != null && micros >= samples.last.stampMicros) {
      return samples.last.transform;
    }
    final dynamicValue = _dynamicAt(micros, tolerance);
    return dynamicValue ?? staticValue;
  }

  RosTransform? _dynamicAt(int? micros, Duration tolerance) {
    if (samples.isEmpty) return null;

    // A null or zero stamp means "latest available", matching tf2.
    if (micros == null || micros == 0) return samples.last.transform;

    final toleranceMicros = tolerance.inMicroseconds;
    if (micros >= samples.last.stampMicros) {
      return micros - samples.last.stampMicros <= toleranceMicros
          ? samples.last.transform
          : null;
    }
    if (micros <= samples.first.stampMicros) {
      return samples.first.stampMicros - micros <= toleranceMicros
          ? samples.first.transform
          : null;
    }

    var low = 0;
    var high = samples.length - 1;
    while (high - low > 1) {
      final mid = (low + high) ~/ 2;
      if (samples[mid].stampMicros <= micros) {
        low = mid;
      } else {
        high = mid;
      }
    }

    final before = samples[low];
    final after = samples[high];
    final span = after.stampMicros - before.stampMicros;
    if (span <= 0) return before.transform;

    final t = (micros - before.stampMicros) / span;
    return before.transform.lerpTo(after.transform, t);
  }
}

/// A tf2 transform buffer: stores the frame tree and answers lookups.
///
/// This is the pure-Dart core with no ROS coupling, so it can be unit tested
/// and driven from a bag file as easily as from a live robot. Use `TfListener`
/// to feed it from `/tf` and `/tf_static`.
final class TfBuffer {
  TfBuffer({
    this.cacheTime = const Duration(seconds: 10),
    this.tolerance = const Duration(milliseconds: 100),
  });

  /// How much history to retain per frame.
  final Duration cacheTime;

  /// How far outside the buffered window a lookup may reach before failing.
  final Duration tolerance;

  final Map<String, _FrameHistory> _frames = {};

  /// Records a transform. [isStatic] marks it as latched, valid at any time.
  void setTransform(RosTransformStamped stamped, {bool isStatic = false}) {
    final child = _strip(stamped.childFrameId);
    final parent = _strip(stamped.header.frameId);
    if (child.isEmpty || parent.isEmpty || child == parent) return;

    final history = _frames.putIfAbsent(child, () => _FrameHistory(parent));
    // A frame can be re-parented at runtime; the old history no longer applies.
    if (history.parent != parent) {
      history.parent = parent;
      history.samples.clear();
      history.staticTransform = null;
    }
    history
      ..lastReceivedAt = DateTime.now()
      ..received += 1;

    if (isStatic) {
      history.staticTransform = stamped.transform;
      return;
    }
    final sample = _Sample(
        stamped.header.stamp.sinceEpoch.inMicroseconds, stamped.transform);
    if (history.insert(sample, cacheTime, _clockMicros)) {
      _clockMicros = sample.stampMicros;
    }
  }

  /// The stamp of the latest dynamic sample accepted for any frame.
  ///
  /// Not the maximum: after a sim restart the newest stamp ever seen is the
  /// one thing that is certainly wrong.
  int? _clockMicros;

  /// The transform mapping points from [sourceFrame] into [targetFrame], or
  /// `null` if it cannot be resolved.
  ///
  /// [time] defaults to the latest available. Prefer [lookupOrThrow] when you
  /// want to know *why* a lookup failed.
  RosTransform? lookup(String targetFrame, String sourceFrame,
      {RosTime? time}) {
    try {
      return lookupOrThrow(targetFrame, sourceFrame, time: time);
    } on TfException {
      return null;
    }
  }

  /// As [lookup], but throws [TfException] describing the failure.
  ///
  /// [holdLast] is for looking back at [time] rather than placing a message:
  /// a frame not heard from since keeps its last transform, as it did then,
  /// instead of failing.
  RosTransform lookupOrThrow(String targetFrame, String sourceFrame,
      {RosTime? time, bool holdLast = false}) {
    final target = _strip(targetFrame);
    final source = _strip(sourceFrame);
    final micros = time?.sinceEpoch.inMicroseconds;

    if (target == source) return TransformMath.identity;

    final sourceChain = _ancestry(source);
    final targetChain = _ancestry(target);

    if (sourceChain.length == 1 &&
        !_frames.containsKey(source) &&
        !_isKnownParent(source)) {
      throw TfException('Frame "$source" does not exist in the tf tree. '
          'Known frames: ${frames.join(', ')}');
    }
    if (targetChain.length == 1 &&
        !_frames.containsKey(target) &&
        !_isKnownParent(target)) {
      throw TfException('Frame "$target" does not exist in the tf tree. '
          'Known frames: ${frames.join(', ')}');
    }

    final targetIndex = <String, int>{
      for (var i = 0; i < targetChain.length; i++) targetChain[i]: i,
    };

    var lcaInSource = -1;
    var lcaInTarget = -1;
    for (var i = 0; i < sourceChain.length; i++) {
      final index = targetIndex[sourceChain[i]];
      if (index != null) {
        lcaInSource = i;
        lcaInTarget = index;
        break;
      }
    }

    if (lcaInSource < 0) {
      throw TfException('"$source" and "$target" are in disconnected tf trees '
          '(roots "${sourceChain.last}" and "${targetChain.last}")');
    }

    final lcaToSource =
        _composeDown(sourceChain, lcaInSource, micros, holdLast);
    final lcaToTarget =
        _composeDown(targetChain, lcaInTarget, micros, holdLast);
    return lcaToTarget.inverse.compose(lcaToSource);
  }

  /// The transform at [time] if the buffer covers it, otherwise the latest,
  /// saying which it is; `null` only if neither resolves.
  ///
  /// What drawing a sensor message needs: where the sensor was when it
  /// measured, or the newest pose when that has already left the buffer or
  /// not yet arrived. With [time] `null` it is simply the latest.
  TfLookup? lookupWithFallback(String targetFrame, String sourceFrame,
      {required RosTime? time}) {
    if (time != null) {
      final exact = lookup(targetFrame, sourceFrame, time: time);
      if (exact != null) {
        return TfLookup(exact, requested: time, isLatest: false);
      }
    }
    final latest = lookup(targetFrame, sourceFrame);
    return latest == null
        ? null
        : TfLookup(latest, requested: time, isLatest: true);
  }

  /// What the buffer knows about [frame], or `null` if it knows nothing.
  ///
  /// A frame that stopped updating is the usual reason a view freezes, and
  /// [TfFrameInfo.lastReceivedAt] shows it by the wall clock, whatever the
  /// frame's stamps say. A root frame, known only as some frame's parent, has
  /// no parent and no samples.
  TfFrameInfo? frameInfo(String frame) {
    final name = _strip(frame);
    final history = _frames[name];
    if (history == null) {
      return _isKnownParent(name) ? TfFrameInfo(frame: name) : null;
    }
    final samples = history.samples;
    double? rate;
    if (samples.length >= 2) {
      final span = samples.last.stampMicros - samples.first.stampMicros;
      if (span > 0) {
        rate = (samples.length - 1) * Duration.microsecondsPerSecond / span;
      }
    }
    return TfFrameInfo(
      frame: name,
      parent: history.parent,
      isStatic: history.isStatic,
      lastStamp: samples.isEmpty
          ? null
          : RosTime.fromDateTime(DateTime.fromMicrosecondsSinceEpoch(
              samples.last.stampMicros,
              isUtc: true)),
      lastReceivedAt: history.lastReceivedAt,
      sampleCount: samples.length,
      received: history.received,
      rate: rate,
    );
  }

  /// Whether [lookup] would succeed.
  bool canTransform(String targetFrame, String sourceFrame, {RosTime? time}) =>
      lookup(targetFrame, sourceFrame, time: time) != null;

  /// Maps a point from [sourceFrame] into [targetFrame].
  Point? transformPoint(Point point, String targetFrame, String sourceFrame,
          {RosTime? time}) =>
      lookup(targetFrame, sourceFrame, time: time)?.transformPoint(point);

  /// Maps a pose from [sourceFrame] into [targetFrame].
  Pose? transformPose(Pose pose, String targetFrame, String sourceFrame,
          {RosTime? time}) =>
      lookup(targetFrame, sourceFrame, time: time)?.transformPose(pose);

  /// Every frame the buffer knows about, parents included.
  Set<String> get frames => {
        for (final entry in _frames.entries) ...[entry.key, entry.value.parent],
      };

  /// The parent of [frame], or `null` if it is a root or unknown.
  String? parentOf(String frame) => _frames[_strip(frame)]?.parent;

  /// Roots of the tf forest — frames that are never a child.
  Set<String> get rootFrames =>
      frames.where((f) => !_frames.containsKey(f)).toSet();

  /// A readable rendering of the frame tree, for diagnostics.
  String describe() {
    final buffer = StringBuffer();
    for (final root in rootFrames) {
      buffer.writeln(root);
      _describeChildren(buffer, root, '  ');
    }
    return buffer.toString();
  }

  void _describeChildren(StringBuffer out, String parent, String indent) {
    for (final entry in _frames.entries) {
      if (entry.value.parent != parent) continue;
      final kind = entry.value.isStatic
          ? 'static'
          : '${entry.value.samples.length} samples';
      out.writeln('$indent${entry.key}  ($kind)');
      _describeChildren(out, entry.key, '$indent  ');
    }
  }

  void clear() {
    _frames.clear();
    _clockMicros = null;
  }

  bool _isKnownParent(String frame) =>
      _frames.values.any((h) => h.parent == frame);

  /// [frame, parent, ..., root].
  ///
  /// Throws [TfException] on a cycle. Truncating at the repeat instead would
  /// let each direction resolve through a different edge, so `lookup(a, b)`
  /// and `lookup(b, a)` disagree and a round trip does not return to where it
  /// started — a marker placed confidently in the wrong spot. A cycle means
  /// the tf tree is broken; saying so is the only honest answer.
  List<String> _ancestry(String frame) {
    final chain = <String>[frame];
    final seen = <String>{frame};
    var current = frame;
    while (true) {
      final history = _frames[current];
      if (history == null) break;
      final parent = history.parent;
      if (!seen.add(parent)) {
        throw TfException(
            'The tf tree contains a cycle: ${[...chain, parent].join(' -> ')}. '
            'Two publishers are probably claiming the same child frame.');
      }
      chain.add(parent);
      current = parent;
    }
    return chain;
  }

  /// Composes from `chain[lcaIndex]` down to `chain[0]`.
  RosTransform _composeDown(
      List<String> chain, int lcaIndex, int? micros, bool holdLast) {
    var result = TransformMath.identity;
    for (var i = lcaIndex - 1; i >= 0; i--) {
      final frame = chain[i];
      final history = _frames[frame]!;
      final transform = history.at(micros, tolerance, holdLast: holdLast);
      if (transform == null) {
        throw TfException(
            'No transform for "$frame" at the requested time; buffer holds '
            '${history.samples.length} samples over '
            '${_windowDescription(history)}');
      }
      result = result.compose(transform);
    }
    return result;
  }

  static String _windowDescription(_FrameHistory history) {
    if (history.isStatic) return 'a static transform';
    if (history.samples.isEmpty) return 'no samples';
    final span =
        history.samples.last.stampMicros - history.samples.first.stampMicros;
    return '${(span / 1e6).toStringAsFixed(2)} s';
  }

  /// tf2 treats "/odom" and "odom" as the same frame.
  ///
  /// Public because everything comparing frame names has to agree with the
  /// buffer, and a helper that only the buffer could reach is how `TfListener`
  /// ended up with a name check the buffer disagreed with.
  static String normaliseFrame(String frame) =>
      frame.startsWith('/') ? frame.substring(1) : frame;

  static String _strip(String frame) => normaliseFrame(frame);
}

/// A transform from `TfBuffer.lookupWithFallback`, and which one it is.
final class TfLookup {
  const TfLookup(this.transform,
      {required this.requested, required this.isLatest});

  final RosTransform transform;

  /// The stamp that was asked for, or `null` for the latest.
  final RosTime? requested;

  /// True if this is the latest transform rather than the one at
  /// [requested]: the stamp was outside the buffer, or none was given.
  final bool isLatest;

  @override
  String toString() =>
      'TfLookup(${isLatest ? 'latest' : 'at $requested'}: $transform)';
}

/// What a `TfBuffer` knows about one frame; see `TfBuffer.frameInfo`.
final class TfFrameInfo {
  const TfFrameInfo({
    required this.frame,
    this.parent,
    this.isStatic = false,
    this.lastStamp,
    this.lastReceivedAt,
    this.sampleCount = 0,
    this.received = 0,
    this.rate,
  });

  final String frame;

  /// `null` for a root frame.
  final String? parent;

  /// Published on `/tf_static`: valid at any time, never updated.
  final bool isStatic;

  /// The stamp of the newest buffered sample.
  final RosTime? lastStamp;

  /// Wall-clock arrival of the latest transform for this frame.
  final DateTime? lastReceivedAt;

  /// Samples held, within the buffer's cache time.
  final int sampleCount;

  /// Transforms received in all, including any the buffer refused.
  final int received;

  /// Updates per second, from the held samples' stamps; `null` with fewer
  /// than two, and for a static frame.
  final double? rate;

  @override
  String toString() => 'TfFrameInfo($frame <- ${parent ?? 'root'}'
      '${isStatic ? ', static' : ''}'
      '${rate == null ? '' : ', ${rate!.toStringAsFixed(1)} Hz'})';
}
