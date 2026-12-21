# Roadmap

## Where this sits

The Dart/Flutter ROS ecosystem is effectively abandoned. As of September 2026,
every ROS package on pub.dev is either unmaintained or ROS 1 only:

| Package | Last release | Likes | State |
|---|---|---|---|
| `roslibdart` | ~4 years ago | 11 | ROS 1-era API, `Map<String, dynamic>` everywhere |
| `rosbridge` | ~17 months ago | 0 | Fork of the above |
| `roslibdart_new` | ~13 months ago | 1 | Dependency bump fork |
| `dartros` | ~2 years ago | — | Native TCPROS, **ROS 1 only**, author stepped away |
| `rosbridge_dart_client` | ~3 months ago | 0 | Subscribe-only |
| `nav2_safety_layer` | ~19 days ago | 0 | Narrow, single-purpose |

Nothing published offers typed messages, ROS 2 actions, QoS control, or
resilience. That is the opening this project targets — the gap is real and
nobody currently holds it.

## Next release: 0.6.0

**Theme: trust what you see.** An app could say "connected" while showing the
robot where it was seconds ago, and a moment once passed was gone. Client
features checked on rosbridge 2.7.1 (Jazzy) and 4.2.1 (Lyrical), rewind on a
recorded robot.

- [x] **Rewind in the 3D view**: the last 30 s of every display and of tf,
      bounded in memory, with a timeline.
- [x] **Link health**: `LinkMonitor`, `RosLinkStatus`.
- [x] **A fast bridge script**, `tool/fast_rosbridge.py`: on an 8 Mbit/s link
      the robot's position stays 0.25 s old where stock rosbridge is 14 s
      behind after 20 s. Worth offering to `rosbridge_suite`.
- [x] `RosLivePlot`, `RosParametersView`, `nodeParameters`.
- [x] `pauseWhenHidden`; costmap patches; filler points left out; rates
      labelled uncompressed; look from the theme; version mismatch named as
      a cause of silence; latched history documented, with `subscribedAt`.

Later: finding bridges on the network, once there is a standard way to agree
on (mDNS), and robot models from `/robot_description`, which need meshes and
depth sorting.

## 0.5.0

**Theme: what a debugging app needs.** Drawn from building a read-only,
RViz-like debugger on 0.4.0: every item is something it had to work around.
Every client change was checked against rosbridge 2.7.1 (Jazzy, in a
container) and 4.2.1 (Lyrical), each with a control showing the failure it
prevents.

### Client (`ros2_client`)

- [x] **`QosProfile.auto`**: no `qos` sent, the bridge matches the
      publishers. Default for `subscribeJson`. Limit measured and
      documented: the bridge decides on its first subscription to a topic.
- [x] **JSON for types CBOR cannot carry**: `MessageCodec.cborSafe`, set by
      the generator for any type holding a `byte`, transitively.
- [x] **`statsFor` / `watchStats`**: rate, bandwidth, drops, decode errors.
- [x] **`diagnoseTopic`**: no topic, no publisher, type mismatch, or silent.
- [x] **`readOnly: true`**, with a `rosapi` idle probe instead of a publish.
- [x] **TF**: `lookupWithFallback` and `frameInfo`.

### Messages (`ros2_msgs_common`)

- [x] `rcl_interfaces` and `map_msgs` in every distro; CBOR-unsafe codecs
      marked. `regenerate_in_docker.sh` works with Podman.

### Widgets (`ros2_flutter`)

- [x] **A 3D view**, `package:ros2_flutter/viz.dart`: grid, tf, clouds,
      scans, maps and costmaps, paths, poses, polygons, markers, an
      app-supplied robot model, a displays panel. Displays use `auto`, show
      rate and bandwidth, and explain silence.
- [x] `RosMessageView`, `RosTfTreeView`, `RosLogView`, `RosTopicPicker`.
- [x] `RosConnection` defaults to CBOR, as the client does.

### Found

- [x] **The 0.4.0 "slow images" were Fast DDS**, not rosbridge: best-effort
      large messages get nothing through the bridge on Fast DDS, all of them
      on Cyclone DDS, and `FASTDDS_BUILTIN_TRANSPORTS=LARGE_DATA` fixes it.
- [ ] **`byte[]` cannot be received in either encoding** on 2.7.1 and 4.2.1.
      Worth reporting upstream with the `byte` CBOR bug.
- [ ] **The 3D view has no depth buffer**, draws marker meshes not at all,
      and spheres and cylinders as boxes. A URDF model from
      `/robot_description` is still to come.

### Not in 0.5.0: Foxglove

Dropped from the 0.5 slot. A debugging app over Wi-Fi is limited by
bandwidth, not decoding, and CDR is about the size of CBOR, so the heavy
topics would cost the same.

## 0.4.0

**Theme: finish navigating from the app.** What 0.3.0 left: placing a goal
on the map, the diagnostics panel, and a browser making a service call and
sending a goal. Then, because this machine moved to ROS 2 Lyrical and
rosbridge 4.2.1, a Lyrical message set and a re-check of everything against a
bridge two major versions newer.

### Widgets (`ros2_flutter`)

- [x] **Goal picker on the map**: `RosMapView(onGoal:, goal:)`. Long press
      to place, drag to aim; the pose is in the map frame, stamped zero. It
      sends nothing itself, so `ros2_flutter` still depends on `ros2_client`
      alone. Tested on a panned map, which a test proves would fail with
      screen coordinates.
- [x] **Diagnostics panel**: `RosDiagnosticsPanel<T>` with a plain
      `RosDiagnosticEntry` model, decided 2026-11-25; the app adapts
      `DiagnosticArray`. Merges per-node reports, marks silent components
      stale, and subscribes in JSON because rosbridge 4.2.1 drops it in CBOR.
