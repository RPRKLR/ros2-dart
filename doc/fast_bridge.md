# A bridge for slow links

Stock rosbridge puts everything for a client in one queue of up to 1000
messages, sends the oldest first, and does not compress it. When the link
carries less than the robot publishes, that queue fills, and the app shows the
past: still connected, and further behind every second. No client setting
avoids it. `RosLinkStatus` and `LinkMonitor` show when it is happening.

[`tool/fast_rosbridge.py`](../tool/fast_rosbridge.py) runs the rosbridge you
have installed with a different way of sending:

- Each topic waits in a short queue of its own. For clouds, scans, images,
  maps, paths and poses that queue holds only the newest message; for tf,
  joint states, logs and everything else, the last 50. Patches to a map wait
  behind the map they belong to.
- Service and action replies go first, and topics take turns.
- Point clouds lose the padding bytes that belong to no field.
- The WebSocket is compressed.

No value is changed, and services, actions and parameters work as before.

## Measured

A 320 KB point cloud at 10 Hz, of random bytes so that compression could not
help, and the robot's position at 20 Hz, over an 8 Mbit/s link. The same on
rosbridge 2.7.1 (Jazzy) and 4.2.1 (Lyrical):

| After 20 s | Stock | Fast |
|---|--:|--:|
| Position shown is | 14 s old, and growing | 0.25 s old |
| Clouds received | 68 | 183 |

## Running it

On the robot, in place of `rosbridge_websocket_launch.xml`:

```bash
source /opt/ros/$ROS_DISTRO/setup.bash
python3 fast_rosbridge.py --ros-args -p port:=9090 -p max_message_size:=50000000 &
ros2 run rosapi rosapi_node
```

It takes the parameters `rosbridge_websocket` does. A message type of your own
of which only the newest matters goes into `LATEST_ONLY`, at the top.

## What to know

- **A slow client misses messages** of the newest-only types. That is the
  point; but to record every one, use the stock bridge.
- Compression costs the robot some CPU. On a fast wired link there is nothing
  to gain.
- It replaces private parts of `rosbridge_server`, and was checked with 2.7.1
  and 4.2.1. It refuses to start where it does not find them; run
  `tool/test_fast_rosbridge.py` and try it before relying on another version.
