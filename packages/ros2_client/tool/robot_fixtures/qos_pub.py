"""Publishers with different QoS, for example/real_qos_auto_check.dart.

/qos/latched      transient-local, reliable; published once at start
/qos/best_effort  best-effort, volatile; 10 Hz
/qos/reliable     reliable, volatile; 10 Hz
/qos/late_latched transient-local, published once, 6 s after start: a
                  subscription made before it exists cannot get its message

/qos/diag         diagnostic_msgs/DiagnosticArray at 2 Hz; its `byte` level is
                  what rosbridge cannot send in CBOR

Each of the first three is also published as /qos/<name>_control, for the
fixed-profile controls: rosbridge keeps one subscription per topic across all
clients, so a control on the same topic would share auto's.
"""
import rclpy
from rclpy.qos import QoSProfile, DurabilityPolicy, ReliabilityPolicy
from diagnostic_msgs.msg import DiagnosticArray, DiagnosticStatus
from std_msgs.msg import String

rclpy.init()
node = rclpy.create_node('qos_pub')
latched = QoSProfile(depth=1, durability=DurabilityPolicy.TRANSIENT_LOCAL,
                     reliability=ReliabilityPolicy.RELIABLE)
best_effort = QoSProfile(depth=5, reliability=ReliabilityPolicy.BEST_EFFORT)
reliable = QoSProfile(depth=10)

keep = []
for suffix in ('', '_control'):
    pub = node.create_publisher(String, '/qos/latched' + suffix, latched)
    pub.publish(String(data='latched'))
    keep.append(pub)
    be = node.create_publisher(String, '/qos/best_effort' + suffix, best_effort)
    rel = node.create_publisher(String, '/qos/reliable' + suffix, reliable)
    node.create_timer(0.1, lambda be=be, rel=rel: (
        be.publish(String(data='be')), rel.publish(String(data='rel'))))
late = {}


def publish_late():
    if 'pub' in late:
        return
    late['pub'] = node.create_publisher(String, '/qos/late_latched', latched)
    late['pub'].publish(String(data='late'))


node.create_timer(6.0, publish_late)
diag = node.create_publisher(DiagnosticArray, '/qos/diag', 10)
node.create_timer(0.5, lambda: diag.publish(DiagnosticArray(
    status=[DiagnosticStatus(level=b'\x01', name='motor', message='warm')])))
rclpy.spin(node)