- [x] **The example's Navigate and Health tabs.** `NavigateToPose` from the
      map, with progress, cancel, Nav2's reason for an abort and a costmap
      reset; checked against a real Nav2 with
      `ros2_msgs_common/example/real_nav_check.dart`, 9/9.

### Messages (`ros2_msgs_common`)

- [x] **Lyrical**, 324 messages under `lyrical/`. It differs from Jazzy on
      the wire (costmap services, `TransitionEvent`, `PidState`), confirmed
      against a Lyrical bridge refusing a Jazzy request.

### Verification

- [x] **A browser makes service calls and sends action goals** against a
      real bridge, under dart2js and dart2wasm:
      `ros2_client/test/browser/real_bridge_browser_test.dart`. Both web
      builds of the example, with every Lyrical class, compile. Topics were
      done 2026-09-23.
- [x] **rosbridge 4.2.1 on Lyrical**: bridge 18/18, connection 6/6, link 7/7,
      tf, map, clock jump. The checks had to learn that the demo types moved
      (`turtlesim_msgs`, `example_interfaces/String`).
- [x] **Generating against custom interfaces**, from a throwaway package
      exercising bounds, `byte`/`char`, defaults, Dart keywords and a message
      named `Object`. Offline output compiles and round-trips exactly through
      the bridge and native ROS. It found two online bugs, both fixed:
      declared defaults dropped (and turned into bogus constants on Jazzy+),
      and in-use generation dying on every node's `get_type_description`.

### Docs

- [x] **Reverse proxy guide**, `doc/reverse_proxy.md`. The nginx setup was
      run end to end against rosbridge 4.2.1: the bridge check passes 18/18
      through it, bad tokens are refused, TLS works, Chrome connects with a
      query or subprotocol token, and the read timeout is shown to matter.
      Running it caught a `proxy_pass` that forwarded `/ros` and got a 404.
      Caddy's is written but not run.
- [x] READMEs, installation and tutorial brought up to date, and the
      published READMEs' links made absolute so they work on pub.dev.

### Found, not fixed: rosbridge 4.2.1

None fixable from the client; worth reporting upstream.

- [ ] **CBOR drops messages with a `byte` field** (`'bytes' object has no
      attribute 'get_fields_and_field_types'`). The client could fall back to
      JSON for such types automatically; for now it is documented, and the
      diagnostics panel asks for JSON.
- [ ] **Bounded strings and `wstring`s cannot pass through**, either way.
- [ ] **Images are slow or absent**: 640x480 `rgb8` arrives seconds late or
      not at all while plain ROS gets it at 10 Hz and a 320 KB point cloud
      streams at 10 Hz. Cause unknown. `real_sensor_check.dart`'s image checks
      fail here, so camera views are unverified on 4.2.1.
- [ ] **A browser cannot offer a subprotocol to a bare rosbridge**: the bridge
      selects none and the browser refuses the connection. The docs said
      otherwise until 0.4.0; they now recommend the query string.

## 0.3.0

The `vX.Y` headings below are feature groups, not package versions: 0.2.0
shipped transforms, backpressure and TLS from three of them. 0.3.0 is scoped
here instead.

**Theme: a robot you can navigate from the app.** The widgets nobody else
offers, built on the TF support that already works, plus the checks that stand
between "compiles" and "runs".

Shipped as the map view, Jazzy support and the fixes from a three-way audit
(client core, widgets, and tf/codegen/messages), 25 bugs in all, each with a
regression test that fails without its fix. The rest of the theme moved to
0.4.0 rather than hold those back.

### Widgets (`ros2_flutter`)

- [x] **`RosMapView`**: `nav_msgs/OccupancyGrid` (already bundled) rendered
      once per map update into a cached image, never per frame; pan and zoom;
      the robot's pose overlaid from TF (`map -> base_link`). The map arrives
      over `transient_local`, so a late-opened view still gets it.
      `example/real_map_check.dart` with `tool/robot_fixtures/map_pub.py`
      confirms that against rosbridge 2.0.8: a map published before the
      client connected arrives in CBOR and JSON with every cell intact, a
      2048×2048 map arrives whole, and a volatile subscriber gets nothing.
### Verification

- [x] **A jumping `/clock`**: sim time reset under a running `TfListener`, as
      happens on every Gazebo restart. It froze: each post-restart sample was
      trimmed on arrival and lookups answered the pre-restart pose forever.
      A jump back now re-baselines after ten samples, as a jump forward
      already did (200 ms at 50 Hz). `example/real_clock_jump_check.dart`
      with `tool/robot_fixtures/sim_clock_pub.py` passes against rosbridge
      2.0.8 and fails with the fix reverted.
- [x] **The example runs with `flutter run`** from a fresh clone. The
      platform directories are committed; `flutter pub get` and
      `flutter analyze` are clean, and `flutter run -d chrome` works as above.
      Linux desktop was not built here: this machine lacks `clang++` and
      GTK headers, which `flutter doctor` names.

### Jazzy ✅

- [x] **The client needs no changes.** Against rosbridge 2.7.1 in a
      `ros:jazzy` container, every real check passes: bridge 18/18,
      connection 6/6, tf, and large messages. `probeBridge()` reports Jazzy
      with actions.
- [x] **`ros2_msgs_common` could not serve both, so it now ships both.** Jazzy
      regenerates to 282 messages against Humble's 221, and the differences
      reach the wire: navigation results gained `error_code`/`error_msg`,
      `FollowWaypoints.missed_waypoints` went from `int32[]` to
      `MissedWaypoint[]`, and `JointTrajectoryControllerState` lost
      `desired`/`actual`. rosbridge refuses a published field its distro does
      not define, confirmed in both directions by
      `example/real_distro_check.dart`. Libraries now live under `humble/` and
      `jazzy/`; the unprefixed paths stay Humble.
      `tool/regenerate_in_docker.sh` regenerates either distro from the
      official image, and reproduces the local Humble output byte for byte.

