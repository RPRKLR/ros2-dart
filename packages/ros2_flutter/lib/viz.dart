/// An RViz-like 3D view for Flutter, on `ros2_client`.
///
/// A [VizScene] holds the displays: point clouds, laser scans, maps and
/// costmaps, paths, poses, polygons, markers and tf. [RosVizView] draws it
/// in an orbit camera with a displays panel beside it:
///
/// ```dart
/// final scene = VizScene(client);
///
/// RosVizView(scene: scene)
/// ```
///
/// Each display subscribes only while shown, with the QoS the bridge infers
/// from the publishers, and says in its status what it receives or why it
/// receives nothing. An app adds its own kinds of display, such as its robot
/// drawn from joint states with [VizDisplayKind.robotModel], and saves the
/// set-up with [VizScene.toJson] and [VizScene.restore].
library;

export 'src/viz/camera.dart' show OrbitCamera, VizProjection;
export 'src/viz/display.dart'
    show
        VizChoiceOption,
        VizColorOption,
        VizDisplay,
        VizDisplayKind,
        VizLevel,
        VizNumberOption,
        VizOption,
        VizRecord,
        VizStatus,
        VizSwitchOption;
export 'src/viz/displays.dart'
    show
        CloudDisplay,
        GridDisplay,
        MapDisplay,
        PathDisplay,
        PointSet,
        PointsDisplay,
        PolygonDisplay,
        PoseArrayDisplay,
        PoseDisplay,
        ScanDisplay,
        TfDisplay,
        VizBoxModel,
        VizBoxModelDisplay,
        defaultVizDisplays,
        packPoints,
        transformOf;
export 'src/viz/displays_panel.dart' show RosDisplaysPanel;
export 'src/viz/grid_image.dart' show GridPalette, gridImage, gridPixels;
export 'src/viz/marker_display.dart' show MarkerDisplay, VizMarker;
export 'src/viz/scene.dart' show VizScene;
export 'src/viz/scene_canvas.dart'
    show SceneBox, SceneCanvas, axisX, axisY, axisZ, heightRamp;
export 'src/viz/viz_view.dart' show RosVizView;
