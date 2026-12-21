# ros2_client

A type-safe, streaming **ROS 2 client for Dart and Flutter**.

Talks to a robot through [`rosbridge_suite`](https://github.com/RobotWebTools/rosbridge_suite)
over a single WebSocket, so it runs everywhere Dart runs — Android, iOS, Linux,
macOS, Windows and the browser — with **no ROS installation on the client**.

**[Installation](https://github.com/RPRKLR/ros2-dart/blob/main/doc/installation.md) · [Tutorial](https://github.com/RPRKLR/ros2-dart/blob/main/doc/tutorial.md)**

```dart
final ros = Ros2Client(Uri.parse('ws://192.168.1.10:9090'));
await ros.connect();

// Typed streams, not Map<String, dynamic>.
ros.subscribe<LaserScan>('/scan', qos: QosProfile.sensorData)
   .listen((scan) => print('${scan.ranges.length} beams'));

final cmdVel = ros.advertise<Twist>('/cmd_vel');
cmdVel.publish(Twist.drive(forward: 0.2, turn: 0.1));
```

## Why another ROS package

Every ROS package on pub.dev is unmaintained, ROS 1 only, or passes untyped
maps around. This one aims at the gaps that actually bite in production:

| | Existing packages | `ros2_client` |
|---|---|---|
| Messages | `Map<String, dynamic>` | Generated value types with `==` and `toString` |
| ROS 2 actions | ✗ | Goal → feedback → result → cancel |
| QoS | ✗ | Full profiles, incl. `sensorData` preset |
| Reconnection | ✗ | Backoff + jitter, auto re-subscribe |
| Binary payloads | base64 JSON | CBOR typed arrays, zero per-element copy |
| Introspection | partial | Topics, nodes, services, actions, params |
| API style | callbacks | `Stream`s and `Future`s |

## Setup

On the robot:

```bash
sudo apt install ros-${ROS_DISTRO}-rosbridge-suite   # humble, jazzy, lyrical
ros2 launch rosbridge_server rosbridge_websocket_launch.xml
```

In your app:

```dart
import 'package:ros2_client/ros2_client.dart';

void main() {
  registerStandardMessages(); // once, before the first subscribe
  ...
}
```

## The two things that trip everyone up

**1. QoS mismatch.** A reliable subscriber never matches a best-effort
publisher, and you receive *nothing* — no error, no warning. The simplest
answer is not to guess: `QosProfile.auto` sends no profile, and the bridge
matches the publishers it sees, latched ones included.

```dart
ros.subscribe<LaserScan>('/scan', qos: QosProfile.auto);
```

`auto` is the default for `subscribeJson`. Its one limit: the bridge decides
when it first subscribes to the topic and shares that subscription, so if
that happens before a latched publisher exists, a later subscriber never gets
the latched message. For `/map`, subscribe once the publisher is up, or ask
for `QosProfile.transientLocal`. Sensor topics with a fixed profile take
`QosProfile.sensorData`. When a topic stays silent anyway, `diagnoseTopic`
says why (see below).

**2. JSON silently destroys `inf` and `nan`.** rosbridge serialises every
non-finite float as `null`, so over JSON an out-of-range lidar beam and an
invalid one become indistinguishable. Measured on the same publisher:

| Encoding | inf | nan | finite |
|---|---|---|---|
| `none` (JSON) | **0** | 26 | 289 |
| `cbor` | **16** | 10 | 289 |

JSON also base64-encodes `uint8[]`, costing 26% more bytes on the wire
(measured). So CBOR is the default, as a correctness choice, not just a
performance one, and typed arrays decode straight into `Uint8List` /
`Float32List`.

One exception, measured on rosbridge 2.7.1 and 4.2.1: a message holding a
`byte` field, such as `diagnostic_msgs/DiagnosticArray`, is dropped when sent
as CBOR. Generated codecs know which types those are (`MessageCodec.cborSafe`),
and the client subscribes to them in JSON unless you name a compression.

### Point clouds

`PointCloud2` is a binary blob plus a description of its layout. Nothing
decodes it into objects — a 100k-point cloud at 10 Hz would be a million
allocations a second, which is why point cloud rendering in a naive client is
unusable. `reader()` reads values in place, out of the same buffer the socket
delivered:

```dart
final reader = cloud.reader();

// Interleaved [x0,y0,z0, x1,y1,z1, ...], the layout a vertex buffer wants.
// stride subsamples: a 200k-point cloud at stride 8 is 25k points, usually
// indistinguishable on screen and eight times cheaper to draw.
final points = reader.xyz(stride: 8);

// Any field by name, whatever its declared datatype.
final power = reader.readFloat('intensity', 0);
```

Non-finite points are skipped by `xyz()`: a cloud that is not `is_dense` uses
NaN to mean "no return", and plotting those puts garbage at the origin.
Integer fields are widened on read, so `intensity` behaves the same whether a
driver declares it `float32` or `uint16`. A cloud whose `data` is shorter than
its header claims — a truncated message — reports the points that actually
arrived rather than throwing, since a partial cloud is still worth drawing.

### CBOR has a hard size ceiling, and crossing it is silent

**A CBOR message larger than the bridge's `max_message_size` is never
delivered.** This is not opt-in and there is no client-side workaround.

`Protocol.__init__` sets `self.fragment_size = self.max_message_size`, so
fragmentation is *always* armed. Anything bigger is handed to
`Fragmentation.fragment`, which re-serialises the already-encoded CBOR payload
with `json.dumps`, fails (`reject_bytes is on and '...' is bytes`), and sends
nothing — logging only on the robot's own console. The subscription is
accepted and simply never produces a message. Verified against rosbridge 2.0.7:
with `max_message_size:=200000`, a 640x480 `rgb8` image arrives fine over
`Compression.none` and never arrives at all over `Compression.cbor`.

The ceiling is **1 MB** for a bare `rosbridge_websocket` node and **10 MB**
under the shipped launch file. A 640x480 `rgb8` image is 900 KB of CBOR; 1080p
is ~6 MB; 4K and full-resolution point clouds exceed both. So the exact topics
CBOR exists for are the ones that hit it.

Raise the limit on the bridge:

```bash
ros2 launch rosbridge_server rosbridge_websocket_launch.xml \
  max_message_size:=50000000
```

Or drop to `Compression.none` for that one topic — JSON fragments correctly, so
it works at any size, just larger on the wire and slower to decode. Lowering
`fragment_size` does not help: `min(requested, max_message_size)` caps it, so
it only moves the cliff closer.

### Fragmentation and CBOR do not mix

`fragment_size` works over JSON — a 1.2 MB image at 64 KB a fragment
reassembles byte-exact — but rosbridge **cannot** fragment a CBOR message. Its
`Fragmentation.fragment` re-serialises the already-encoded payload with
`json.dumps`, which refuses it (`reject_bytes is on and '...' is bytes`), and
the bridge then delivers *nothing* while logging the failure only on its own
console. Verified against rosbridge 2.0.7: the subscription is accepted and
simply never produces a message.

`subscribe` throws an `ArgumentError` for that combination rather than letting
you wait forever. In practice you rarely want both anyway — a CBOR payload is
already far smaller than the JSON it replaces.

## Performance

`benchmark/wire_benchmark.dart` measures decode throughput on realistically
sized messages. Dart VM, JIT, one core:

| Message | JSON | CBOR | Wire size |
|---|---|---|---|
| 640x480 rgb8 image | 62 msg/s | **160 msg/s** | 1200 KB -> 900 KB |
| 1920x1080 rgb8 image | 20 msg/s | **77 msg/s** | 8100 KB -> 6075 KB |
| 1080-beam LaserScan | 8464 msg/s | **28395 msg/s** | 17 KB -> 4 KB |
| 64k-point cloud | 88 msg/s | **240 msg/s** | 2731 KB -> 2048 KB |

Run it yourself with `dart run benchmark/wire_benchmark.dart`.

The gap is entirely about avoiding copies. A CBOR byte string is handed to you
as a `Uint8List` view over the frame the socket delivered — decoding a 1080p
image touches no pixel — and an RFC 8746 typed array becomes a `Float32List`
the same way. Getting there took reading the frame as a `CborValue` tree rather
than calling `toObject()`, which turns a byte string into boxed integers; that
one difference was making CBOR *five times slower* than the base64 JSON path it
is supposed to beat.

Verify it against your own robot with `example/real_sensor_check.dart`, which
checks that a real bridge's images and point clouds arrive byte-exact and
uncopied.

## Features

### Topics

```dart
// Typed.
final sub = ros.subscribe<Odometry>('/odom', throttleRate: 200).listen(print);
await sub.cancel(); // unsubscribes from the bridge

// Untyped, for topics discovered at runtime.
ros.subscribeJson('/some/topic', type: 'pkg/msg/Type').listen(print);

// Publishing.
final pub = ros.advertise<Twist>('/cmd_vel');
pub.publish(Twist.stop);
pub.close();

ros.publishOnce<StringMsg>('/chatter', const StringMsg('hi'));
```

### Topic statistics and why a topic is silent

```dart
final stats = ros.statsFor('/points');   // or watchStats, every second
print(stats); // TopicStats(/points: 15.0 Hz, 5214.3 KiB/s, 312 received, ...)

final why = await ros.diagnoseTopic('/local_plan');
print(why.explanation);
// "/controller_server publishes /local_plan, but nothing has arrived. Most
//  likely the QoS does not match (try QosProfile.auto) ..."
```

`statsFor` covers every subscribed topic: rate and bandwidth over the last
five seconds, as the frames arrived, plus messages dropped by backpressure,
decode errors and the throttle. `diagnoseTopic` asks `rosapi` and tells apart
no such topic, no publisher, a different type, and publishers whose messages
do not arrive. It is on demand, since graph queries are slow on a busy robot.

The bandwidth is uncompressed: with WebSocket compression the link carries
less than that.

### Is what I see current?

`connected` means the socket is open. On a link slower than the robot's data,
messages queue at the bridge, and the app shows the past, more of it every
second, still connected. `LinkMonitor` measures it:

```dart
final link = LinkMonitor(ros);
link.changes.listen((_) => print('${link.health.name} ${link.delay}'));
// good 0:00:00.012 ... slow 0:00:02.310 ... stuck
```

The bridge is what queues, so the cure is there too: see
[the fast bridge guide](https://github.com/RPRKLR/ros2-dart/blob/main/doc/fast_bridge.md).
`holdSubscriptions()` and `releaseSubscriptions()` stop and restart what the
bridge sends, for an app nobody is looking at.

### A read-only client

```dart
final ros = Ros2Client(uri, readOnly: true);
```

For a monitor or debugger that must never act on the robot: `advertise`,
`publishOnce`, `sendGoal`, `setParam` and service calls other than `rosapi`'s
queries and nodes' own parameter reads throw `ReadOnlyClientError`. The browser idle probe then uses
`/rosapi/get_time` instead of publishing. It guards against mistakes in your
own app, not against anything else on the network.

### Services

```dart
final result = await ros.callServiceJson('/add_two_ints', {'a': 2, 'b': 3});
print(result['sum']);
```

### Actions

Requires `rosbridge_suite` >= 2.0.0.

```dart
final goal = ros.sendGoal<NavigateToPoseGoal, NavFeedback, NavResult>(
  '/navigate_to_pose', myGoal, codec: navCodec);

goal.feedback.listen((f) => print('${f.distanceRemaining} m to go'));
try {
  await goal.result;
} on ActionFailedException catch (e) {
  print('goal ${e.status.name}');
}
goal.cancel();
```

### Introspection

```dart
for (final topic in await ros.listTopics()) print(topic);
print(await ros.listNodes());
print(await ros.listActionServers());

// ROS 2 parameters are node-scoped: "<node>:<param>".
await ros.setParam('/turtlesim:background_r', 255);
```

### Connection state

```dart
ros.states.listen((s) => print(s.name));  // connecting/connected/reconnecting
ros.status.listen((s) => print(s));       // diagnostics from the bridge

unawaited(ros.connect());
await ros.waitUntilConnected(timeout: const Duration(seconds: 20));
```

Reconnection is automatic and re-issues every subscription and advertisement.
Commands published while offline are buffered and replayed.

`connect()` completes when the *first* attempt succeeds and throws when it
fails — but on a robot link it is usually the retry loop that gets you
connected, so "wait until this is usable" is `waitUntilConnected`, not
`connect`. It throws a `TimeoutException` on the timeout you pass, and a
`StateError` if the client is closed or the policy's `maxAttempts` runs out
first.
`nextRetryAt` and `reconnectAttempt` say when the next attempt is due, which is
what a countdown in the UI is drawn from.

### What the bridge supports

```dart
final bridge = await ros.probeBridge();
print(bridge);   // BridgeInfo(ROS 2 humble, actions: yes)
if (!bridge.supportsActions) { /* tell the operator to upgrade rosbridge */ }
```

Actions need `rosbridge_suite` >= 2.0.0, and an older bridge does not say so:
it reports the unknown operation on the robot's own console and answers a goal
with nothing at all, so `sendGoal` simply never completes. One probe at startup
turns that into a message someone can act on. It reads `/rosapi/services` and
looks for `/rosapi/action_servers` rather than calling it — on a default-
launched bridge, calling a service that does not exist parks the bridge's only
queue thread for the life of the connection.

### Authentication

rosbridge has none. The `auth` opcode in the protocol document was backed by
`rosauth`, which was never ported to ROS 2; `rosbridge_library` 2.0.7 registers
no `auth` capability, and a bridge sent one answers `Unknown operation: auth`
on the robot's console and nothing at all to the client. So a credential has to
be checked by something in front of the bridge — an nginx or Traefik that
terminates TLS and proxies the WebSocket — and this client's job is only to
carry it there:

```dart
// In the query: works from every platform, through a proxy or straight to
// the bridge, which ignores it.
final ros = Ros2Client(uri.replace(queryParameters: {'token': token}));

// As a subprotocol, the one handshake header a browser can set. Only when
// the proxy answers by selecting one: see below.
final ros = Ros2Client(uri, protocols: ['token.$token']);
```

rosbridge never selects a subprotocol. Native platforms do not mind: against
rosbridge 2.0.7 a handshake offering one is accepted and traffic flows. **A
browser does mind**, and refuses the connection: measured in Chrome against
rosbridge 4.2.1, a client offering a subprotocol never connects while the same
token in the query does. So offer subprotocols from the web only to a proxy
that selects one. [The reverse proxy guide](https://github.com/RPRKLR/ros2-dart/blob/main/doc/reverse_proxy.md) has a
proxy setup for both.

## Code generation

Generate Dart classes for any ROS package's `.msg`, `.srv` and `.action`
definitions, including your own:

```bash
source /opt/ros/$ROS_DISTRO/setup.bash
dart run ros2_client:generate -o lib/msgs sensor_msgs nav2_msgs my_robot_msgs
```

Then register them once at startup:

```dart
import 'msgs/generated.dart';

void main() {
  registerStandardMessages();
  registerGeneratedMessages();
  ...
}
```

Transitive dependencies are pulled in automatically — asking for `action_msgs`
also generates `unique_identifier_msgs`, because otherwise the output would not
compile. Packages are found in your sourced ROS install, or pass `--search` for
a workspace:

```bash
dart run ros2_client:generate -s ~/ws/install -o lib/msgs my_robot_msgs
```

Services and actions become fully typed, with no hand-written codecs:

```dart
final sum = await ros.callService<AddTwoIntsRequest, AddTwoIntsResponse>(
  '/add_two_ints', const AddTwoIntsRequest(a: 20, b: 22));

final goal = ros.sendGoal<NavigateToPoseGoal, NavigateToPoseFeedback,
    NavigateToPoseResult>('/navigate_to_pose', myGoal);
goal.feedback.listen((f) => print('${f.distanceRemaining} m to go'));
await goal.result;
```

The codec is resolved from the request or goal type alone, so there are no
type strings at the call site.

Generated code handles bounded/fixed arrays, constants, nested messages,
and the naming hazards: `sensor_msgs/Image` becomes `RosImage` to avoid
`material.dart`, and a constant clashing with a field (`int32 POINTS=8`
alongside `Point[] points` in `Marker`) becomes `pointsConst`.

The barrel registers everything but deliberately re-exports nothing: ROS
reuses type names across packages (`geometry_msgs/Pose` and
`turtlesim/Pose`), so import the specific library you need.

Verified on 136 messages across 12 real ROS packages, plus nav2_msgs'
11 services and 15 actions.

### Bundled types are not regenerated

`ros2_client` already ships `std_msgs`, `geometry_msgs`, `sensor_msgs` and
`nav_msgs` core types. Generating a package that references them — and almost
every package references `std_msgs/Header` — emits a reference to the bundled
class rather than a second copy:

```dart
import 'package:ros2_client/codegen_support.dart';
import 'package:ros2_client/ros2_client.dart' as ros2;

final class Costmap implements RosMessage {
  final ros2.Header header;   // the class you already had
  ...
}
```

This is not just tidiness. Two classes registering a codec for one ROS type
name shadow each other — `MessageRegistry.byRosType` resolves to whichever
registered last — and the widgets in `ros2_flutter` are typed against the
bundled classes, so they cannot accept a generated `LaserScan`. A package whose
referenced types are *entirely* bundled is not generated at all.

The barrel is imported under a prefix, because it exports plenty of
non-message names (`Ros2Client`, `TfBuffer`, `Compression`) that a custom ROS
package is free to collide with.

Pass `--no-bundled` for a fully self-contained set that depends on nothing but
`codegen_support.dart`.

### Generating from a live robot

With `--from-robot` the definitions come from the robot's own `rosapi` node
over rosbridge, so no ROS install and no source tree are needed on the machine
you develop on:

```bash
# Exactly the types this robot is using, on its live topics and services.
dart run ros2_client:generate -o lib/msgs -r ws://robot.local:9090

# Or whole packages, including ones you have no source for.
dart run ros2_client:generate -o lib/msgs -r ws://robot.local:9090 my_robot_msgs
```

This is the mode for custom interfaces you did not write and cannot easily
check out. Messages, services and actions all come through, and nested types
are resolved recursively across package boundaries.

**`rosapi` cannot describe a type with a bounded array (`T[<=N]`) or a bounded
string (`string<=N`).** Its own parser mangles `sequence<T, N>` into the type
name `"T, N"` and then either raises internally or reports that as the type —
`shape_msgs/SolidPrimitive` and `rcl_interfaces/ParameterDescriptor` both hit
this. The generator refuses to emit a class named after a bound, names the
offending field, and lists any type that was referenced but not generated, so
a broken build is reported rather than shipped. Generate those packages from
source with `--search`. On rosbridge 2.0.8 and 4.2.1 alike, asking also
crashes the robot's `rosapi` node; the generator notices, keeps what it has,
and stops rather than waiting out every remaining type.

With no packages named, `--from-robot` generates the types the robot is using,
and leaves out the services every node offers — type description, parameters
and logging — whose bounded types would otherwise stop the run on its first
node.

Two other things the online path has to correct for, both verified against
rosapi 2.0.7 on Humble:

  * `rosapi` reports the IDL spelling of primitives — `double`, `float`,
    `boolean`, `octet` — where `.msg` files say `float64`, `float32`, `bool`,
    `byte`. Taken literally, every `float64` field would generate a reference
    to a nested class named `double`.
  * its constant list is not a constant list. It walks `inspect.getmembers`,
    so it returns every field name with its default value, plus `SLOT_TYPES`,
    whose value is a Python repr containing a memory address. Only names that
    are not fields survive.
  * on Jazzy and later the same list carries a `<FIELD>__DEFAULT` entry for
    each declared default, as a Python repr whose shape depends on the type
    (`array('i', [1, 2, 3])`, a numpy `[0.5 1.5 2.5]`, a bare `m1`). These
    become the fields' defaults, so online and offline runs generate the same
    code; verified against rosapi 4.2.1 on Lyrical.

## Hand-written messages

You can also register a codec by hand, which is all the generator does:

```dart
final class Waypoint implements RosMessage {
  const Waypoint(this.name, this.x, this.y);
  factory Waypoint.fromJson(Map<String, Object?> j) =>
      Waypoint(Field.asString(j['name']), Field.asDouble(j['x']),
               Field.asDouble(j['y']));
  final String name;
  final double x, y;

  @override
  String get rosType => 'my_msgs/msg/Waypoint';
  @override
  Map<String, Object?> toJson() => {'name': name, 'x': x, 'y': y};
}

MessageRegistry.register(const MessageCodec<Waypoint>(
  rosType: 'my_msgs/msg/Waypoint',
  fromJson: Waypoint.fromJson,
  toJson: _waypointToJson,
));
```

## Naming

`Image`, `Path`, `Transform` and `ConnectionState` collide with
`package:flutter/material.dart`, so they ship as `RosImage`, `RosPath`,
`RosTransform` and `RosConnectionState`. Everything else keeps its ROS name.

## Testing

```bash
dart test                    # unit tests, no ROS needed
dart test -t integration     # end-to-end against a local WebSocket server

# In a browser, against a live bridge (see test/browser/):
dart test -p chrome --run-skipped -t real-bridge
dart test -p chrome --compiler dart2wasm --run-skipped -t real-bridge
```

## Transforms (tf2)

Frame lookups, with time interpolation and the same tree walk tf2 does:

```dart
final tf = TfListener(ros)..start();
await tf.waitForTransform('map', 'base_link');

// Where is the robot on the map?
final pose = tf.buffer.lookupOrThrow('map', 'base_link');
print('${pose.translation.x}, ${pose.translation.y}, yaw ${pose.rotation.yaw}');

// Move a lidar hit into the map frame.
final inMap = tf.buffer.transformPoint(hit, 'map', 'laser');
```

A sensor message is best drawn where the sensor was when it measured, and the
newest pose is the fallback when that has left the buffer:

```dart
final at = tf.buffer.lookupWithFallback('map', scan.header.frameId,
    time: scan.header.stamp);
if (at != null && at.isLatest) print('stamp outside the buffer');

print(tf.buffer.frameInfo('base_link'));
// TfFrameInfo(base_link <- odom, 50.0 Hz); lastReceivedAt shows a frame
// whose publisher stopped, whatever its stamps say.
```

`/tf_static` is latched, so `TfListener` subscribes to it with
`transientLocal` durability — with the default profile a late-joining app
receives no static transforms at all and every fixed frame appears missing.

`lookup` returns `null` on failure; `lookupOrThrow` explains why (unknown
frame, disconnected trees, or a timestamp outside the buffered window), and
`buffer.describe()` prints the tree:

```
map
  odom  (37 samples)
    base_link  (37 samples)
      laser  (static)
```

Transform maths is available on the message types directly —
`Quaternion.fromYaw`, `.fromRpy`, `.yaw`, `.rpy`, `.slerp`, `.rotate(v)`, and
`RosTransform.compose`, `.inverse`, `.transformPoint`, `.transformPose`.

For rendering, `RosTransform.toMatrix4()` gives the 4x4 homogeneous matrix as
a **column-major** `Float64List` — the layout `Matrix4.fromFloat64List` and
OpenGL expect, so nothing needs transposing. It returns a `Float64List` rather
than a `Matrix4` to keep this package free of a `vector_math` dependency.

Flutter apps should reach for `TfFrameBuilder` in `package:ros2_flutter`
instead of driving a `TfListener` by hand: it shares one listener across the
whole widget tree and rebuilds only when the transform actually changes.

## TLS

A certificate signed by a public CA needs nothing special — just use `wss://`:

```dart
final ros = Ros2Client(Uri.parse('wss://robot.example.com:9090'));
```

A **self-signed** certificate, which is what almost every robot on a private
network has, fails with `CERTIFICATE_VERIFY_FAILED`. Trust that certificate
rather than switching verification off — pinning it by file means a different
certificate on the same address is still rejected, which is the point of using
TLS on a network you do not fully control:

```dart
final context = SecurityContext(withTrustedRoots: true)
  ..setTrustedCertificates('robot_cert.pem');
final client = HttpClient(context: context);

final ros = Ros2Client(
  Uri.parse('wss://robot.local:9090'),
  transportFactory: (uri) => WebSocketTransport(
    uri,
    channelFactory: (u, {protocols}) =>
        IOWebSocketChannel.connect(u, protocols: protocols,
            customClient: client),
  ),
);
```

`example/secure_connection.dart` is a runnable version, verified against
`rosbridge_suite` launched with `ssl:=true`. On the web the browser owns TLS
and this hook does not apply — a self-signed certificate has to be accepted in
the browser itself.

On the robot:

```bash
ros2 launch rosbridge_server rosbridge_websocket_launch.xml \
  ssl:=true certfile:=cert.pem keyfile:=key.pem
```

## Backpressure

A robot publishes on its own schedule. When a subscription's consumer falls
behind, Dart buffers the backlog and delivers all of it later — which for
sensor data is wrong twice over: the app pays to decode messages whose moment
has passed, then renders them late.

```dart
ros.subscribe<LaserScan>('/scan',
    qos: QosProfile.sensorData,
    backpressure: Backpressure.latest);          // keep only the newest

ros.subscribe<Odometry>('/odom',
    backpressure: Backpressure.dropOldest(20));  // a bounded tail

ros.subscribe<StringMsg>('/events');             // buffer, the default
```

The strategy applies **only to undelivered messages**: a consumer that keeps up
never loses anything, and nothing is dropped while it is idle. The signal is
the subscription being paused, which is what `await for` and `StreamBuilder`
both produce.

Messages dropped this way are **never decoded** — they are held as raw bodies
and discarded before the codec runs. That is where the saving is; conflating
after decode would already have paid for every frame.

`RosTopicBuilder` in `package:ros2_flutter` defaults to `Backpressure.latest`,
because a widget draws the newest value and nothing else. Pass
`Backpressure.buffer` if you are accumulating rather than displaying.

**`Compression.cborRaw` is refused for a typed subscription.** It does not
compress the message, it replaces it: rosbridge substitutes `msg` with
`{secs, nsecs, bytes}` holding raw CDR, which this client has no decoder for.
Every field would read back as its type default, forever, with no error. Use
`subscribeJson` if you want those bytes.

**rosbridge merges options across every listener on a topic**, rather than
honouring them per subscription: `throttle_rate` and `queue_length` become the
`min()`, and compression the strongest requested. So a second, unthrottled
subscriber turns throttling off for the widget that asked for it. The client
warns on `status` when a new subscription would do that, since the effect is
otherwise invisible.

## Buffering, latching and other things that only look like they work

**Publishes are buffered across a reconnect — unless you say they perish.**
The outbox keeps up to 256 commands while offline and replays them on
reconnect, which is right for a goal pose or a mode change and dangerous for a
velocity. Advertise command topics accordingly:

```dart
final cmd = ros.advertise<Twist>('/cmd_vel', perishable: true);
```

Without that, a stalled link fills the buffer with motion commands and the
robot is handed seconds of stale motion the moment it recovers — after the
operator has let go. The buffer now drops the **oldest** on overflow, so the
most recent command always survives, and warns once on `status`.

**`latch: true` now actually latches.** rosbridge documents its `latch` flag as
"ignored if qos is provided", and this client always provides `qos` — so the
flag alone never did anything, and late joiners to `/map` or
`/robot_description` received nothing, forever. Latching in ROS 2 *is*
transient-local durability, so that is what gets sent. An explicitly
transient-local profile is left alone.

**`setParam` reads the value back.** `rosapi/set_param` has an empty response
section — there is no `successful` field — and `rosapi_node` swallows every
error, so the service answers identically whether the node exists, the
parameter exists, the type matches, or none of the above. `setParam` therefore
verifies by reading back, and returns what actually happened. Measured cost
against a live node: **31 ms**. It is slow (~5 s) only when the node does not
exist, because rosapi waits for a reply that never comes. Pass `verify: false`
for the old fire-and-forget behaviour, which always returns true.

**`publishOnce` while offline is discarded, loudly.** The advertise and
unadvertise around it are rebuilt from live state on reconnect rather than
buffered, so replaying the publish alone would send it to a topic this client
never advertised. Hold a publisher from `advertise()` if the message must
survive a reconnect.

**Fragmented messages all share the id `"0"`.** rosbridge's
`fragmentation_seed` increments an instance attribute on an object rebuilt per
send, so the counter is read as `0` every time. Two topics fragmenting at once
interleave under one id; the client detects the repeated index, discards the
partial message rather than splicing a corrupt one, and warns once.

## Parameters

ROS 2 parameters belong to a node, so names are `<node>:<param>`:

```dart
await ros.setParam('/turtlesim:background_r', 255);
final value = await ros.getParam('/turtlesim:background_r'); // 255
```

All of one node's parameters, typed, in two calls to the node itself:

```dart
final params = await ros.nodeParameters('/controller_server');
```

`listParams()` is a different story: `rosapi` queries every node in turn and
takes seconds, up to 20+ on a busy graph. Prefer `getParam`/`setParam` when you
know the name — they respond in milliseconds.

Launch the bridge without `params_glob`, which 0.2.0's docs wrongly
recommended as `params_glob:="[*]"`: that value stops the launch on Humble and
Jazzy alike, and current rosbridge lists every parameter without it.

## Verified against a real robot

`example/real_*_check.dart` run against a real `rosbridge_suite`, with the
fixtures in `tool/robot_fixtures/`. 0.5.0's features
(`real_qos_auto_check.dart`, `real_v050_check.dart`) pass against both
**rosbridge 2.7.1 on Jazzy and 4.2.1 on Lyrical**. Most recently against 4.2.1: the bridge check 18/18 (introspection, typed and custom
messages, publishing, services, actions with feedback, parameters, QoS and
throttling), connection 6/6, a link under stress 7/7, tf, a latched map, sim
time jumping back, and service calls and action goals from a browser under
dart2js and dart2wasm. Earlier releases were checked the same way against
2.0.7 and 2.0.8 on Humble and 2.7.1 on Jazzy.

```bash
dart run example/real_bridge_check.dart
```

### Known rosbridge problems

Found on the way, all silent, with the error only on the robot's console.
Measured on 2.7.1 (Jazzy) and 4.2.1 (Lyrical):

- **CBOR drops any message with a `byte` field.** The client handles it:
  such types are subscribed in JSON (see above).
- **A `byte[]` field, as in `std_msgs/ByteMultiArray`, cannot be received in
  either encoding.**
- **A bounded string (`string<=N`) or a `wstring` cannot pass through the
  bridge** in either direction or encoding (4.2.1).

Not the bridge, but it looked like it: on Fast DDS, the default RMW, a
best-effort subscription through the bridge to a large message, such as a
640x480 image, gets almost nothing, while a reliable one gets every message.
Cyclone DDS has no such problem. Set `FASTDDS_BUILTIN_TRANSPORTS=LARGE_DATA`
in the robot's environment; see the installation guide.

## Status

Pre-1.0; the API may change. See [the roadmap](https://github.com/RPRKLR/ros2-dart/blob/main/docs/ROADMAP.md).