Found along the way, all fixed and verified on both distros:

- **An aborted goal lost its result.** Nav2 on Jazzy says why a navigation
  failed only in the aborted goal's result, and the client discarded it. Now
  `ActionFailedException.result`. This matters directly for the goal picker.
- **Mismatched definitions decoded as plausible zeros.** A Humble class read
  Jazzy's missed-waypoint messages as indices of `0`. The scalar decoders now
  throw on a message or list.
- **The documented `params_glob:="[*]"` stopped the launch** on both distros,
  and current rosbridge needs no glob to list parameters.

### Out of scope

Foxglove transport (needs re-justifying, see v0.5), URDF view, deflate.

## Design decisions already locked in

**rosbridge over native DDS.** A pure-Dart DDS/RTPS stack is 6–12 months of
work and still fails on the requirement that matters most for apps: DDS
multicast discovery does not survive Wi-Fi roaming, cellular networks, or
browsers. rosbridge is one WebSocket, works everywhere Flutter runs, and needs
no ROS install on the client. Native DDS is a post-1.0 question, not a v1 one.

**A transport interface from day one.** All rosbridge semantics sit above
`RosTransport`, so adding the Foxglove WebSocket protocol later is additive,
not a rewrite. Foxglove is genuinely faster (C++ server, binary schemas) and
is where the ecosystem's momentum is.

**CBOR fast path.** rosbridge's JSON encoding is ~10x less efficient for
binary payloads, and roslibjs profiling shows base64 decode dominating point
cloud rendering. `Compression.cbor` uses RFC 8746 typed arrays, which decode
straight to `Uint8List`/`Float32List` with no per-element copy. This is the
single biggest performance lever and it is already wired in.

**`Ros`-prefixed names for Flutter collisions.** `Image`, `Path`, `Transform`
and `ConnectionState` are all exported by `package:flutter/material.dart`.
Shipping messages under those names would force `hide` clauses on every user.
They are `RosImage`, `RosPath`, `RosTransform`, `RosConnectionState`.

---

## v0.1 — Foundation ✅ *shipped in this repo*

- Connection lifecycle with exponential backoff, jitter, and a stability window
- Typed topics: `subscribe<T>()` / `advertise<T>()` with a codec registry
- Services, ROS 2 actions (goal → feedback → result → cancel), parameters
- Full QoS profiles including the `sensorData` preset
- JSON + CBOR wire codecs, fragment reassembly, base64 `uint8[]` handling
- `rosapi` introspection: topics, nodes, services, action servers, params
- `std_msgs`, `geometry_msgs`, `sensor_msgs`, `nav_msgs` core types
- Flutter widgets: `RosConnection`, `RosTopicBuilder`, camera views,
  laser scan plot, teleop joystick and D-pad
- 30 unit tests + 8 integration tests against a real WebSocket server

## v0.2 — Code generation ✅ *shipped*

`dart run ros2_client:generate -o lib/msgs <packages...>` parses `.msg`
definitions and emits Dart classes. Verified on **136 messages across 12 real
ROS packages**, all compiling clean, with generated types decoding live data
from turtlesim and round-tripping exactly.

Handles bounded/fixed/unbounded arrays, bounded strings, constants, nested and
cross-package types, doc comments, and transitive dependency resolution.

Bugs the 136-message run caught that a small sample would not have:

  * `bool[]` has no typed-data equivalent and was being generated as an array
    of nested messages;
  * a message with no fields emitted `const Empty({})`, which is a syntax error;
  * `visualization_msgs/Marker` has `int32 POINTS=8` *and* `Point[] points`,
    which collapse to one Dart identifier;
  * generated libraries importing the client barrel made their own
    `sensor_msgs/Image` ambiguous with the bundled one — they now import a
    minimal `codegen_support.dart` that exports no message classes.

Still to do here: `.srv` and `.action` emission (the parser already handles
both), and pre-generated `ros2_msgs_common` so most users never run the tool.

## v0.2.1 — Online generation ✅ *shipped*

`--from-robot ws://host:9090` generates from the robot's own `rosapi` node, so
neither a ROS install nor a source tree is needed on the development machine.
With no packages named it generates exactly the interfaces the robot is
actually using; naming packages generates those in full. Messages, services and
actions all come through, with nested types resolved recursively across package
boundaries.

Verified against rosbridge 2.0.7 and turtlesim on Humble: the generated
`turtlesim.Pose` decoded a live `/turtle1/pose`, and the generated
`SpawnRequest`/`SpawnResponse` drove `/spawn`, both from classes the robot had
described minutes earlier over a WebSocket.

The network half lives in the CLI; the conversion half is `TypedefParser` and
`TypedefHarvest`, which are pure and unit tested against captured real rosapi
output.

### What `rosapi/message_details` actually returns

The service is documented as returning typedefs and nothing more, so all of
this was read out of `rosapi/objectutils.py` and confirmed by calling it:

**It cannot describe bounded arrays or bounded strings at all.** Its regex
turns `sequence<double, 3>` into the type name `"double, 3"`, and then either
raises an `AssertionError` internally (`shape_msgs/SolidPrimitive`) or hands
back the mangled name as if it were a type
(`rcl_interfaces/ParameterDescriptor`). The generator refuses to name a class
after a bound, and reports every type that was referenced but not generated —
because the first attempt produced output that only failed at `dart analyze`,
which is the same silent-failure class as the QoS bug in v0.1.

**Primitives come back in IDL spelling**, `double`/`float`/`boolean`/`octet`
rather than `float64`/`float32`/`bool`/`byte`. Emitted literally, every
`float64` field references a nested class named `double`.

