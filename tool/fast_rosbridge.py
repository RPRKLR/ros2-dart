#!/usr/bin/env python3
"""rosbridge for links slower than the robot's data. See doc/fast_bridge.md.

    source /opt/ros/$ROS_DISTRO/setup.bash
    python3 fast_rosbridge.py --ros-args -p port:=9090
    ros2 run rosapi rosapi_node

Stock rosbridge keeps up to 1000 messages waiting per client, sends the oldest
first, and does not compress them. On a slow link that queue fills, and the
app shows the past. Here each topic has a short queue of its own, holding only
the newest message where only the newest matters; point clouds lose padding
bytes that belong to no field; and the socket is compressed. No value changes.

It replaces private parts of rosbridge_server, checked with 2.7.1 (Jazzy) and
4.2.1 (Lyrical). It refuses to start where those parts are missing.
"""

import asyncio
import os
import runpy
import socket
import sys
import threading
from collections import deque

import numpy as np
from ament_index_python.packages import get_package_prefix
from rosbridge_library import rosbridge_protocol
from rosbridge_library.capabilities.subscribe import Subscribe
from rosbridge_library.internal.subscribers import manager
from rosbridge_server import RosbridgeWebSocket
from sensor_msgs.msg import PointCloud2, PointField

# A newer message of these replaces the one still waiting. Everything else, tf
# and logs above all, says things the next message does not repeat.
LATEST_ONLY = frozenset((
    'PointCloud2', 'LaserScan', 'Image', 'CompressedImage', 'OccupancyGrid',
    'Path', 'Odometry', 'Imu', 'PoseStamped', 'PoseWithCovarianceStamped',
    'PoseArray', 'PolygonStamped', 'PointStamped', 'Twist', 'TwistStamped',
    'BatteryState',
))
# Not JointState: several drivers may share its topic, each with other joints.
# Per topic. A third of a second of a busy /tf.
KEEP_OTHERS = 50
# Of a grid and the patches to it, all of which matter: as many as stock.
KEEP_PATCHES = 1000

_FIELD_SIZE = {1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 4, 8: 8}
_sending = threading.local()


def pack_cloud(cloud):
    """The same cloud without the bytes that belong to no field."""
    fields, columns, offset = [], [], 0
    for field in cloud.fields:
        size = _FIELD_SIZE.get(field.datatype, 0) * max(1, field.count)
        if size == 0:
            return cloud
        fields.append(PointField(name=field.name, offset=offset,
                                 datatype=field.datatype, count=field.count))
        columns.extend(range(field.offset, field.offset + size))
        offset += size
    points = cloud.width * cloud.height
    if (points == 0 or offset >= cloud.point_step or cloud.height != 1
            or len(cloud.data) != points * cloud.point_step):
        return cloud
    data = np.frombuffer(cloud.data, np.uint8).reshape(points, -1)[:, columns]
    packed = PointCloud2(
        header=cloud.header, height=1, width=cloud.width, fields=fields,
        is_bigendian=cloud.is_bigendian, point_step=offset,
        row_step=offset * points, is_dense=cloud.is_dense)
    packed.data.frombytes(data.tobytes())
    return packed


def _kind_of(topic, message):
    """The message type's name, also when raw bytes are what is sent."""
    if isinstance(message, bytes):
        subscriber = manager._subscribers.get(topic)
        return subscriber.msg_class.__name__ if subscriber else 'bytes'
    return type(message).__name__


class FastSubscribe(Subscribe):
    """Packs clouds, and queues all of a message as one item.

    A large one leaves in several fragments, which are worthless apart.
    """

    def publish(self, topic, message, fragment_size=None, compression='none'):
        kind = _kind_of(topic, message.message)
        if kind == 'PointCloud2' and not hasattr(message, 'packed'):
            message._message = pack_cloud(message.message)
            message.packed = True
        _sending.parts = parts = []
        try:
            super().publish(topic, message, fragment_size, compression)
        finally:
            _sending.parts = None
        if parts:
            socket_handler = parts[0][0]
            _enqueue(socket_handler, topic, kind, [part for _, part in parts])


