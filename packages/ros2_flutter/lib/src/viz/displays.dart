import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:ros2_client/ros2_client.dart';

import 'display.dart';
import 'grid_image.dart';
import 'scene.dart';
import 'scene_canvas.dart';

/// The displays `ros2_flutter` provides, as `VizDisplayKind.builtIn` lists.
/// A view for a robot running Nav2: the grid, the map and costmaps, the
/// plans and footprint, a laser scan and tf. Displays whose topic nothing
/// publishes say so, and can be hidden or removed.
List<VizDisplay> defaultVizDisplays() {
  T on<T extends VizDisplay>(
    T d,
    String name,
    String topic, {
    bool enabled = true,
  }) {
    return d
      ..name = name
      ..topic = topic
      ..type = d.kind.types.first
      ..enabled = enabled
      ..maxRate = d.kind.defaultMaxRate;
  }

  return [
    GridDisplay(),
    on(MapDisplay(), 'Map', '/map'),
    on(
      MapDisplay()..palette.value = GridPalette.costmap.name,
      'Global costmap',
      '/global_costmap/costmap',
      enabled: false,
    ),
    on(
      MapDisplay()..palette.value = GridPalette.costmap.name,
      'Local costmap',
      '/local_costmap/costmap',
    ),
    on(ScanDisplay(), 'Laser scan', '/scan'),
    on(PathDisplay(), 'Global plan', '/plan'),
    on(PathDisplay()..color.value = 0xFFFFB020, 'Local plan', '/local_plan'),
    on(PolygonDisplay(), 'Footprint', '/local_costmap/published_footprint'),
    TfDisplay(),
  ];
}

/// A ROS pose as a transform.
RosTransform transformOf(Pose pose) => RosTransform(
      translation: pose.position.toVector3(),
      rotation: pose.orientation,
    );

class GridDisplay extends VizDisplay {
  GridDisplay() : super(VizDisplayKind.grid, name: 'Grid');

  final cell = VizNumberOption(
    'cell',
    'Cell size',
    1,
    min: 0.25,
    max: 10,
    step: 0.25,
    unit: 'm',
  );
  final extent = VizNumberOption(
    'extent',
    'Size',
    40,
    min: 10,
    max: 200,
    step: 10,
    unit: 'm',
  );

  @override
  List<VizOption<Object>> get options => [cell, extent];

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final half = (extent.value / cell.value / 2).round();
    // Centred on the view, but on whole cells so the lines stay put.
    final cx = (scene.camera.focusX / cell.value).round();
    final cy = (scene.camera.focusY / cell.value).round();
    final lines = Float32List((half * 2 + 1) * 12);
    var n = 0;
    void line(double ax, double ay, double bx, double by) {
      for (final v in [ax, ay, 0.0, bx, by, 0.0]) {
        lines[n++] = v * cell.value;
      }
    }

    for (var i = -half; i <= half; i++) {
      line(cx + i + 0.0, cy - half + 0.0, cx + i + 0.0, cy + half + 0.0);
      line(cx - half + 0.0, cy + i + 0.0, cx + half + 0.0, cy + i + 0.0);
    }
    canvas.segments(canvas.world, lines, const ui.Color(0x386E7B8A), width: 1);
  }
}

class TfDisplay extends VizDisplay {
  TfDisplay() : super(VizDisplayKind.tf, name: 'TF');

  final length = VizNumberOption(
    'length',
    'Axis length',
    0.3,
    min: 0.05,
    max: 2,
    step: 0.05,
    unit: 'm',
  );
  final names = VizSwitchOption('names', 'Frame names', true);
  final links = VizSwitchOption('links', 'Links to parent', true);

  @override
  List<VizOption<Object>> get options => [length, names, links];

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final buffer = scene.tf.buffer;
    for (final frame in buffer.frames) {
      final pose = scene.tryPoseOf(frame);
      if (pose == null) continue;
      canvas.axes(pose, length: length.value);
      final at = pose.translation;
      if (links.value) {
        final parent = buffer.parentOf(frame);
        final to = parent == null ? null : scene.tryPoseOf(parent);
        if (to != null) {
          canvas.segments(
            canvas.world,
            Float32List.fromList([
              at.x, at.y, at.z, //
              to.translation.x, to.translation.y, to.translation.z,
            ]),
            const ui.Color(0x80E7C65A),
            width: 1,
          );
        }
      }
      if (names.value) canvas.label(at, frame);
    }
  }
}