**The constant list is not a constant list.** It is built from
`inspect.getmembers`, so it contains every field name paired with its default
value, plus `SLOT_TYPES`, whose value is a Python repr with a memory address in
it. `visualization_msgs/Marker` returns real constants and field names
interleaved in one flat list, which is why filtering has to be per-message.

## v0.2.2 — `ros2_msgs_common` ✅ *shipped*

221 pre-generated messages, plus their services and actions, across nav2_msgs,
control_msgs, visualization_msgs, lifecycle_msgs, diagnostic_msgs, tf2_msgs,
action_msgs, shape_msgs, trajectory_msgs, unique_identifier_msgs and the parts
of geometry_msgs and std_msgs the client does not bundle. About 400 KB of
committed source, so nothing needs a ROS install at build time.
`tool/regenerate.sh` rebuilds it byte-identically.

Shipping this first required teaching the generator not to re-emit what the
client already provides. Generating any package that references
`std_msgs/Header` — nearly all of them — used to emit a second `Header`, and a
second copy of every bundled type in the closure. Both then register a codec
for the same ROS type name, `MessageRegistry` keeps whichever registered last,
and `byRosType` silently starts resolving to the generated class. Worse, the
`ros2_flutter` widgets are typed against the bundled classes and could not
accept the generated ones at all.

Generated libraries now reference bundled types through a prefixed
`import 'package:ros2_client/ros2_client.dart' as ros2`, omit them from their
own output and registration, and skip a package whose referenced types are
entirely bundled. `--no-bundled` restores the self-contained behaviour.

The prefix matters: the barrel exports plenty of non-message names
(`Ros2Client`, `TfBuffer`, `Compression`) that a custom ROS package is free to
collide with. That collision is exactly why generated code imported only
`codegen_support.dart` in the first place; a prefix keeps the safety and the
types.

`BundledTypes` cannot be derived from the emitter — `std_msgs/Bool` is
hand-written as `BoolMsg`, not `Bool` — so a test pins the table against the
registry in both directions. Adding or renaming a bundled type now fails the
build instead of quietly reintroducing a duplicate codec.

Two problems only compiling the output revealed:

**The bundled classes were not all default-constructible.** `StringMsg` and
the other scalar wrappers took a required positional argument, now optional
with the ROS default so `const StringMsg('hi')` still works. `RosImage`,
`CompressedImage`, `LaserScan`, `JointState` and `OccupancyGrid` require their
typed-data fields, for the same reason generated code uses a `??` initialiser
for them; those five fall back to `fromJson(const {})`, which is exactly the
ROS default because none declares a non-zero one. `Quaternion` must *not* take
that path: its `.msg` says `float64 w 1`, so `Quaternion()` is the identity
while `Quaternion.fromJson(const {})` would be an all-zero invalid rotation. A
string table cannot be type-checked, so a test file compiles every one of those
expressions.

**The CLI reported parsed counts, not emitted ones,** so a library with eight
bundled types excluded still claimed to have written them.

### Still owed here

- `build.yaml`-compatible output, to fit normal Flutter build workflows
- An online run against a robot with genuinely custom interfaces; everything
  so far was verified against stock Humble packages
- ~~`ros2_msgs_common` targets Humble only.~~ Ships Humble and Jazzy sets
  since 0.3.0; see "0.3.0".

## v0.3 — Transforms ✅ *shipped*

TF is the piece every real robot UI needs and no Dart package has.

- `TfBuffer`: the frame tree, time-interpolated lookups (slerp on rotation),
  a per-frame cache window, and out-of-order sample insertion
- `TfListener` feeding it from `/tf` and `/tf_static`, the latter over
  `transient_local` so a late joiner still receives the latched frames
- `lookupOrThrow(target, source, time)` with failure messages that name the
  known frames and the buffered window, plus `lookup` for the `null` form
- Quaternion/Euler/matrix conversions (`fromRpy`, `fromYaw`, `rpy`, `yaw`,
  `toMatrix4`) and point/vector/pose transformation helpers
- Widget: `TfFrameBuilder`, resolving a transform for the widget's lifetime

Two decisions worth recording:

**Timestamps are stored in microseconds, not nanoseconds.** `sec * 1e9` for a
real epoch time exceeds 2^53, and Dart ints are doubles on the web — so the
obvious nanosecond representation silently loses precision in exactly the
place this package is meant to run.

**One `TfListener` per `RosConnection`, not per widget.** `/tf` runs at
50-200 Hz on a real robot. A listener per widget would multiply bridge traffic
and decode cost by the number of widgets on screen, so `RosConnection.tfOf`
hands every descendant the same listener, built lazily on first use.

Rebuilds are left to `setState`, which already coalesces a burst between two
frames into one rebuild; an update that leaves the transform unchanged does
not rebuild at all. An earlier post-frame-callback throttle was removed — it
added a second frame of latency and bought nothing.

### Verified against a real tf tree ✅

Done 2026-09-10. `example/real_tf_check.dart` runs against a ROS node
broadcasting `map -> odom -> base_link` at 50 Hz plus three *independent*
static broadcasters (`laser`, `camera`, `imu`), which is the shape a real
robot has: a URDF publisher and one per sensor driver. 10/10 checks pass —
every static frame arrives, the buffer fills to 102 samples, a three-level
chain composes through a static leaf to the millimetre, and interpolation at a
past timestamp resolves.

**It also proved the QoS fix was load-bearing.** Reverting to the previous
profiles — `sensorData` on `/tf`, depth-1 transient-local on `/tf_static` —
makes `laser` and `camera` **never arrive at all**; only `imu`, the last
broadcaster to publish, survives the one-deep queue. Anything looking those
frames up throws "does not exist in the tf tree". That was shipped in 0.1.0,
and it would hit every robot with more than one static broadcaster, which is
every robot.