def _enqueue(handler, topic, kind, parts):
    handler.event_loop.call_soon_threadsafe(
        handler.fresh_queue.put, topic, kind, parts)


class FreshQueue:
    """What waits for one client. Used on the event loop only."""

    # After this many small messages a large one gets its turn, so a link too
    # slow even for the small ones still updates the map now and then.
    _SMALL_RUN = 30

    def __init__(self):
        self._replies = deque()
        self._small, self._large = {}, {}
        self._run = 0
        self._ready = asyncio.Event()

    def put(self, topic, kind, item):
        if topic is None:
            self._replies.append(item)
        elif kind == 'OccupancyGridUpdate':
            # A patch waits behind the grid it belongs to.
            self._queue(self._large, topic.removesuffix('_updates'),
                        KEEP_PATCHES).append(item)
        elif kind in LATEST_ONLY:
            queue = self._queue(self._large, topic, KEEP_PATCHES)
            queue.clear()  # With any patches, which this one has in it.
            queue.append(item)
        else:
            self._queue(self._small, topic, KEEP_OTHERS).append(item)
        self._ready.set()

    @staticmethod
    def _queue(queues, topic, most):
        if topic not in queues:
            queues[topic] = deque(maxlen=most)
        return queues[topic]

    async def get(self):
        while True:
            if self._replies:
                return self._replies.popleft()
            order = (self._small, self._large)
            if self._run >= self._SMALL_RUN:
                order = (self._large, self._small)
            for queues in order:
                for topic in queues:
                    item = queues.pop(topic)
                    first = item.popleft()
                    if item:
                        queues[topic] = item  # To the back: topics take turns.
                    self._run = self._run + 1 if queues is self._small else 0
                    return first
            self._run = 0
            self._ready.clear()
            await self._ready.wait()


def install():
    """Replaces the send path of rosbridge_server's socket handler."""
    handler = RosbridgeWebSocket
    missing = [n for n in ('open', 'send_message', '_drain_write_queue')
               if not hasattr(handler, n)]
    if missing:
        sys.exit(f'fast_rosbridge.py does not know this rosbridge_server: it '
                 f'has no {", ".join(missing)}. Use the stock bridge.')
    stock_open = handler.open

    def open_(self, *args, **kwargs):
        self.fresh_queue = FreshQueue()
        # Otherwise the kernel hoards megabytes, which is the same stale queue
        # one layer down. This bounds only what is not yet on its way.
        self.ws_connection.stream.socket.setsockopt(
            socket.IPPROTO_TCP, socket.TCP_NOTSENT_LOWAT, 32768)
        stock_open(self, *args, **kwargs)

    def send_message(self, message, compression='none'):
        part = (message, compression in ('cbor', 'cbor-raw'))
        parts = getattr(_sending, 'parts', None)
        if parts is None:
            _enqueue(self, None, None, [part])  # A reply, not a topic.
        else:
            parts.append((self, part))

    async def drain(self):
        from tornado.websocket import WebSocketClosedError
        try:
            while True:
                for part in await self.fresh_queue.get():
                    await self.write_message(*part)
        except (WebSocketClosedError, asyncio.CancelledError):
            pass

    handler.open = open_
    handler.send_message = send_message
    handler._drain_write_queue = drain
    # Level 1: on robot data nearly as small as higher ones, and quicker.
    handler.get_compression_options = lambda self: {
        'compression_level': 1, 'mem_level': 8}
    protocol = rosbridge_protocol.RosbridgeProtocol
    protocol.rosbridge_capabilities = tuple(
        FastSubscribe if c is Subscribe else c
        for c in protocol.rosbridge_capabilities)


def main():
    install()
    script = os.path.join(get_package_prefix('rosbridge_server'), 'lib',
                          'rosbridge_server', 'rosbridge_websocket.py')
    sys.argv[0] = script
    runpy.run_path(script, run_name='__main__')


if __name__ == '__main__':
    main()
