#!/usr/bin/env python3
"""Checks of the bridge's send path. Run after sourcing ROS:
    python3 tool/test_fast_rosbridge.py
"""
import asyncio
import unittest
from unittest import mock

import numpy as np
from sensor_msgs.msg import PointCloud2, PointField

import fast_rosbridge
from fast_rosbridge import KEEP_OTHERS, FreshQueue, pack_cloud


def cloud(points, step=32):
    raw = np.random.default_rng(0).integers(
        0, 255, (len(points), step), dtype=np.uint8)
    raw[:, :12] = np.asarray(points, np.float32).view(np.uint8).reshape(-1, 12)
    raw[:, 16:20] = np.full((len(points), 1), 7, np.float32).view(np.uint8)
    names = [('x', 0), ('y', 4), ('z', 8), ('intensity', 16)]
    message = PointCloud2(
        height=1, width=len(points), point_step=step,
        row_step=step * len(points),
        fields=[PointField(name=n, offset=o, datatype=7, count=1)
                for n, o in names])
    message.data.frombytes(raw.tobytes())
    return message


class PackCloud(unittest.TestCase):
    def test_every_value_survives(self):
        points = [[1.5, -2.25, 0.125], [3, 4, float('nan')]]
        packed = pack_cloud(cloud(points))
        self.assertEqual((packed.point_step, packed.row_step), (16, 32))
        self.assertEqual([f.offset for f in packed.fields], [0, 4, 8, 12])
        values = np.frombuffer(packed.data, np.float32).reshape(2, 4)
        np.testing.assert_array_equal(values[:, :3], np.float32(points))
        np.testing.assert_array_equal(values[:, 3], [7, 7])

    def test_a_cloud_it_does_not_understand_is_left_alone(self):
        short = cloud([[1, 2, 3], [4, 5, 6]])
        short.width = 3
        organised = cloud([[1, 2, 3], [4, 5, 6]])
        organised.height, organised.width = 2, 1
        # What a filter publishes once the way is clear.
        empty = cloud(np.empty((0, 3)))
        for odd in (short, organised, empty):
            self.assertIs(pack_cloud(odd), odd)


class Queue(unittest.TestCase):
    def take(self, queue, n):
        async def run():
            return [await asyncio.wait_for(queue.get(), 1) for _ in range(n)]
        return asyncio.run(run())

    def test_only_the_newest_cloud_waits_but_all_tf(self):
        queue = FreshQueue()
        for i in range(5):
            queue.put('/cloud', 'PointCloud2', f'cloud{i}')
            queue.put('/tf', 'TFMessage', f'tf{i}')
        self.assertEqual(self.take(queue, 6),
                         ['tf0', 'tf1', 'tf2', 'tf3', 'tf4', 'cloud4'])

    def test_answers_go_first_and_topics_take_turns(self):
        queue = FreshQueue()
        for i in range(2):
            queue.put('/tf', 'TFMessage', f'tf{i}')
            queue.put('/rosout', 'Log', f'log{i}')
        queue.put(None, None, 'answer')
        self.assertEqual(self.take(queue, 5),
                         ['answer', 'tf0', 'log0', 'tf1', 'log1'])

    def test_a_grid_goes_before_its_patches_and_replaces_older_ones(self):
        queue = FreshQueue()
        for kind, item in (('OccupancyGrid', 'g0'), ('Update', 'p0'),
                           ('OccupancyGrid', 'g1'), ('Update', 'p1'),
                           ('Update', 'p2')):
            if kind == 'Update':
                queue.put('/map_updates', 'OccupancyGridUpdate', item)
            else:
                queue.put('/map', kind, item)
        self.assertEqual(self.take(queue, 3), ['g1', 'p1', 'p2'])

    def test_joints_of_different_drivers_all_arrive(self):
        queue = FreshQueue()
        for item in ('gripper', 'arm'):
            queue.put('/joint_states', 'JointState', item)
        self.assertEqual(self.take(queue, 2), ['gripper', 'arm'])

    def test_raw_bytes_count_as_their_type(self):
        subscriber = mock.Mock(msg_class=PointCloud2)
        with mock.patch.dict(fast_rosbridge.manager._subscribers,
                             {'/cloud': subscriber}):
            self.assertEqual(
                fast_rosbridge._kind_of('/cloud', b'raw'), 'PointCloud2')

    def test_a_flood_of_small_messages_cannot_starve_the_map(self):
        queue = FreshQueue()
        for i in range(KEEP_OTHERS * 2):
            queue.put('/tf', 'TFMessage', i)
        queue.put('/map', 'OccupancyGrid', 'map')
        taken = self.take(queue, KEEP_OTHERS + 1)
        self.assertIn('map', taken[:31])
        self.assertEqual(taken[0], KEEP_OTHERS)  # The oldest were dropped.


class Fragments(unittest.TestCase):
    def test_a_message_sent_in_pieces_waits_as_one(self):
        fast_rosbridge.install()
        handler = mock.Mock(fresh_queue=FreshQueue())
        handler.event_loop.call_soon_threadsafe = lambda f, *args: f(*args)
        send = fast_rosbridge.RosbridgeWebSocket.send_message

        def in_pieces(_, topic, message, *args):
            for piece in 'abc':
                send(handler, f'{message.message}{piece}')

        subscribe = object.__new__(fast_rosbridge.FastSubscribe)
        with mock.patch.object(fast_rosbridge.Subscribe, 'publish', in_pieces):
            # A str stands in for a message of a newest-only type.
            with mock.patch.object(fast_rosbridge, 'LATEST_ONLY', {'str'}):
                for text in ('old', 'new'):
                    subscribe.publish('/map', mock.Mock(message=text))
                send(handler, 'reply')

        async def drain():
            return [await handler.fresh_queue.get() for _ in range(2)]
        self.assertEqual(asyncio.run(drain()), [
            [('reply', False)],
            [('newa', False), ('newb', False), ('newc', False)]])


if __name__ == '__main__':
    unittest.main()