class PointSet {
  PointSet(this.frame, this.stamp, this.xyz, this.bins, {DateTime? arrived})
      : arrived = arrived ?? DateTime.now();
  final String frame;
  final RosTime stamp;
  final Float32List xyz;
  final Uint8List? bins;
  final DateTime arrived;

  RosTransform? _pose;
  String? _poseIn;

  /// Where the sensor was when it measured these points. Kept once found, so
  /// accumulated clouds outlive the tf buffer.
  RosTransform poseIn(VizScene scene) {
    final fixed = scene.fixedFrame;
    if (_poseIn == fixed) return _pose!;
    // A zero stamp means "latest" to tf, which on looking back is the future.
    final measured = stamp.sinceEpoch == Duration.zero
        ? null
        : scene.tf.buffer.lookup(fixed, frame, time: stamp);
    if (measured == null) return scene.poseOf(frame);
    _poseIn = fixed;
    return _pose = measured;
  }
}

/// Shared by everything that arrives as a set of points.
abstract class PointsDisplay extends VizDisplay {
  PointsDisplay(super.kind, {required super.name});

  static const _maxPoints = 400000;

  final size = VizNumberOption(
    'size',
    'Point size',
    2.5,
    min: 1,
    max: 10,
    step: 0.5,
    unit: 'px',
  );
  final decay = VizNumberOption(
    'decay',
    'Keep for',
    0,
    min: 0,
    max: 60,
    step: 1,
    unit: 's',
  );
  final _clouds = <PointSet>[];

  @override
  Duration get memory => Duration(milliseconds: (decay.value * 1000).round());

  void push(PointSet cloud) {
    final clouds = _forgetting ? _base : _clouds;
    clouds.add(cloud);
    final oldest = cloud.arrived.subtract(memory);
    clouds.removeWhere((c) => c != cloud && c.arrived.isBefore(oldest));
    if (decay.value == 0) clouds.removeRange(0, clouds.length - 1);
    var total = clouds.fold(0, (sum, c) => sum + c.xyz.length ~/ 3);
    while (total > _maxPoints && clouds.length > 1) {
      total -= clouds.removeAt(0).xyz.length ~/ 3;
    }
  }

  /// Still lingering, from before the recorded history.
  final _base = <PointSet>[];
  bool _forgetting = false;

  @override
  void onForgotten(Map<String, Object?> json) {
    _forgetting = true;
    try {
      onMessage(json);
      // Placed now, while tf still reaches back that far.
      if (scene case final scene?) _base.last.poseIn(scene);
    } on TfException {
      // Placed when drawn, as any cloud whose moment tf does not know.
    } finally {
      _forgetting = false;
    }
  }

  @override
  void clear() {
    super.clear();
    _clouds
      ..clear()
      ..addAll(_base);
  }

  @override
  void forget() {
    _base.clear();
    super.forget();
  }

  void drawCloud(SceneCanvas canvas, RosTransform pose, PointSet cloud);

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    transformError = null;
    for (final cloud in _clouds) {
      try {
        drawCloud(canvas, cloud.poseIn(scene), cloud);
      } on TfException catch (e) {
        transformError = e.message;
      }
    }
  }
}

class CloudDisplay extends PointsDisplay {
  CloudDisplay() : super(VizDisplayKind.cloud, name: 'Point cloud');

  final colorBy = VizChoiceOption('colorBy', 'Colour by', 'height', {
    'height': 'Height',
    'intensity': 'Intensity',
    'flat': 'One colour',
  });
  final minZ = VizNumberOption(
    'minZ',
    'Lowest height',
    -0.1,
    min: -5,
    max: 5,
    unit: 'm',
  );
  final maxZ = VizNumberOption(
    'maxZ',
    'Highest height',
    2,
    min: -5,
    max: 10,
    unit: 'm',
  );
  final color = VizColorOption('color', 'Colour', 0xFF7CC4FF);

  /// Leaves out points at exactly (0, 0, 0), which some lidars pad with.
  final skipZero = VizSwitchOption('skipZero', 'Skip points at origin', true);

