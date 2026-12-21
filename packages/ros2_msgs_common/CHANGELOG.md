# Changelog

## 0.6.0 (unreleased)

Requires `ros2_client` 0.6.0. The messages are unchanged.

## 0.5.0

Requires `ros2_client` 0.5.0.

* **`rcl_interfaces` and `map_msgs`** in every distro: `/rosout`'s `Log`,
  `ParameterEvent` and the parameter services, and
  `map_msgs/OccupancyGridUpdate`, which Nav2 publishes on
  `*/costmap_updates` unless it sends whole costmaps. 260 messages for
  Humble, 328 for Jazzy, 369 for Lyrical.
* Every codec of a type holding a `byte` field, such as `DiagnosticArray` and
  `ParameterEvent`, is registered with `cborSafe: false`, so `ros2_client`
  subscribes to it in JSON: rosbridge 2.7.1 and 4.2.1 drop it in CBOR.
* Jazzy's set picks up `control_msgs/JointCommand`, and Lyrical's two new
  `control_msgs` constants, from their current packages.
* `tool/regenerate_in_docker.sh` also works with Podman.

## 0.4.0

Requires `ros2_client` 0.4.0.

**Lyrical.** A third set, under `package:ros2_msgs_common/lyrical/...` and
registered with `registerLyricalMessages()`: 324 messages, against Jazzy's
282, adding `nav_msgs`' services and trajectory types, Nav2's route,
exclusion-zone and shape services, and `control_msgs`' hardware status and
wrench trajectories. It is not a superset of Jazzy, and it differs on the
wire, so use the set your robot runs:

* Every Nav2 costmap-clearing service (`ClearEntireCostmap`,
  `ClearCostmapAroundRobot` and the rest) takes a `plugins` list where Jazzy's
  took nothing, and answers `success` instead of an empty response. A Jazzy
  request is refused by a Lyrical bridge.
* `lifecycle_msgs/TransitionEvent` renamed `timestamp` to `stamp`.
* `control_msgs/PidState` dropped its error and term fields for gains, and
  `nav2_msgs/FollowPath` feedback is now a `TrackingFeedback`.
* `geometry_msgs/Pose2D`, `nav2_msgs/GetCost` and `nav2_msgs/MissedWaypoint`
  are gone.

`NavigateToPose`'s goal and result are the same as Jazzy's, so navigating
needs no change; its feedback adds two tracking errors.

## 0.3.0

Requires `ros2_client` 0.3.0: the regenerated code uses its new `uint64`
encoders.

**Jazzy.** Every library now exists once per distro, under
`package:ros2_msgs_common/humble/...` and `package:ros2_msgs_common/jazzy/...`,
registered with `registerHumbleMessages()` or `registerJazzyMessages()`. Use
the one your robot runs: the distros disagree on the wire, and rosbridge
refuses a published field its distro does not define. The Jazzy set is 282
messages against Humble's 221, adds `geographic_msgs`, and gives navigation
results the `error_code` and `error_msg` Humble's lack.

The imports without a distro and `registerCommonMessages()` are Humble, as
before.

**Fixed**, by regenerating with `ros2_client` 0.3.0's emitter:

* `std_msgs/ByteMultiArray` could not be published: its `byte[]` went out as
  base64, which rosbridge accepts only for `uint8[]` and `char[]`.
* `uint64` fields at or above 2^63 keep their full range in both directions.
* A missing fixed-size array, such as a nested `UUID` or a covariance,
  decodes at its declared length instead of empty, which rosbridge refused
  to publish.

`tool/regenerate_in_docker.sh <distro>` regenerates from the official ROS
image, for a distro that is not installed locally.

## 0.2.0

Requires `ros2_client` 0.2.0: the regenerated code uses the key-aware field
decoders added there, so absent fields take the defaults their definitions
declare.

Regenerated with the fixed emitter. Fixed-size arrays now default to their
declared length — `float64[36] covariance` was `Float64List(0)`, and rosbridge
asserts the exact length and drops the publish, so every partly-filled message
containing one failed. `UUID.uuid` was zero-length rather than 16 bytes, which
every action goal uses.


## 0.1.0

Initial release.

- 221 pre-generated messages, plus their services and actions, for the ROS 2
  interface packages a robot UI usually needs: `nav2_msgs`, `control_msgs`,
  `visualization_msgs`, `lifecycle_msgs`, `diagnostic_msgs`, `tf2_msgs`,
  `action_msgs`, `shape_msgs`, `trajectory_msgs` and
  `unique_identifier_msgs`
- Complements `ros2_client` rather than duplicating it: the core types it
  already bundles — `Twist`, `Pose`, `LaserScan`, `RosImage`, `Header`,
  `OccupancyGrid` — are not re-emitted here, so neither shadows the other in
  the codec registry
- The bundled `geometry_msgs` and `std_msgs` libraries carry only the types the
  client does not provide: `Wrench`, `Polygon`, `Accel`, the
  covariance-stamped variants, the `MultiArray` family
- One library per ROS package, because ROS reuses type names across packages
  and a single barrel cannot export two `SpeedLimit` classes
- `tool/regenerate.sh` rebuilds the whole set from a sourced ROS install,
  byte-identically, with `AMENT_PREFIX_PATH` pinned to the distro so a
  workspace overlay cannot leak a private fork into a published package

Generated from ROS 2 Humble.
