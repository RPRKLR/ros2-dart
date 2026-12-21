import 'dart:convert';

import 'package:meta/meta.dart';

import '../client.dart';
import '../messages/conversions.dart';
import '../messages/service.dart' show ServiceCallException;

/// A topic name paired with its ROS type.
@immutable
final class TopicInfo {
  const TopicInfo(this.name, this.type);
  final String name;
  final String type;

  @override
  bool operator ==(Object other) =>
      other is TopicInfo && other.name == name && other.type == type;
  @override
  int get hashCode => Object.hash(name, type);
  @override
  String toString() => '$name [$type]';
}

/// What a node publishes, subscribes to and serves.
@immutable
final class NodeInfo {
  const NodeInfo({
    required this.name,
    required this.publishing,
    required this.subscribing,
    required this.services,
  });

  final String name;
  final List<String> publishing;
  final List<String> subscribing;
  final List<String> services;

  @override
  String toString() => 'NodeInfo($name, ${publishing.length} pub, '
      '${subscribing.length} sub, ${services.length} srv)';
}

/// What a bridge can do, as reported by its own `rosapi` node.
///
/// See [Ros2Introspection.probeBridge].
@immutable
final class BridgeInfo {
  const BridgeInfo({
    required this.rosVersion,
    required this.distro,
    required this.supportsActions,
  });

  /// Major ROS version the bridge is running against: 1 or 2.
  final int rosVersion;

  /// ROS distribution name, e.g. `humble`. Empty if the bridge did not say.
  final String distro;

  /// Whether ROS 2 actions can be used over this bridge.
  ///
  /// `send_action_goal` arrived in `rosbridge_suite` 2.0.0 (October 2024).
  /// An older bridge answers a goal with nothing at all — see
  /// [Ros2Introspection.probeBridge] for why this is worth knowing before
  /// the first goal rather than after.
  final bool supportsActions;

  @override
  bool operator ==(Object other) =>
      other is BridgeInfo &&
      other.rosVersion == rosVersion &&
      other.distro == distro &&
      other.supportsActions == supportsActions;

  @override
  int get hashCode => Object.hash(rosVersion, distro, supportsActions);

  @override
  String toString() => 'BridgeInfo(ROS $rosVersion $distro, '
      'actions: ${supportsActions ? 'yes' : 'no'})';
}

/// Live introspection of the ROS graph, via the `rosapi` node.
///
/// Every method here needs `rosapi` running — it ships with `rosbridge_suite`
/// and is started by `rosbridge_websocket_launch.xml`, so it is normally
/// present whenever rosbridge is.
///
/// Graph-wide queries are slow. `rosapi` fans out a service call to every node
/// and waits for all of them, so [listParams] in particular has been measured
/// at over 20 seconds on an idle graph — that is `rosapi`, not this client;
/// the same delay appears when calling it from `ros2 service call`. The
/// defaults here are set accordingly, and every method takes a [timeout].
/// Why a topic is, or is not, delivering; see `diagnoseTopic`.
enum TopicHealth {
  /// Messages are arriving.
  receiving,

  /// Nothing in the graph publishes or subscribes to the topic.
  noSuchTopic,

  /// The topic exists, but nothing publishes it.
  noPublisher,

  /// Something publishes it, as a different type than the one subscribed.
  typeMismatch,

  /// Something publishes it, as the subscribed type, and still nothing has
  /// arrived: most often a QoS mismatch (see `QosProfile.auto`), otherwise a
  /// publisher that is slow or has not published yet.
  silent,
}

/// The outcome of `diagnoseTopic`.
@immutable
final class TopicDiagnosis {
  const TopicDiagnosis({
    required this.topic,
    required this.health,
    this.publishers = const [],
    this.subscribedType,
    this.publishedType,
    this.bridgeDistro,
  });

  final String topic;
  final TopicHealth health;

  /// The nodes publishing [topic], when they were looked up.
  final List<String> publishers;

  /// The type this client subscribed with, if it named one.
  final String? subscribedType;

  /// The type the graph reports for the topic, if it has one.
  final String? publishedType;

  /// The ROS distro the bridge runs, looked up when [health] is
  /// [TopicHealth.silent]; `null` if it was not or could not be.
  final String? bridgeDistro;

