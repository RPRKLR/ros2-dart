# ROS 2 for Dart & Flutter

A type-safe ROS 2 client and widget toolkit, talking to robots through
[`rosbridge_suite`](https://github.com/RobotWebTools/rosbridge_suite) over a
single WebSocket. No ROS installation on the client, so it runs on Android,
iOS, Linux, macOS, Windows and the web. Works with ROS 2 Humble, Jazzy and
Lyrical.

| Package | What it is |
|---|---|
| [`packages/ros2_client`](packages/ros2_client) | Pure-Dart client: topics, services, actions, parameters, introspection |
| [`packages/ros2_flutter`](packages/ros2_flutter) | Flutter widgets: an RViz-like 3D view, map with a goal picker, camera, lidar, diagnostics, teleop, topic echo, tf tree, logs |
| [`packages/ros2_msgs_common`](packages/ros2_msgs_common) | Pre-generated classes for nav2, control, tf2, markers and friends, per distro |

<p align="center">
  <img src="packages/ros2_flutter/doc/images/laser_scan.gif" width="380"
       alt="A LaserScan plotted top-down as the robot moves through a room">
  &nbsp;&nbsp;
  <img src="packages/ros2_flutter/doc/images/teleop.gif" width="240"
       alt="The teleop joystick publishing Twist messages while held">
</p>

**[Installation](doc/installation.md) · [Tutorial](doc/tutorial.md) ·
[Reverse proxy](doc/reverse_proxy.md) · [Fast bridge](doc/fast_bridge.md) · [Roadmap](docs/ROADMAP.md)**

Repo: <https://github.com/RPRKLR/ros2-dart>

## Quick start

On the robot:

```bash
sudo apt install ros-${ROS_DISTRO}-rosbridge-suite
ros2 launch rosbridge_server rosbridge_websocket_launch.xml
```

Console client:

```bash
cd packages/ros2_client
dart pub get
dart run example/ros2_client_example.dart ws://<robot-ip>:9090
```

Flutter control panel, with Drive, Navigate (Nav2 goals on the map), Health,
3D and Inspect tabs:

```bash
cd packages/ros2_flutter/example
flutter run
```

## Tests

```bash
cd packages/ros2_client           && dart test     # 368 tests, incl. 8 end-to-end
cd packages/ros2_flutter          && flutter test  # 120 widget tests
cd packages/ros2_flutter/example  && flutter test  # 9 tests of the example app
cd packages/ros2_msgs_common      && dart test     # 29 registration and distro tests
```

The end-to-end tests spawn a local Tornado server speaking the rosbridge
protocol, so they need no ROS install. They skip themselves if `python3` or
`tornado` is unavailable.

A fake bridge agrees with whatever the client sends, and every serious bug
this project has had passed against one. So the `example/real_*_check.dart`
programs, and a browser test, run against a real `rosbridge_suite` with the
ROS fixtures in `packages/ros2_client/tool/robot_fixtures/`; for 0.6.0,
rosbridge 2.7.1 on Jazzy and 4.2.1 on Lyrical. See each package's README.