  @override
  List<VizOption<Object>> get options => [
        size,
        decay,
        skipZero,
        colorBy,
        minZ,
        maxZ,
        color,
      ];

  @override
  void onMessage(Map<String, Object?> json) {
    final cloud = PointCloud2.fromJson(json);
    final reader = cloud.reader();
    final byIntensity = colorBy.value == 'intensity' && reader.has('intensity');
    final kept = byIntensity ? <int>[] : null;
    final xyz = reader.xyz(skipZero: skipZero.value, kept: kept);
    final bins = kept == null ? null : _intensityBins(reader, kept);
    push(PointSet(
      cloud.header.frameId,
      cloud.header.stamp,
      xyz,
      bins,
      arrived: messageTime,
    ));
  }

  /// Spreads the [kept] points' own intensity range over the colours.
  static Uint8List _intensityBins(PointCloudReader reader, List<int> kept) {
    final values = Float32List(kept.length);
    var low = double.infinity, high = double.negativeInfinity;
    for (var i = 0; i < values.length; i++) {
      final v = values[i] = reader.readFloat('intensity', kept[i]);
      if (!v.isFinite) continue;
      low = math.min(low, v);
      high = math.max(high, v);
    }
    final scale = high > low ? (heightRamp.length - 1) / (high - low) : 0.0;
    final bins = Uint8List(values.length);
    for (var i = 0; i < bins.length; i++) {
      if (values[i].isFinite) bins[i] = ((values[i] - low) * scale).round();
    }
    return bins;
  }

  @override
  void drawCloud(SceneCanvas canvas, RosTransform pose, PointSet cloud) {
    final flat = colorBy.value == 'flat';
    canvas.points(
      pose,
      cloud.xyz,
      ramp: flat ? [ui.Color(color.value)] : heightRamp,
      bins: cloud.bins,
      minZ: minZ.value,
      maxZ: maxZ.value,
      pointSize: size.value,
    );
  }
}

class ScanDisplay extends PointsDisplay {
  ScanDisplay() : super(VizDisplayKind.scan, name: 'Laser scan');

  final color = VizColorOption('color', 'Colour', 0xFFFF6B6B);

  @override
  List<VizOption<Object>> get options => [size, decay, color];

  @override
  void onMessage(Map<String, Object?> json) {
    final scan = LaserScan.fromJson(json);
    final xyz = Float32List(scan.ranges.length * 3);
    var n = 0;
    for (var i = 0; i < scan.ranges.length; i++) {
      final r = scan.ranges[i];
      if (!r.isFinite || r < scan.rangeMin || r > scan.rangeMax) continue;
      final angle = scan.angleAt(i);
      xyz[n] = r * math.cos(angle);
      xyz[n + 1] = r * math.sin(angle);
      n += 3;
    }
    push(
      PointSet(
        scan.header.frameId,
        scan.header.stamp,
        Float32List.sublistView(xyz, 0, n),
        null,
        arrived: messageTime,
      ),
    );
  }

  @override
  void drawCloud(SceneCanvas canvas, RosTransform pose, PointSet cloud) =>
      canvas.points(
        pose,
        cloud.xyz,
        ramp: [ui.Color(color.value)],
        pointSize: size.value,
      );
}

class MapDisplay extends VizDisplay {
  MapDisplay() : super(VizDisplayKind.map, name: 'Map');

  final palette = VizChoiceOption('palette', 'Colours', GridPalette.map.name, {
    for (final p in GridPalette.values) p.name: p.label,
  });
  final opacity = VizNumberOption(
    'opacity',
    'Opacity',
    0.7,
    min: 0.1,
    max: 1,
    step: 0.05,
  );

  @override
  List<VizOption<Object>> get options => [palette, opacity];

  OccupancyGrid? _grid;
  var _blank = false;
  ui.Image? _image;
  OccupancyGrid? _imageGrid;

  /// The grid and settings the newest picture was asked for.
  (OccupancyGrid, String, double)? _asked;

  /// The newest grid received, whatever is shown, for patches to apply to.
  Map<String, Object?>? _whole;
  StreamSubscription<JsonMessage>? _updates;

  /// Whether patches arrive. Every whole grid then matters, because the next
  /// patch may count from the new one's corner, so none may be throttled away.
  bool _patches = false;

  @override
  double get bridgeRate => _patches ? 0 : maxRate;

