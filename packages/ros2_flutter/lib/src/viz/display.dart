import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:ros2_client/ros2_client.dart';

import 'displays.dart';
import 'marker_display.dart';
import 'scene.dart';
import 'scene_canvas.dart';

/// How a display is doing, worst last.
enum VizLevel { off, waiting, ok, warn, error }

/// A display's status line: a level for its colour, and text for a person.
typedef VizStatus = ({VizLevel level, String text});

/// A setting the displays panel can edit without knowing the display.
sealed class VizOption<T extends Object> {
  VizOption(this.key, this.label, this.value);

  /// Stable name for saving.
  final String key;
  final String label;
  T value;

  Object toJson() => value;
  void fromJson(Object? json) {
    if (json is T) value = json;
  }
}

/// A number edited with a slider.
class VizNumberOption extends VizOption<double> {
  VizNumberOption(
    super.key,
    super.label,
    super.value, {
    required this.min,
    required this.max,
    this.step = 0.1,
    this.unit = '',
  });
  final double min, max, step;
  final String unit;

  @override
  void fromJson(Object? json) {
    if (json is num) value = json.toDouble().clamp(min, max);
  }
}

/// On or off.
class VizSwitchOption extends VizOption<bool> {
  VizSwitchOption(super.key, super.label, super.value);
}

/// One of a fixed set of values.
class VizChoiceOption extends VizOption<String> {
  VizChoiceOption(super.key, super.label, super.value, this.choices);

  /// Stored value to shown label.
  final Map<String, String> choices;

  @override
  void fromJson(Object? json) {
    if (choices.containsKey(json)) value = json as String;
  }
}

/// A colour, as `0xAARRGGBB`.
class VizColorOption extends VizOption<int> {
  VizColorOption(super.key, super.label, super.value);
}

/// A kind of display: what it is called, which ROS types it can show, and
/// how to make one.
///
/// The built-in kinds are in [VizDisplayKind.builtIn]. An app adds its own,
/// such as a robot model drawn from its joint states, by passing them to
/// `VizScene(kinds: [...VizDisplayKind.builtIn, myKind])`.
class VizDisplayKind {
  const VizDisplayKind(
    this.id,
    this.label,
    this.types,
    this.create, {
    this.oneShot = false,
    this.defaultMaxRate = 0,
  });

  /// Stable name for saving.
  final String id;
  final String label;

  /// ROS types it can show; the first is the default. Empty for a display
  /// that draws without a topic, such as the grid.
  final List<String> types;
  final VizDisplay Function() create;

  /// Published once and then rarely, like a map: a long silence is normal,
  /// not a warning.
  final bool oneShot;

  /// The rate limit a new display of this kind starts with, in messages per
  /// second; 0 for none. Point clouds start throttled, since one can cost
  /// tens of megabits a second.
  final double defaultMaxRate;

  static const grid = VizDisplayKind('grid', 'Grid', [], GridDisplay.new);
  static const tf = VizDisplayKind('tf', 'TF', [], TfDisplay.new);
  static const cloud = VizDisplayKind(
    'cloud',
    'Point cloud',
    ['sensor_msgs/msg/PointCloud2'],
    CloudDisplay.new,
    defaultMaxRate: 5,
  );
  static const scan = VizDisplayKind(
      'scan',
      'Laser scan',
      [
        'sensor_msgs/msg/LaserScan',
      ],
      ScanDisplay.new);
  static const map = VizDisplayKind(
    'map',
    'Map',
    ['nav_msgs/msg/OccupancyGrid'],
    MapDisplay.new,
    oneShot: true,
  );
  static const path = VizDisplayKind(
      'path',
      'Path',
      [
        'nav_msgs/msg/Path',
      ],
      PathDisplay.new);
  static const pose = VizDisplayKind(
      'pose',
      'Pose',
      [
        'geometry_msgs/msg/PoseStamped',
        'geometry_msgs/msg/PoseWithCovarianceStamped',
        'nav_msgs/msg/Odometry',
      ],
      PoseDisplay.new);
  static const poseArray = VizDisplayKind(
      'poses',
      'Pose array',
      [
        'geometry_msgs/msg/PoseArray',
      ],
      PoseArrayDisplay.new);
  static const polygon = VizDisplayKind(
      'polygon',
      'Polygon',
      [
        'geometry_msgs/msg/PolygonStamped',
      ],
      PolygonDisplay.new);
  static const marker = VizDisplayKind(
      'marker',
      'Markers',
      [
        'visualization_msgs/msg/Marker',
        'visualization_msgs/msg/MarkerArray',
      ],
      MarkerDisplay.new);