  /// One sentence for a person, saying what is wrong and what to try.
  String get explanation => switch (health) {
        TopicHealth.receiving => 'Receiving.',
        TopicHealth.noSuchTopic => 'Nothing publishes or subscribes to '
            '$topic. Check the name and namespace.',
        TopicHealth.noPublisher => 'Nothing publishes $topic yet.',
        TopicHealth.typeMismatch => '$topic is published as $publishedType, '
            'but this client subscribed to it as $subscribedType; the bridge '
            'delivers nothing.',
        TopicHealth.silent => '${publishers.join(', ')} '
            '${publishers.length == 1 ? 'publishes' : 'publish'} $topic, '
            'but nothing has arrived. Most likely the QoS does not match '
            '(try QosProfile.auto), or the publisher has not published yet. '
            'It is also possible that the robot runs another ROS version than '
            'the bridge${bridgeDistro == null ? '' : ' ($bridgeDistro)'}: a '
            'type that changed between versions is never delivered.',
      };

  @override
  String toString() => 'TopicDiagnosis($topic: ${health.name})';
}

extension Ros2Introspection on Ros2Client {
  /// Says why [topic] is silent, or that it is not.
  ///
  /// Messages within [grace] mean [TopicHealth.receiving], answered at once
  /// from `statsFor` with no query. Otherwise it asks `rosapi` who publishes
  /// the topic and as what type, and tells apart a missing topic, no
  /// publisher, a type mismatch, and publishers whose messages do not arrive.
  /// [expectedType] defaults to the type this client subscribed with.
  ///
  /// Opt-in and on demand, because graph queries are slow on a busy robot;
  /// call it once a topic has been quiet for a while, not on every frame.
  Future<TopicDiagnosis> diagnoseTopic(
    String topic, {
    String? expectedType,
    Duration grace = const Duration(seconds: 3),
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final subscribed = expectedType ?? subscribedType(topic);
    final last = statsFor(topic)?.lastMessageAt;
    if (last != null && DateTime.now().difference(last) <= grace) {
      return TopicDiagnosis(
          topic: topic,
          health: TopicHealth.receiving,
          subscribedType: subscribed);
    }
    final results = await Future.wait([
      callServiceJson('/rosapi/publishers', {'topic': topic}, timeout: timeout),
      topicType(topic, timeout: timeout),
    ]);
    final publishers =
        _strings((results[0] as Map<String, Object?>)['publishers']);
    final published = results[1] as String?;
    final TopicHealth health;
    if (publishers.isEmpty) {
      health =
          published == null ? TopicHealth.noSuchTopic : TopicHealth.noPublisher;
    } else if (subscribed != null &&
        published != null &&
        !_sameType(subscribed, published)) {
      health = TopicHealth.typeMismatch;
    } else {
      health = TopicHealth.silent;
    }
    String? distro;
    if (health == TopicHealth.silent) {
      try {
        distro = await rosDistro(timeout: timeout);
      } on Exception {
        // Unanswered or refused: only a detail of the explanation.
      }
    }
    return TopicDiagnosis(
      topic: topic,
      health: health,
      bridgeDistro: distro == '' ? null : distro,
      publishers: publishers,
      subscribedType: subscribed,
      publishedType: published,
    );
  }

  /// `std_msgs/String` and `std_msgs/msg/String` name the same type.
  static bool _sameType(String a, String b) {
    String norm(String t) {
      final parts = t.split('/');
      return '${parts.first}/${parts.last}';
    }

    return norm(a) == norm(b);
  }

  /// Default timeout for graph-wide queries that fan out across every node.
  static const Duration graphQueryTimeout = Duration(seconds: 45);

  /// All advertised topics with their types.
  Future<List<TopicInfo>> listTopics(
      {Duration timeout = graphQueryTimeout}) async {
    final res =
        await callServiceJson('/rosapi/topics', const {}, timeout: timeout);
    final names = _strings(res['topics']);
    final types = _strings(res['types']);
    return [
      for (var i = 0; i < names.length; i++)
        TopicInfo(names[i], i < types.length ? types[i] : ''),
    ];
  }

  /// The ROS type of a single topic, or `null` if it is not advertised.
  Future<String?> topicType(String topic,
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson('/rosapi/topic_type', {'topic': topic},
        timeout: timeout);
    final type = res['type'];
    return (type is String && type.isNotEmpty) ? type : null;
  }

  /// Topics carrying [type], e.g. `sensor_msgs/msg/Image`.
  Future<List<String>> topicsForType(String type,
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson('/rosapi/topics_for_type', {'type': type},
        timeout: timeout);
    return _strings(res['topics']);
  }

  /// All node names in the graph.
  Future<List<String>> listNodes({Duration timeout = graphQueryTimeout}) async {
    final res =
        await callServiceJson('/rosapi/nodes', const {}, timeout: timeout);
    return _strings(res['nodes']);
  }

  /// Details for one node.
  Future<NodeInfo> nodeDetails(String node,
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson('/rosapi/node_details', {'node': node},
        timeout: timeout);
    return NodeInfo(
      name: node,
      publishing: _strings(res['publishing']),
      subscribing: _strings(res['subscribing']),
      services: _strings(res['services']),
    );
  }

  /// All advertised service names.
  Future<List<String>> listServices(
      {Duration timeout = graphQueryTimeout}) async {
    final res =
        await callServiceJson('/rosapi/services', const {}, timeout: timeout);
    return _strings(res['services']);
  }

  /// The type of a service, or `null` if unavailable.
  Future<String?> serviceType(String service,
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson(
        '/rosapi/service_type', {'service': service},
        timeout: timeout);
    final type = res['type'];
    return (type is String && type.isNotEmpty) ? type : null;
  }

  /// All action servers in the graph.
  ///
  /// Requires `rosbridge_suite` >= 2.0.0.
  Future<List<String>> listActionServers(
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson('/rosapi/action_servers', const {},
        timeout: timeout);
    return _strings(res['action_servers']);
  }

  /// Every interface type the robot knows about, e.g. `sensor_msgs/msg/Image`.
  Future<List<String>> listInterfaces(
      {Duration timeout = graphQueryTimeout}) async {
    final res =
        await callServiceJson('/rosapi/interfaces', const {}, timeout: timeout);
    return _strings(res['interfaces']);
  }

  /// Structured definitions of [type] and every type it contains.
  ///
  /// This is what makes generating from a live robot possible: no ROS install
  /// and no source tree, just a WebSocket. `rosapi` resolves nested types
  /// recursively, so one call returns the whole dependency closure.
  ///
  /// The result is raw `rosapi_msgs/msg/TypeDef` maps; `TypedefParser` in the
  /// codegen library turns them into the same definitions the `.msg` parser
  /// produces.
  ///
  /// **`rosapi` cannot describe a type with a bounded array, a bounded string
  /// or a `wstring`, and asking crashes the `rosapi` node.**
  /// `sequence<T, N>`, `string<N>` and `wstring` all make it raise an
  /// `AssertionError` that escapes its service callback, and the node exits.
  /// This call then times out, and every later `rosapi` request — every
  /// method in this extension, `probeBridge` and the parameter calls included
  /// — fails with "Service /rosapi/... does not exist" until rosbridge is
  /// relaunched. Do not point this at a robot in service for such a type;
  /// generate those packages from source instead. Verified against rosapi
  /// 2.0.8 on Humble with `shape_msgs/SolidPrimitive` and
  /// `example_interfaces/WString`.
  Future<List<Map<String, Object?>>> messageTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/message_details', type, timeout);

  /// Structured definitions of a service's request message.
  Future<List<Map<String, Object?>>> serviceRequestTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/service_request_details', type, timeout);

  /// Structured definitions of a service's response message.
  Future<List<Map<String, Object?>>> serviceResponseTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/service_response_details', type, timeout);

  /// Structured definitions of an action's goal message.
  Future<List<Map<String, Object?>>> actionGoalTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/action_goal_details', type, timeout);

  /// Structured definitions of an action's result message.
  Future<List<Map<String, Object?>>> actionResultTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/action_result_details', type, timeout);

  /// Structured definitions of an action's feedback message.
  Future<List<Map<String, Object?>>> actionFeedbackTypedefs(String type,
          {Duration timeout = graphQueryTimeout}) =>
      _typedefs('/rosapi/action_feedback_details', type, timeout);

  Future<List<Map<String, Object?>>> _typedefs(
      String service, String type, Duration timeout) async {
    final res =
        await callServiceJson(service, {'type': type}, timeout: timeout);
    final defs = res['typedefs'];
    if (defs is! List) return const [];
    return [
      for (final def in defs)
        if (def is Map) def.cast<String, Object?>(),
    ];
  }

  /// ROS distro reported by the robot, e.g. `humble`.
  Future<String> rosDistro(
      {Duration timeout = const Duration(seconds: 10)}) async {
    final res = await callServiceJson('/rosapi/get_ros_version', const {},
        timeout: timeout);
    return '${res['distro'] ?? ''}';
  }

  /// What this bridge supports, read from `rosapi` rather than assumed.
  ///
  /// Worth calling once at startup in any app that sends action goals. A
  /// bridge older than `rosbridge_suite` 2.0.0 does not implement
  /// `send_action_goal`, and rosbridge reports an unknown operation **on the
  /// robot's own console and nowhere else** — so [Ros2Client.sendGoal] simply
  /// never completes, and without a `timeout` it never fails either. One call
  /// here turns that into a message an operator can act on:
  ///
  /// ```dart
  /// final bridge = await ros.probeBridge();
  /// if (!bridge.supportsActions) {
  ///   // Tell the user to upgrade rosbridge_suite, and hide the nav UI.
  /// }
  /// ```
  ///
  /// [supportsActions] is decided by whether `rosapi` offers
  /// `/rosapi/action_servers`, which arrived in the same release. Deliberately
  /// **not** by calling that service: on a default-launched bridge
  /// `call_services_in_new_thread` is false and
  /// `default_call_service_timeout` is `0.0`, so calling a service that does
  /// not exist parks the bridge's only queue thread until the call's timeout,
  /// and every other request on the connection waits behind it. A diagnostic
  /// that stalls the link it is diagnosing is worse than the problem.
  /// `/rosapi/services` exists in every version, so asking it what exists is
  /// free of that.
  ///
  /// Needs `rosapi` running. `rosbridge_websocket_launch.xml` starts it, but a
  /// bare `ros2 run rosbridge_server rosbridge_websocket` does not, and then
  /// this throws a [ServiceCallException] on [timeout] like any other call.
  Future<BridgeInfo> probeBridge(
      {Duration timeout = const Duration(seconds: 10)}) async {
    final version = await callServiceJson('/rosapi/get_ros_version', const {},
        timeout: timeout);
    final services = await listServices(timeout: timeout);
    return BridgeInfo(
      rosVersion: switch (version['version']) {
        final int v => v,
        final num v => v.toInt(),
        _ => 0,
      },
      distro: '${version['distro'] ?? ''}',
      supportsActions: services.contains('/rosapi/action_servers'),
    );
  }

  // ------------------------------------------------------------- parameters

  /// Every known parameter, as `<node>:<param>`.
  ///
  /// Two caveats, both properties of `rosapi` rather than this client:
  ///
  ///  * it is **slow** — seconds, and 20+ on a busy graph, because `rosapi`
  ///    queries every node and waits for all of them;
  ///  * a bridge launched with a `params_glob` lists only the names it
  ///    matches. Without one, current rosbridge (2.0.8 on Humble, 2.7.1 on
  ///    Jazzy) lists them all.
  ///
  /// [getParam] and [setParam] need neither — they respond in milliseconds and
  /// work without a glob, so prefer them when you already know the name.
  Future<List<String>> listParams(
      {Duration timeout = graphQueryTimeout}) async {
    final res = await callServiceJson('/rosapi/get_param_names', const {},
        timeout: timeout);
    return _strings(res['names']);
  }

  /// Every parameter of [node] with its value, sorted by name: a `bool`,
  /// `int`, `double`, `String`, a list of one of those, or `null` for one
  /// declared without a value.
  ///
  /// Asks the node itself, in three calls, where [listParams] has `rosapi` ask
  /// every node in the graph. Works on a read-only client.
  ///
  /// Byte arrays are left out: rosbridge (2.7.1 and 4.2.1) cannot send one, and
  /// asked for it with others answers nothing at all.
  Future<Map<String, Object?>> nodeParameters(String node,
      {Duration timeout = const Duration(seconds: 10)}) async {
    final listed = await callServiceJson('$node/list_parameters', const {},
        type: 'rcl_interfaces/srv/ListParameters', timeout: timeout);
    var names = _strings((listed['result'] as Map?)?['names'])..sort();
    if (names.isEmpty) return const {};
    try {
      final res = await callServiceJson(
          '$node/get_parameter_types', {'names': names},
          type: 'rcl_interfaces/srv/GetParameterTypes', timeout: timeout);
      final types = Field.asBytes(res['types']);
      if (types.length == names.length) {
        names = [
          for (final (i, name) in names.indexed)
            if (types[i] != _byteArray) name,
        ];
      }
    } on ServiceCallException {
      // A bridge that allows only the other two; there may be none to skip.
    }
    if (names.isEmpty) return const {};
    final service = '$node/get_parameters';
    final got = await callServiceJson(service, {'names': names},
        type: 'rcl_interfaces/srv/GetParameters', timeout: timeout);
    final values = got['values'];
    // A node answers with nothing at all if any name is no longer declared.
    if (values is! List || values.length != names.length) {
      throw ServiceCallException(
          service, 'its parameters changed while they were being read');
    }
    return {
      for (final (i, value) in values.indexed)
        names[i]: _parameterValue((value as Map).cast()),
    };
  }

  /// `rcl_interfaces/ParameterType.PARAMETER_BYTE_ARRAY`.
  static const _byteArray = 5;

  /// The one field of an `rcl_interfaces/ParameterValue` its `type` names.
  static Object? _parameterValue(Map<String, Object?> value) =>
      switch (Field.intAt(value, 'type')) {
        1 => Field.boolAt(value, 'bool_value'),
        2 => Field.intAt(value, 'integer_value'),
        3 => Field.doubleAt(value, 'double_value'),
        4 => Field.stringAt(value, 'string_value'),
        6 => value['bool_array_value'],
        7 => value['integer_array_value'],
        8 => value['double_array_value'],
        9 => value['string_array_value'],
        _ => null,
      };

  /// Reads a parameter.
  ///
  /// ROS 2 parameters belong to a node, so [name] must be `<node>:<param>`,
  /// for example `/turtlesim:background_r`. Values come back JSON-encoded and
  /// are decoded here, so you get an `int`, `String`, `List`, etc.
  Future<Object?> getParam(String name,
      {Object? defaultValue,
      Duration timeout = const Duration(seconds: 10)}) async {
    _assertQualified(name, 'getParam');
    final res = await callServiceJson(
        '/rosapi/get_param',
        {
          'name': name,
          'default_value': defaultValue == null ? '' : jsonEncode(defaultValue),
        },
        timeout: timeout);
    if (res['successful'] == false) return defaultValue;
    return _decodeParam(res['value'], defaultValue);
  }

  /// Writes a parameter. [name] must be `<node>:<param>`.
  ///
  /// Returns `false` (with the reason on the [Ros2Client.status] stream) if the
  /// node rejected the write — read-only parameters are common.
  /// Returns whether the value actually took effect, by reading it back.
  ///
  /// **`rosapi/set_param` cannot report failure.** Its `.srv` response section
  /// is empty — there is no `successful` field — and `rosapi_node` swallows
  /// every error: a `ValueError` is caught and logged, a name blocked by
  /// `params_glob` returns early, and `call_set_parameters` runs inside
  /// `contextlib.suppress(Exception)` without inspecting the result. So the
  /// service answers identically whether the node exists, the parameter
  /// exists, the type matches, the value is in range, or none of the above.
  ///
  /// Reading the value back is the only way to know. Pass `verify: false` to
  /// skip it and get the old fire-and-forget behaviour, which always returns
  /// true — including when nothing happened.
  Future<bool> setParam(String name, Object? value,
      {bool verify = true,
      Duration timeout = const Duration(seconds: 10)}) async {
    _assertQualified(name, 'setParam');
    await callServiceJson(
        '/rosapi/set_param',
        {
          'name': name,
          'value': jsonEncode(value),
        },
        timeout: timeout);
    if (!verify) return true;

    // A sentinel default distinguishes "missing" from "equals what I set":
    // getParam returns the caller's default on any failure, so reusing `value`
    // as the default would report success for a parameter that does not exist.
    const missing = '\u0000ros2_client:absent';
    final readBack =
        await getParam(name, defaultValue: missing, timeout: timeout);
    if (readBack == missing) return false;
    return _paramEquals(readBack, value);
  }

  /// Compares a read-back parameter with what was written.
  ///
  /// Deliberately loose about numbers: a `1` written to a double parameter
  /// reads back as `1.0`, and that is a success, not a mismatch.
  static bool _paramEquals(Object? readBack, Object? written) {
    if (readBack is num && written is num) return readBack == written;
    if (readBack is List && written is List) {
      if (readBack.length != written.length) return false;
      for (var i = 0; i < readBack.length; i++) {
        if (!_paramEquals(readBack[i], written[i])) return false;
      }
      return true;
    }
    return readBack == written;
  }

  /// Whether a parameter exists. [name] must be `<node>:<param>`.
  Future<bool> hasParam(String name,
      {Duration timeout = const Duration(seconds: 10)}) async {
    _assertQualified(name, 'hasParam');
    final res = await callServiceJson('/rosapi/has_param', {'name': name},
        timeout: timeout);
    return res['exists'] == true;
  }

  void _assertQualified(String name, String method) {
    if (!name.contains(':')) {
      throw ArgumentError.value(
        name,
        'name',
        'ROS 2 parameters are node-scoped. $method expects "<node>:<param>", '
            'e.g. "/turtlesim:background_r". Use listParams() to discover '
            'valid names.',
      );
    }
  }

  static Object? _decodeParam(Object? raw, Object? fallback) {
    if (raw is! String || raw.isEmpty) return fallback;
    try {
      return jsonDecode(raw);
    } on FormatException {
      // rosapi returns bare strings unquoted for some parameter types.
      return raw;
    }
  }

  static List<String> _strings(Object? value) =>
      value is List ? value.map((e) => '$e').toList(growable: false) : const [];
}