Still owed: a clock that jumps on `/clock` is still unexercised.

## Audit, 2026-09-10 — what the review pass found

The client core, the Flutter widgets and the generator were each audited in
full, alongside one specific risk class: *the bridge accepts a request and
then delivers nothing, with no error on either side*. That class had already
produced three shipped bugs. Everything below was verified against rosbridge
2.0.7's Python or reproduced through the generator before being fixed.

### The fakes were inventing capabilities

The root cause of the whole class. `test/integration/fake_rosbridge_server.py`
implemented `set_level` and replied with `{"op": "status"}` — and a test
asserted the client sent `set_level`. **Neither exists in rosbridge.**
`rosbridge_protocol.py` registers no status capability, `Protocol.log` writes
to the robot's ROS logger and nowhere else, and a real bridge answers
`Unknown operation: set_level` on its own console once per connect.

So `Ros2Client.status` never carried a single server-side error, while its doc
comment claimed it carried "most user errors". A type mismatch on advertise, an
unknown topic, a rejected QoS profile: all invisible here, operation silently
inert. `sendSetLevel` is now off by default, the fake no longer implements
either op, and the doc says what the stream actually contains.

### CBOR has a hard, silent size ceiling

Worse than the fragmentation bug already fixed, because nobody opts in.
`Protocol.__init__` sets `fragment_size = max_message_size`, so fragmentation
is *always* armed; any CBOR frame above it goes through `json.dumps`, fails on
bytes, and is dropped. The limit is 1 MB bare, 10 MB under the shipped launch
file — and a 640x480 `rgb8` image is 900 KB of CBOR, 1080p is ~6 MB. The topics
CBOR exists for are exactly the ones that hit it. Reproduced with
`max_message_size:=200000`: the image arrives over JSON, never over CBOR.

There is no client-side fix — lowering `fragment_size` only moves the cliff
closer, since the server caps it at `max_message_size`. Documented instead,
with the launch argument that raises it.

### Fixed-size arrays defaulted to length zero

`float64[9] k` generated `Float64List(0)`. rosbridge asserts the exact length
when populating the message and drops the publish, so every `CameraInfo` a
user did not fill in by hand failed. 49 real Humble definitions have fixed
arrays; the shipped `ros2_msgs_common` had `covariance` at 0 instead of 36,
`MeshTriangle.vertex_indices` at 0 instead of 3, and `UUID.uuid` at 0 instead
of 16 — the last used by every action goal.

### Connection loss orphaned everything in flight

`close()` failed pending service calls and action goals; `_scheduleReconnect`
did neither. The bridge forgets them the moment the socket drops, so
`await handle.result` hung for the life of the process with nothing on
`status` or `states` to explain it. Both are now failed on disconnect.

Alongside it: `_onTransportError` discarded its error and the retry loop ran
`catchError((_) {})`, so *why* a link died — TLS, refused, peer vanished — was
unreachable after the first attempt. Both now emit status.

### `states` dropped the `connected` transition

`get states async* { yield _state; yield* _controller.stream; }` subscribes to
the controller several microtasks after `listen()` returns, and loses
everything added in between. A `StreamBuilder` built in the same frame as
`connect()` — the ordinary Flutter shape — missed `connected` and sat on
"connecting" against a healthy client. One event-loop turn between the two made
it work, which is why it would have looked intermittent.

### Generator defects reproduced and fixed

- `$` was not escaped in string literals, so a ROS constant of `$1.00 per
  ${unit}` became Dart interpolation: a compile error, or worse, silently the
  wrong text where the name resolved.
- A message named `Field` shadowed the `codegen_support` import and broke
  *every other message in the library*, since their decode calls resolved to
  the message class. Now `RosField`, alongside the other support names.
- A field named `other` was captured by the `==` parameter:
  `other.other == other` compiles and makes `==` false for every pair of equal
  messages. The parameter is renamed when a field would capture it.
- A constant named `FROM_JSON` collided with the generated factory.

### The widget layer had a runaway robot in it

The worst bug the pass turned up, and the reason the teleop widgets now
advertise `perishable: true`.

`Timer.periodic` repeated the held command unconditionally, and every repeat
during an outage went into the client's outbox — 256 deep, **dropping the
newest when full**. Hold the stick forward, let the link stall for ~26 s at
10 Hz, release: the zero Twist from the release is dropped because the buffer
is full, the link recovers, and `_flushOutbox` replays 256 non-zero velocity
commands onto the new socket, the last of them `linear.x = 0.3`. The robot
drives away after the operator has let go, and the dispose-time stop fails the
same way in exactly the situation where it matters most.

`advertise(perishable: true)` drops instead of queueing. The regression test
reproduces the full sequence — drop, hold, release, reconnect — and fails
without the flag.

Two more in the same widgets, both reproduced:

**Teleop never rebound.** `_publisher ??=` meant a robot selector that swapped
`topic` kept driving the old robot while the UI named the new one, and a
`RosConnection` that swapped clients left the stick publishing into a closed
client, which drops silently. Now rebinds, and stops the robot it is leaving.

**`RosCameraView` filled the global `ImageCache` with video frames.**
`Image.memory` keys on byte-list identity, so every frame was a new entry; at
10 fps of 640x480 the 100 MB budget is gone in ~8 s, evicting every other image
the app had cached and then thrashing. Camera frames are never re-fetched, so
they are now decoded outside the cache entirely.

Also fixed: `RosRawImageView` re-decoded the same retained frame every vsync
(its `setState` triggered the build that fed it the same message back);
`RosConnection` ignored `closeClientOnDispose` when swapping clients, leaking
the old socket and its timers; `RosTopicBuilder` ignored `compression` changes
and called `onError` during build.

### Closed since