  /// Every kind `ros2_flutter` provides.
  static const builtIn = [
    grid,
    tf,
    cloud,
    scan,
    map,
    path,
    pose,
    poseArray,
    polygon,
    marker,
  ];

  /// The first of [kinds] that can show [type].
  static VizDisplayKind? forType(String type, Iterable<VizDisplayKind> kinds) {
    for (final kind in kinds) {
      if (kind.types.contains(type)) return kind;
    }
    return null;
  }

  /// A robot drawn as boxes by [model], placed at the scene's base frame.
  ///
  /// [model] gets the base pose in the fixed frame and the latest
  /// `sensor_msgs/JointState`, or `null` until one arrives, and returns the
  /// boxes to draw. The robot's own shape stays in the app; a URDF from
  /// `/robot_description` is a later step.
  static VizDisplayKind robotModel(
    VizBoxModel model, {
    String id = 'robot',
    String label = 'Robot model',
  }) {
    late final VizDisplayKind kind;
    kind = VizDisplayKind(
        id,
        label,
        const [
          'sensor_msgs/msg/JointState',
        ],
        () => VizBoxModelDisplay(kind, model));
    return kind;
  }

  @override
  String toString() => 'VizDisplayKind($id)';
}

/// One message as it was received, for looking back at.
class VizRecord {
  VizRecord(this.at, this.body) : bytes = _sizeOf(body);

  /// When it arrived.
  final DateTime at;
  final Map<String, Object?> body;

  /// Roughly what it occupies.
  final int bytes;

  static int _sizeOf(Object? value) => switch (value) {
        TypedData() => value.lengthInBytes,
        String() => 16 + value.length,
        Map() => value.values.fold(48, (sum, v) => sum + 32 + _sizeOf(v)),
        // Numbers all alike, so a long array need not be walked.
        List() when value.isNotEmpty && value.first is num => 8 * value.length,
        List() => value.fold(16, (sum, v) => sum + 8 + _sizeOf(v)),
        _ => 8,
      };
}

/// One layer of the 3D view, normally fed by one topic.
///
/// Holds a subscription only while enabled and on screen, so a hidden layer
/// costs no bandwidth. Subclasses decode messages in [onMessage] and draw in
/// [draw].
abstract class VizDisplay {
  VizDisplay(this.kind, {required this.name, this.topic = '', this.type = ''});

  final VizDisplayKind kind;
  String name, topic, type;
  bool enabled = true;

  /// Upper limit on messages per second, enforced by the bridge. 0 = all.
  double maxRate = 0;

  /// [maxRate] as asked of the bridge; a display overrides it when losing a
  /// message would do harm.
  @protected
  double get bridgeRate => maxRate;

  /// The settings the displays panel shows for this display.
  List<VizOption<Object>> get options => const [];

  @protected
  VizScene? scene;
  StreamSubscription<JsonMessage>? _sub;
  DateTime? _attachedAt;
  bool _received = false;
  String? _decodeError;

  /// Oldest first. The first may be from before the scene's history starts:
  /// it is what the display was showing when it does.
  final _history = <VizRecord>[];

  /// The one last decoded.
  VizRecord? _shown;

  /// Why the topic is silent, once asked; see [status].
  TopicDiagnosis? _diagnosis;
  DateTime? _diagnosedAt;
  bool _diagnosing = false;

  /// Set while drawing when a transform is missing; cleared when it resolves.
  String? transformError;

  bool get needsTopic => kind.types.isNotEmpty;

  void attach(VizScene scene) {
    this.scene = scene;
    if (!enabled || !needsTopic || topic.isEmpty || _sub != null) return;
    _attachedAt = DateTime.now();
    _sub = scene.client
        .subscribeJson(
          topic,
          type: type.isEmpty ? null : type,
          // The bridge matches the publishers: no latched switch, and no
          // guess that delivers nothing. CBOR unless the type cannot go as
          // it, which the client works out.
          qos: QosProfile.auto,
          throttleRate: bridgeRate > 0 ? (1000 / bridgeRate).round() : null,
          backpressure: Backpressure.latest,
        )
        .listen((message) => receive(message.data));
  }