  /// Also takes the patches Nav2 publishes beside a costmap it does not send
  /// whole. Neither throttled nor dropped: each one matters.
  @override
  void attach(VizScene scene) {
    super.attach(scene);
    if (!enabled || topic.isEmpty) return;
    _updates ??= scene.client
        .subscribeJson('${topic}_updates',
            type: 'map_msgs/msg/OccupancyGridUpdate')
        .listen((message) {
      if (!_patches) {
        _patches = true;
        if (maxRate > 0) {
          // The grid held may already be the wrong one; start from a new one.
          _whole = null;
          super.detach();
          super.attach(scene);
        }
      }
      final whole = _whole;
      final patched = whole == null ? null : patchGrid(whole, message.data);
      if (patched != null) receive(patched);
    });
  }

  @override
  void detach() {
    unawaited(_updates?.cancel());
    _updates = null;
    super.detach();
  }

  @override
  void receive(Map<String, Object?> body) {
    _whole = body;
    super.receive(body);
  }

  @override
  void forget() {
    _whole = null;
    _patches = false;
    super.forget();
  }

  @override
  void clear() {
    super.clear();
    _grid = _imageGrid = _asked = null;
    _image?.dispose();
    _image = null;
  }

  @override
  void onMessage(Map<String, Object?> json) {
    final grid = OccupancyGrid.fromJson(json);
    if (grid.info.width <= 0 || grid.info.height <= 0) {
      throw const FormatException('the grid is empty');
    }
    if (grid.data.length < grid.info.width * grid.info.height) {
      throw FormatException(
        'the grid has ${grid.data.length} of '
        '${grid.info.width * grid.info.height} cells',
      );
    }
    _grid = grid;
    _blank = !grid.data.any((v) => v > 0);
  }

  @override
  VizStatus get status {
    final status = super.status;
    return status.level == VizLevel.ok && _blank
        ? (
            level: VizLevel.warn,
            text: 'Received, but no cell is occupied or has a cost',
          )
        : status;
  }

  void _refreshImage(VizScene scene) {
    final grid = _grid;
    if (grid == null) return;
    final wanted = (grid, palette.value, opacity.value);
    if (_asked == wanted) return;
    _asked = wanted;
    gridImage(
      grid,
      GridPalette.values.byName(palette.value),
      opacity.value,
    ).then((image) {
      if (_asked != wanted) {
        image.dispose();
        return;
      }
      _image?.dispose();
      _image = image;
      _imageGrid = grid;
      scene.repaint();
    });
  }

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    _refreshImage(scene);
    final image = _image, grid = _imageGrid;
    if (image == null || grid == null) return;
    final frame = resolve(scene, grid.header.frameId);
    if (frame == null) return;
    final info = grid.info;
    canvas.floorImage(
      frame.compose(transformOf(info.origin)),
      image,
      info.width * info.resolution,
      info.height * info.resolution,
    );
  }
}

/// An `OccupancyGrid` message with a `map_msgs/OccupancyGridUpdate` applied, or
/// `null` if the update does not fit it.
@visibleForTesting
Map<String, Object?>? patchGrid(
  Map<String, Object?> grid,
  Map<String, Object?> update,
) {
  Duration stampOf(Map<String, Object?> message) =>
      Field.asMessage(message['header'], Header.fromJson).stamp.sinceEpoch;
  final stamp = stampOf(update);
  // From before the grid, which already has it.
  if (stamp > Duration.zero && stamp < stampOf(grid)) return null;
  final info = Field.asMessage(grid['info'], MapMetaData.fromJson);
  final cells = Field.asInt8List(grid['data']);
  final patch = Field.asInt8List(update['data']);
  final x = Field.intAt(update, 'x'), y = Field.intAt(update, 'y');
  final w = Field.intAt(update, 'width'), h = Field.intAt(update, 'height');
  if (x < 0 ||
      y < 0 ||
      w <= 0 ||
      h <= 0 ||
      x + w > info.width ||
      y + h > info.height ||
      patch.length < w * h ||
      cells.length < info.width * info.height) {
    return null;
  }
  final data = Int8List.fromList(cells);
  for (var row = 0; row < h; row++) {
    final at = (y + row) * info.width + x;
    data.setRange(at, at + w, patch, row * w);
  }
  return {...grid, 'header': update['header'], 'data': data};
}