**`latch: true` never latched.** rosbridge documents its `latch` flag as
"ignored if qos is provided", and this client always provided `qos`, so late
joiners to `/map` or `/robot_description` received nothing, forever. Latching
in ROS 2 *is* transient-local durability, so that is what gets sent now.

**`setParam` always reported success.** `rosapi/set_param` has an empty
response section and `rosapi_node` swallows every error, so the service answers
identically whether the node exists, the parameter exists, the type matches, or
none of the above. It now reads the value back. Measured against turtlesim:
31 ms for a real write, and correct `false` for both a nonexistent parameter
and a nonexistent node. The failure path costs ~5 s because rosapi waits for a
node that never answers — inherent, not ours.

**The outbox dropped the newest and kept 256 stale commands.** Backwards: the
newest command is the one that says what the operator wants now, and a stop
issued during an outage is exactly the one that had to survive. Drops oldest
now, and warns once.

**`publishOnce` while offline** would have replayed a publish to a topic the
client never advertised, since the surrounding advertise/unadvertise are
rebuilt from live state rather than buffered. Discarded with a status message
instead.

**Interleaved fragments were spliced into corrupt messages.** Confirmed against
the installed rosbridge: `fragmentation_seed` increments an instance attribute
on an object rebuilt per send, so every fragmented message is labelled `"0"`.
A repeated index is the only signal, and the client now discards the partial
rather than splicing.

**A second advertise with a different QoS** silently got the first profile,
because `PublisherManager` fixes it at first registration. Warned now.

### Also closed

**`cbor-raw` on a typed subscription is refused.** It does not compress the
message, it replaces it: `subscribe.py` substitutes `msg` with
`{secs, nsecs, bytes}` holding raw CDR. With no CDR decoder every field reads
back as its type default — a steady stream of all-zero messages, forever, with
no error. Worse, compression is a per-*topic* maximum, so one listener asking
for it flipped every other listener on that topic too.

**Options merged across listeners now warn.** `subscribe.py:225-239` takes the
`min()` of `throttle_rate` and `queue_length` across every listener on a topic
and the strongest compression, rather than honouring them per subscription. So
a second, unthrottled subscriber silently turned throttling off for the widget
that asked for it. The client says so on `status`.

### Still open — bridge configuration, not client changes

- `cancel_action_goal` cannot be delivered while a goal runs on a
  default-launched bridge: `send_action_goals_in_new_thread` defaults false and
  `SendGoal.send_goal` busy-waits, parking the client's only queue thread.
  Launch with `send_action_goals_in_new_thread:=true`.
- A hung service call wedges that same thread for the life of the connection,
  because `call_services_in_new_thread` defaults false and
  `default_call_service_timeout` defaults `0.0`, meaning wait forever. The
  client-side timeout is bookkeeping only. Launch with
  `call_services_in_new_thread:=true`.

## v0.4 — Performance and scale

- ✅ A published benchmark suite (`benchmark/wire_benchmark.dart`), because
  performance claims without numbers are worthless — and this one turned out
  to be backwards. See "Large messages, verified against a real bridge".
- ✅ `PointCloud2` field accessors reading straight from the byte buffer
  (`PointCloudReader`), with no allocation per point
- ✅ Backpressure per subscription: `Backpressure.latest` conflates,
  `Backpressure.dropOldest(n)` bounds, `buffer` is the default. Applied only to
  *undelivered* messages, keyed off the subscription being paused — the signal
  `await for` and `StreamBuilder` both produce. Dropped messages are never
  decoded, which is the whole point: conflating after decode would already have
  paid for every frame. `RosTopicBuilder` defaults to `latest`.
- ~~Move decode of large messages to an isolate.~~ **Recommend dropping.** The
  premise was that decode blocks the UI thread; it no longer does to any degree
  worth an isolate hop. A 1080p CBOR frame decodes in 13 ms without touching a
  pixel, and backpressure discards the frames that were being decoded wastefully
  in the first place. Revisit only if a profile on real hardware says otherwise.
- Optional per-message-deflate negotiation. Minor: CBOR already cuts the wire
  size by ~25% against base64 JSON, and deflate on already-compressed image
  payloads buys little.

## v0.5 — Foxglove transport (not in 0.5.0, see above)

**Worth re-justifying before starting.** The original case was that Foxglove is
"genuinely faster (C++ server, binary schemas)". That was written when this
client's CBOR path was five times *slower* than JSON. It now decodes 1080p at
77 msg/s and a 64k-point cloud at 240 msg/s, and the bottleneck turned out to
be our decoder rather than the protocol. Foxglove remains where the ecosystem's
momentum is, and it brings a CDR decoder that `cbor-raw` would also need — but
the performance argument for it is much weaker than it looked, and this is the
largest single chunk of work left.

- Implement the Foxglove WebSocket protocol behind the existing
  `RosTransport` interface
- Schema negotiation (`ros2msg` and `ros2idl`), plus a CDR decoder
- Let users pick per connection; keep the public API identical

## v0.6 — Flutter polish

- ✅ `RosConnectionStatus`: the status dot every robot UI grows, counting down
  to the next retry rather than saying "reconnecting" at an operator who
  cannot tell a second from half a minute. Landed early because the example
  app had already hand-rolled a worse version of it.
- ✅ Occupancy grid / map widget with pan, zoom and pose overlay *(0.3.0)*
- ✅ 2D nav goal picker *(0.4.0, as a callback rather than sending the action)*
- ✅ Diagnostics panel driven by `diagnostic_msgs` *(0.4.0)*
- Robot model view from `/robot_description` (URDF parse + 2D footprint first;
  3D is a much larger commitment)
- Riverpod and Bloc integration examples — not dependencies

## v1.0 — Production readiness