  /// Records a message, and shows it unless the scene is looking back.
  @protected
  void receive(Map<String, Object?> body) {
    final scene = this.scene!;
    _received = true;
    _diagnosis = null;
    final record = VizRecord(scene.clock(), body);
    _history.add(record);
    _historyBytes += record.bytes;
    if (scene.viewTime == null) _show(record);
    scene
      ..trimHistory()
      ..repaint();
  }

  void _show(VizRecord record) {
    _shown = record;
    messageTime = record.at;
    try {
      onMessage(record.body);
      _decodeError = null;
    } on Object catch (e) {
      _decodeError = '$e';
    }
  }

  /// When the message now in [onMessage] arrived, which on looking back is not
  /// now.
  @protected
  DateTime messageTime = DateTime.now();

  /// How far back messages still shape what is drawn: zero when each replaces
  /// the last, longer for a trail or a cloud that lingers. Looking back
  /// replays this much.
  @protected
  Duration get memory => Duration.zero;

  /// A message is leaving the recorded history. With a [memory], keep what it
  /// still contributes, and have [clear] start from that: a marker sent once
  /// must survive looking back long after.
  @protected
  void onForgotten(Map<String, Object?> json) {}

  /// Shows what was on screen at [time], or the present when `null`.
  void showAt(DateTime? time) {
    var last = _history.length - 1;
    while (time != null && last >= 0 && _history[last].at.isAfter(time)) {
      last--;
    }
    if (last < 0) {
      if (_shown != null) _reset();
      return;
    }
    if (identical(_history[last], _shown)) return;
    var next = last;
    if (memory > Duration.zero) {
      final since = _history[last].at.subtract(memory);
      while (next > 0 && !_history[next - 1].at.isBefore(since)) {
        next--;
      }
      final shown = _shown == null ? -1 : _history.indexOf(_shown!);
      if (shown < 0 || shown > last) {
        _reset();
      } else if (shown >= next) {
        next = shown + 1;
      }
    }
    for (; next <= last; next++) {
      _show(_history[next]);
    }
  }

  void _reset() {
    clear();
    _shown = null;
    _received = _history.isNotEmpty;
  }

  /// Forgets everything received, for a change of topic. Drop what
  /// [onForgotten] kept before calling this.
  @mustCallSuper
  void forget() {
    _history.clear();
    _historyBytes = 0;
    _reset();
  }

  /// What the recorded messages occupy, roughly.
  int get historyBytes => _historyBytes;
  int _historyBytes = 0;

  /// The earliest history start that would let [trimHistory] drop something.
  DateTime? get nextHistoryStart => _history.length > 1 ? _history[1].at : null;

  /// Drops what is not needed to look back as far as [start]. The message in
  /// force then stays, however old: a latched map is published once.
  void trimHistory(DateTime start) {
    var drop = 0;
    while (
        drop + 1 < _history.length && !_history[drop + 1].at.isAfter(start)) {
      drop++;
    }
    for (final record in _history.take(drop)) {
      _historyBytes -= record.bytes;
      if (memory > Duration.zero) {
        messageTime = record.at;
        try {
          onForgotten(record.body);
        } on Object {
          // Already reported when it was shown.
        }
      }
    }
    _history.removeRange(0, drop);
  }

  void detach() {
    unawaited(_sub?.cancel());
    _sub = null;
    _attachedAt = null;
  }

  /// Drops what is drawn.
  @mustCallSuper
  void clear() {
    _received = false;
    _decodeError = null;
    _diagnosis = null;
    _diagnosedAt = null;
    transformError = null;
  }

  /// Decodes one message. Throw to report it as undecodable in [status].
  void onMessage(Map<String, Object?> json) {}

  void draw(SceneCanvas canvas, VizScene scene);

  /// The pose of [frame] in the fixed frame, recording why when there is none.
  @protected
  RosTransform? resolve(VizScene scene, String frame) {
    try {
      final t = scene.poseOf(frame);
      transformError = null;
      return t;
    } on TfException catch (e) {
      transformError = e.message;
      return null;
    }
  }

  /// How long a topic may stay silent before the display asks why.
  @visibleForTesting
  static Duration diagnoseAfter = const Duration(seconds: 5);