class PathDisplay extends VizDisplay {
  PathDisplay() : super(VizDisplayKind.path, name: 'Path');

  final color = VizColorOption('color', 'Colour', 0xFF4ADE80);
  final width = VizNumberOption(
    'width',
    'Line width',
    3,
    min: 1,
    max: 10,
    step: 0.5,
    unit: 'px',
  );

  @override
  List<VizOption<Object>> get options => [color, width];

  String _frame = '';
  Float32List _xyz = Float32List(0);

  @override
  void clear() {
    super.clear();
    _xyz = Float32List(0);
  }

  @override
  void onMessage(Map<String, Object?> json) {
    final path = RosPath.fromJson(json);
    _frame = path.header.frameId;
    _xyz = Float32List(path.poses.length * 3);
    for (final (i, p) in path.poses.indexed) {
      final at = p.pose.position;
      _xyz[i * 3] = at.x;
      _xyz[i * 3 + 1] = at.y;
      _xyz[i * 3 + 2] = at.z;
    }
  }

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    if (_xyz.isEmpty) return;
    final frame = resolve(scene, _frame);
    if (frame == null) return;
    canvas.polyline(
      canvas.world.compose(frame),
      _xyz,
      ui.Color(color.value),
      width: width.value,
    );
    final end = _xyz.length - 3;
    final goal = frame.transformPoint(
      Point(x: _xyz[end], y: _xyz[end + 1], z: _xyz[end + 2]),
    );
    final at = canvas.world.project(goal.x, goal.y, goal.z);
    if (at != null) {
      canvas.canvas.drawCircle(
        at,
        width.value + 3,
        ui.Paint()..color = ui.Color(color.value),
      );
    }
  }
}

class PoseDisplay extends VizDisplay {
  PoseDisplay() : super(VizDisplayKind.pose, name: 'Pose');

  final color = VizColorOption('color', 'Colour', 0xFFE879F9);
  final length = VizNumberOption(
    'length',
    'Arrow length',
    0.6,
    min: 0.1,
    max: 3,
    unit: 'm',
  );
  final trail = VizNumberOption(
    'trail',
    'Trail',
    0,
    min: 0,
    max: 100,
    step: 5,
    unit: 'm',
  );

  @override
  List<VizOption<Object>> get options => [color, length, trail];

  String _frame = '';
  Pose? _pose;
  final _trail = <Point>[];

  /// A trail is measured in metres, so any message may be part of it.
  @override
  Duration get memory =>
      trail.value > 0 ? const Duration(days: 1) : Duration.zero;

  /// The trail from before the recorded history, and its frame.
  final _baseTrail = <Point>[];
  String _baseFrame = '';

  @override
  void clear() {
    super.clear();
    _pose = null;
    _frame = _baseFrame;
    _trail
      ..clear()
      ..addAll(_baseTrail);
  }

  @override
  void forget() {
    _baseTrail.clear();
    _baseFrame = '';
    super.forget();
  }

  @override
  void onForgotten(Map<String, Object?> json) {
    final (header, pose) = _decode(json);
    if (header.frameId != _baseFrame) _baseTrail.clear();
    _baseFrame = header.frameId;
    _extend(_baseTrail, pose.position);
  }

  @override
  void onMessage(Map<String, Object?> json) {
    final (header, pose) = _decode(json);
    if (header.frameId != _frame) _trail.clear();
    _frame = header.frameId;
    _pose = pose;
    _extend(_trail, pose.position);
  }

  void _extend(List<Point> points, Point at) {
    const spacing = 0.05;
    if (points.isEmpty || points.last.distanceTo(at) > spacing) points.add(at);
    final keep = (trail.value / spacing).round();
    if (points.length > keep) points.removeRange(0, points.length - keep);
  }

  (Header, Pose) _decode(Map<String, Object?> json) => switch (type) {
        'nav_msgs/msg/Odometry' => _of(Odometry.fromJson(json)),
        'geometry_msgs/msg/PoseWithCovarianceStamped' => _ofCovariance(json),
        _ => _ofStamped(PoseStamped.fromJson(json)),
      };