- ✅ TLS (`wss://`), verified against `rosbridge_suite` launched with
  `ssl:=true`. A CA-signed certificate needs nothing. A **self-signed** one —
  what almost every robot on a private network has — fails with
  `CERTIFICATE_VERIFY_FAILED`, and the fix is to pin it through a
  `SecurityContext` supplied via the existing `channelFactory` hook, rather
  than to disable verification. `example/secure_connection.dart` is runnable
  and both paths were exercised. No new API was needed; the gap was that
  nothing said so.
- ✅ Token auth. **There is nothing to implement in the client, and the
  roadmap item as written was wrong.** The `auth` opcode is still in the
  protocol document, but authentication was backed by `rosauth`, which was
  never released for ROS 2, and the capability was dropped from
  `rosbridge_suite` on that branch: 2.0.7 registers no `auth` capability and
  `rosbridge_websocket_launch.xml` has no `authenticate` argument. Sent one
  anyway, the installed bridge logs `Unknown operation: auth. Allowed
  operations: [...]` on the robot's own console and returns the client
  nothing — the same invisible-failure shape as `set_level`. So anything
  authenticating a ROS 2 bridge is in front of it, and the client's job is to
  carry a credential there: the URI query, which works everywhere, or
  `Ros2Client(protocols: [...])` for a proxy that selects one. rosbridge
  selects no subprotocol: native clients connect anyway (2.0.7), but a
  browser refuses the connection (Chrome, 4.2.1, measured in 0.4.0).
- ✅ A documented reverse-proxy setup (`doc/reverse_proxy.md`, 0.4.0),
  verified through nginx; Caddy's not yet run.
- ✅ Web support verified *at runtime* in a browser, under dart2js and WASM:
  topics (0.3.0), and services and actions (0.4.0).
- Reconnect/offline semantics documented with a state diagram
- API frozen; semver discipline from here
- A real reference app published to the stores driving an actual robot

---

## Publishing

0.3.0 is on pub.dev, all three packages, published 2026-10-13.

- ✅ Repository URL set in all three pubspecs.
- ✅ `LICENSE` present (BSD-3-Clause, matching ROS convention).
- ✅ Web verified at compile time: the full public surface — CBOR, TF,
  `PointCloudReader`, introspection, backpressure — compiles under both
  `dart compile js` and `dart compile wasm`. Nothing in `lib/` imports
  `dart:io`. Runtime verification in a browser is still owed.
- ✅ `dependency_overrides` dropped; the other two now depend on a published
  `ros2_client`. Local development runs on gitignored `pubspec_overrides.yaml`
  files, recreated by `tool/link_local.sh`.

Releasing, in this order:

1. CI green on the release branch, then merge to `main`. pub.dev resolves the
   README's relative links and GIFs against the default branch, so `main` has
   to carry the docs before the pages go live.
2. Dry-run all three.
3. `rm packages/*/pubspec_overrides.yaml`, so the dependents resolve the
   published `ros2_client` rather than the sibling.
4. Publish `ros2_client`, then `ros2_msgs_common`, then `ros2_flutter`. For a
   minute or two after the first upload, `pub get` in the dependents can still
   report that no version matches; pub's listing lags the website. Retry.
5. `tool/link_local.sh`, and tag the release on `main`.

## CI

`.github/workflows/ci.yml` runs format, analyze and the tests for all three
packages (the end-to-end suite against a local Tornado rosbridge), the web and
WASM compiles, and the publish dry-runs, with the dependents built against the
sibling `ros2_client`. Its first run on GitHub caught two things the local runs
could not: the gitignored path overrides, and GIF-frame goldens that exist only
on the machine that rendered them.

Still manual: the real-bridge harness, the wire benchmark, and the
byte-identical regeneration of `ros2_msgs_common`.

## Validation against a real bridge ✅

Verified 2026-09-09 against `rosbridge_suite` 2.0.7 on ROS 2 Humble, with
turtlesim and `demo_nodes_cpp` running. **16/16 checks pass** —
`example/real_bridge_check.dart` is the reproducible harness:

```bash
ros2 launch rosbridge_server rosbridge_websocket_launch.xml
ros2 run turtlesim turtlesim_node
ros2 run demo_nodes_cpp talker
ros2 run demo_nodes_cpp add_two_ints_server
dart run example/real_bridge_check.dart
```

Covered: topic/node/action-server introspection, typed and custom-message
subscription, publishing (the turtle actually moves), services, an action goal
with live feedback, parameter read/write, best-effort QoS, and server-side
throttling.

### Connection-level checks ✅

Done 2026-09-11, `example/real_connection_check.dart`, 6/6 against a bare
rosbridge 2.0.7 — no robot fixtures needed. It covers `waitUntilConnected`
completing on a retry rather than the first attempt, `probeBridge` reading ROS
version, distro and action support out of `rosapi`, and the one question about
the credential path that no fake could answer: **rosbridge accepts a handshake
that offers subprotocols**, selects none of them, and carries traffic normally.

Sending the `auth` opcode was checked the same way, and the finding is the
reason that feature became documentation instead of code: the bridge logs
`Unknown operation: auth. Allowed operations: [...]` — `auth` is not among
them — and returns the client nothing at all.

### What real hardware caught that the fake bridge did not

**QoS was sent in the wrong format, and failed silently.** The protocol
document does not specify the encoding, so the first implementation sent enum
integers and `sec`/`nsec` durations. rosbridge accepted the subscribe,
delivered **nothing**, and reported no error — the worst possible failure mode.
Reading `rosbridge_library/internal/qos_extraction.py` gave the real contract:

  * policies are lowercase strings — `"best_effort"`, not `2`;
  * there is no `system_default` policy name, so those must be **omitted**;
  * durations use `secs`/`nsecs`, not `sec`/`nsec`, and zero means "unset",
    so zero durations must be omitted too;
  * unknown keys are ignored, so `liveliness` is safe to send but is not read
    by 2.0.x.