  /// Asks the client why the topic is silent, at most every 15 s.
  void _diagnose(Ros2Client client) {
    final at = _diagnosedAt;
    if (_diagnosing ||
        (at != null &&
            DateTime.now().difference(at) < const Duration(seconds: 15))) {
      return;
    }
    _diagnosing = true;
    _diagnosedAt = DateTime.now();
    client.diagnoseTopic(topic, expectedType: type.isEmpty ? null : type).then(
        (d) {
      if (!_received) _diagnosis = d;
    }, onError: (Object _) {}).whenComplete(() => _diagnosing = false);
  }

  VizStatus get status {
    if (!enabled) return (level: VizLevel.off, text: 'Hidden');
    final scene = this.scene;
    if (scene?.viewTime case final time? when needsTopic) {
      if (_decodeError ?? transformError case final error?) {
        return (level: VizLevel.error, text: error);
      }
      final shown = _shown;
      return shown == null
          ? (level: VizLevel.waiting, text: 'Nothing received by then')
          : (
              level: VizLevel.ok,
              text: 'Received ${_ago(time.difference(shown.at))} by then',
            );
    }
    if (scene?.paused ?? false) {
      return (level: VizLevel.waiting, text: 'Paused');
    }
    if (needsTopic) {
      if (topic.isEmpty) {
        return (level: VizLevel.warn, text: 'No topic chosen');
      }
      if (_decodeError case final error?) {
        return (level: VizLevel.error, text: 'Cannot decode: $error');
      }
      if (!_received) {
        final since = _attachedAt;
        if (scene != null &&
            since != null &&
            DateTime.now().difference(since) > diagnoseAfter) {
          _diagnose(scene.client);
        }
        if (_diagnosis case final d? when d.health != TopicHealth.receiving) {
          return (
            level: d.health == TopicHealth.noPublisher
                ? VizLevel.waiting
                : VizLevel.warn,
            text: d.explanation,
          );
        }
        return (level: VizLevel.waiting, text: 'No messages on $topic yet');
      }
    }
    if (transformError case final error?) {
      return (level: VizLevel.error, text: error);
    }
    if (needsTopic && scene != null) {
      final stats = scene.client.statsFor(topic);
      final last = stats?.lastMessageAt;
      if (stats != null && last != null) {
        final age = DateTime.now().difference(last);
        if (!kind.oneShot && age > const Duration(seconds: 3)) {
          return (
            level: VizLevel.warn,
            text: 'Last message ${age.inSeconds} s ago',
          );
        }
        final hz = stats.rate;
        return (
          level: VizLevel.ok,
          text: kind.oneShot || hz == 0
              ? 'Received ${_ago(age)}'
              : '${hz.toStringAsFixed(hz < 10 ? 1 : 0)} Hz'
                  '${stats.isThrottled ? ' (rate-limited)' : ''}, '
                  '${_bandwidth(stats.bytesPerSecond)} uncompressed',
        );
      }
    }
    return (level: VizLevel.ok, text: 'Shown');
  }

  static String _ago(Duration age) =>
      age.inSeconds < 2 ? 'just now' : '${age.inSeconds} s ago';

  static String _bandwidth(double bytesPerSecond) {
    final bits = bytesPerSecond * 8;
    return bits >= 1e6
        ? '${(bits / 1e6).toStringAsFixed(1)} Mbit/s'
        : '${(bits / 1e3).toStringAsFixed(0)} kbit/s';
  }

  Map<String, Object?> toJson() => {
        'kind': kind.id,
        'name': name,
        'topic': topic,
        'type': type,
        'enabled': enabled,
        'maxRate': maxRate,
        'options': {for (final o in options) o.key: o.toJson()},
      };

  /// A display saved by [toJson], or `null` if its kind is not in [kinds].
  static VizDisplay? fromJson(
    Map<String, Object?> json,
    Iterable<VizDisplayKind> kinds,
  ) {
    VizDisplayKind? kind;
    for (final k in kinds) {
      if (k.id == json['kind']) kind = k;
    }
    if (kind == null) return null;
    final display = kind.create()
      ..name = json['name'] as String? ?? kind.label
      ..topic = json['topic'] as String? ?? ''
      ..type = json['type'] as String? ?? ''
      ..enabled = json['enabled'] as bool? ?? true
      ..maxRate = (json['maxRate'] as num?)?.toDouble() ?? 0;
    final options = json['options'];
    if (options is Map) {
      for (final o in display.options) {
        o.fromJson(options[o.key]);
      }
    }
    return display;
  }
}