  static (Header, Pose) _of(Odometry m) => (m.header, m.pose);
  static (Header, Pose) _ofStamped(PoseStamped m) => (m.header, m.pose);
  // The covariance is not drawn, so only the pose inside is decoded.
  static (Header, Pose) _ofCovariance(Map<String, Object?> json) => (
        Field.asMessage(json['header'], Header.fromJson),
        Field.asMessage(
          Field.asMessage(json['pose'], (j) => j)['pose'],
          Pose.fromJson,
        ),
      );

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final pose = _pose;
    if (pose == null) return;
    final frame = resolve(scene, _frame);
    if (frame == null) return;
    final c = ui.Color(color.value);
    canvas.polyline(canvas.world.compose(frame), packPoints(_trail), c);
    canvas.arrow(frame.compose(transformOf(pose)), c, length: length.value);
  }
}

class PoseArrayDisplay extends VizDisplay {
  PoseArrayDisplay() : super(VizDisplayKind.poseArray, name: 'Pose array');

  final color = VizColorOption('color', 'Colour', 0xFFF472B6);
  final length = VizNumberOption(
    'length',
    'Arrow length',
    0.2,
    min: 0.05,
    max: 2,
    step: 0.05,
    unit: 'm',
  );

  @override
  List<VizOption<Object>> get options => [color, length];

  (String, List<Pose>)? _array;

  @override
  void clear() {
    super.clear();
    _array = null;
  }

  @override
  void onMessage(Map<String, Object?> json) => _array = (
        Field.asMessage(json['header'], Header.fromJson).frameId,
        Field.asList(json['poses'], Pose.fromJson),
      );

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final array = _array;
    if (array == null) return;
    final frame = resolve(scene, array.$1);
    if (frame == null) return;
    for (final pose in array.$2) {
      canvas.arrow(
        frame.compose(transformOf(pose)),
        ui.Color(color.value),
        length: length.value,
        width: 1,
      );
    }
  }
}

class PolygonDisplay extends VizDisplay {
  PolygonDisplay() : super(VizDisplayKind.polygon, name: 'Polygon');

  final color = VizColorOption('color', 'Colour', 0xFF38BDF8);

  @override
  List<VizOption<Object>> get options => [color];

  (String, List<Point>)? _polygon;

  @override
  void clear() {
    super.clear();
    _polygon = null;
  }

  @override
  void onMessage(Map<String, Object?> json) => _polygon = (
        Field.asMessage(json['header'], Header.fromJson).frameId,
        // Point32, but the same fields as Point.
        Field.asList(
          Field.asMessage(json['polygon'], (j) => j)['points'],
          Point.fromJson,
        ),
      );

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final polygon = _polygon;
    if (polygon == null) return;
    final frame = resolve(scene, polygon.$1);
    if (frame == null) return;
    canvas.polyline(
      canvas.world.compose(frame),
      packPoints(polygon.$2),
      ui.Color(color.value),
      closed: true,
    );
  }
}

Float32List packPoints(List<Point> points) {
  final out = Float32List(points.length * 3);
  for (var i = 0; i < points.length; i++) {
    out[i * 3] = points[i].x;
    out[i * 3 + 1] = points[i].y;
    out[i * 3 + 2] = points[i].z;
  }
  return out;
}

/// Draws a robot from its base pose and joint states; see
/// [VizDisplayKind.robotModel].
typedef VizBoxModel = List<SceneBox> Function(
    RosTransform base, JointState? joints);

/// A robot model whose shape the app supplies as boxes.
class VizBoxModelDisplay extends VizDisplay {
  VizBoxModelDisplay(super.kind, this.model) : super(name: kind.label);

  final VizBoxModel model;
  JointState? _joints;

  @override
  void clear() {
    super.clear();
    _joints = null;
  }

  @override
  void onMessage(Map<String, Object?> json) =>
      _joints = JointState.fromJson(json);

  @override
  void draw(SceneCanvas canvas, VizScene scene) {
    final base = resolve(scene, scene.baseFrame);
    if (base == null) return;
    canvas.boxes(model(base, _joints));
  }

  @override
  VizStatus get status {
    final status = super.status;
    // Without joint states the model can still be drawn, in a rest pose.
    return status.level == VizLevel.waiting && topic.isNotEmpty
        ? (level: VizLevel.ok, text: 'No joint states on $topic: rest pose')
        : status;
  }
}