A fake server can never catch this class of bug, because the fake agrees with
whatever the client sends. Unit tests now pin the exact wire strings.

**`rosapi/get_param_names` takes 20+ seconds** on a busy graph. Confirmed to be
`rosapi`, not the client — `ros2 service call` is equally slow. The glob advice
recorded here originally, `params_glob:="[*]"`, turned out wrong on 2026-09-16:
current launch files parse it as YAML and fail, stopping the whole launch on
Humble and Jazzy alike, and rosbridge 2.0.8 and 2.7.1 list every parameter
with no glob at all. Introspection calls now
default to a 45 s timeout; `getParam`/`setParam` respond in ~10 ms and need no
glob.

## Still owed

- Runtime verification in a browser. Compiling is covered — the CI web job
  builds the whole public surface under both dart2js and WASM, and all three
  packages carry `platform:web` and `is:wasm-ready` on pub.dev — but nothing
  has yet opened a socket to a bridge from a browser.

## Large messages, verified against a real bridge ✅

Done 2026-09-10. `example/real_sensor_check.dart` subscribes to a 640x480
`sensor_msgs/Image`, a 1080-beam `LaserScan` and a 20k-point `PointCloud2`
published from a real ROS node through rosbridge 2.0.7, and checks every byte
against the pattern the publisher wrote. 20/20 checks pass. Images and point
clouds arrive as `_Uint8ArrayView` — a view over the frame, never copied.

**Two questions this closed.**

*Does a real bridge emit bare `Infinity` in JSON?* No.
`message_conversion.py` says it outright: "JSON does not support Inf and NaN.
They are mapped to None and encoded as null." So over JSON an out-of-range
beam and an invalid one both arrive as `NaN` and cannot be told apart. The
`Infinity`/`NaN` literal repair stays — other bridges and forks are not bound
by this — but it is not what handles stock rosbridge. CBOR preserves both
exactly, which makes it a correctness choice for scans, not only a fast one.

*Was the CBOR fast path actually fast?* No — it was **five times slower than
JSON**, the exact opposite of the claim this package was built on. rosbridge
sends `uint8[]` as a plain CBOR byte string, not a tagged array
(`cbor_conversion.py` writes `bytes(val)` for `sequence<uint8>`), and
`cborDecode(...).toObject()` turns a byte string into a `List<int>` of boxed
integers, which normalisation then boxed again. A 1080p frame cost six million
allocations before `Field.asBytes` had started.

The frame is now walked as a `CborValue` tree, so byte strings stay
`Uint8List` and typed arrays stay `TypedData`, in one pass instead of two. The
last copy went when it turned out the cbor package returns a `Uint8Buffer` —
a `List<int>` that is *not* a `TypedData`, so `Uint8List.fromList` on it copied
element by element. It does expose its backing store, so a view costs nothing.

| Message | JSON | CBOR before | CBOR after |
|---|---|---|---|
| 640x480 rgb8 | 62 msg/s | 13 msg/s | **160 msg/s** |
| 1920x1080 rgb8 | 20 msg/s | 6 msg/s | **77 msg/s** |
| 64k-point cloud | 88 msg/s | 19 msg/s | **240 msg/s** |
| 1080-beam scan | 8464 msg/s | — | **28395 msg/s** |

**Why no test caught it.** The one CBOR test built its payload as
`CborBytes(pixels, tags: [CborTag.uint8Array])` — a *tagged* array, which is
a wire form rosbridge never sends. The tagged path always worked; the untagged
one, which is the only one that occurs in practice, was never exercised.
`test/wire_codec_test.dart` now pins the shapes `cbor_conversion.py` actually
produces, and asserts the decoded type rather than only the values.

A related trap: `CborFloat32LittleEndianArray(bytes)` does not attach its own
tag, so building test data that way silently produces an untagged byte string.
Tags have to be passed explicitly.

### Fragmentation ✅

Also closed 2026-09-10, and it found a third silent failure. Over JSON,
`fragment_size` works: a 1.2 MB base64 image at 64 KB a fragment is about
twenty parts and reassembles byte-exact in ~240 ms.

Over CBOR it delivers **nothing**. `Fragmentation.fragment` re-serialises the
already-encoded payload with `json.dumps`, which refuses it — `reject_bytes is
on and '...' is bytes` — and the bridge then sends no fragments at all,
logging the failure only on its own console. The subscription is accepted, so
from the client there is no error, no warning, and no data: the same shape as
the v0.1 QoS bug.

Nothing here can fix rosbridge, but the combination is detectable before the
subscribe goes out, so `subscribe` now throws an `ArgumentError` naming the
cause. The check resolves `defaultCompression` too — setting CBOR globally and
adding `fragmentSize` for one topic is the easiest way to hit this by
accident.

## Version compatibility to document

- **ROS 2 actions require `rosbridge_suite` >= 2.0.0** (October 2024). Earlier
  versions reject `send_action_goal` as an unknown operation. Humble's current
  apt package is 2.0.7, so it is fine — but users on older pinned versions
  will hit this. ✅ `probeBridge()` answers it on demand: `/rosapi/services`
  lists `/rosapi/action_servers` only on 2.0.0 and later. Not run on connect,
  and not answered by calling that service — with the default
  `call_services_in_new_thread:=false` and `default_call_service_timeout:=0.0`
  a call to a service that does not exist parks the bridge's only queue thread
  for the life of the connection, so the probe would wedge the link it was
  diagnosing.
- **Verified distros: Humble (rosbridge 2.0.8) and Jazzy (2.7.1).** The
  client runs unchanged on both; `ros2_msgs_common` ships a set per distro,
  and an app must use its robot's.
- The bundled messages target ROS 2 (`pkg/msg/Type` naming). ROS 1 short names
  are accepted as registry aliases but ROS 1 is not a support target.
