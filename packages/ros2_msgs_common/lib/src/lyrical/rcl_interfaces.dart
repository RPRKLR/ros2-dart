// GENERATED CODE - DO NOT EDIT BY HAND.
//
// Regenerate with:
//   dart run ros2_client:generate --package rcl_interfaces

import 'dart:typed_data';

import 'package:ros2_client/codegen_support.dart';
import 'package:ros2_client/ros2_client.dart' as ros2;

/// Represents bounds and a step value for a floating point typed parameter.
///
/// `rcl_interfaces/msg/FloatingPointRange`
final class FloatingPointRange implements RosMessage {
  const FloatingPointRange({
    this.fromValue = 0,
    this.toValue = 0,
    this.step = 0,
  });

  factory FloatingPointRange.fromJson(Map<String, Object?> json) =>
      FloatingPointRange(
        fromValue: Field.doubleAt(json, 'from_value'),
        toValue: Field.doubleAt(json, 'to_value'),
        step: Field.doubleAt(json, 'step'),
      );

  final double fromValue;
  final double toValue;
  final double step;

  @override
  String get rosType => 'rcl_interfaces/msg/FloatingPointRange';

  @override
  Map<String, Object?> toJson() => {
        'from_value': fromValue,
        'to_value': toValue,
        'step': step,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FloatingPointRange &&
          other.fromValue == fromValue &&
          other.toValue == toValue &&
          other.step == step);

  @override
  int get hashCode => Object.hashAll([
        fromValue,
        toValue,
        step,
      ]);

  @override
  String toString() => 'FloatingPointRange(${toJson()})';
}

/// Represents bounds and a step value for an integer typed parameter.
///
/// `rcl_interfaces/msg/IntegerRange`
final class IntegerRange implements RosMessage {
  const IntegerRange({
    this.fromValue = 0,
    this.toValue = 0,
    this.step = 0,
  });

  factory IntegerRange.fromJson(Map<String, Object?> json) => IntegerRange(
        fromValue: Field.intAt(json, 'from_value'),
        toValue: Field.intAt(json, 'to_value'),
        step: Field.intAt(json, 'step'),
      );

  final int fromValue;
  final int toValue;
  final int step;

  @override
  String get rosType => 'rcl_interfaces/msg/IntegerRange';

  @override
  Map<String, Object?> toJson() => {
        'from_value': fromValue,
        'to_value': toValue,
        'step': Field.encodeUint64(step),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IntegerRange &&
          other.fromValue == fromValue &&
          other.toValue == toValue &&
          other.step == step);

  @override
  int get hashCode => Object.hashAll([
        fromValue,
        toValue,
        step,
      ]);

  @override
  String toString() => 'IntegerRange(${toJson()})';
}

/// The resulting parameters under the given prefixes.
///
/// `rcl_interfaces/msg/ListParametersResult`
final class ListParametersResult implements RosMessage {
  const ListParametersResult({
    this.names = const [],
    this.prefixes = const [],
  });

  factory ListParametersResult.fromJson(Map<String, Object?> json) =>
      ListParametersResult(
        names: Field.asStringList(json['names']),
        prefixes: Field.asStringList(json['prefixes']),
      );

  final List<String> names;
  final List<String> prefixes;

  @override
  String get rosType => 'rcl_interfaces/msg/ListParametersResult';

  @override
  Map<String, Object?> toJson() => {
        'names': names,
        'prefixes': prefixes,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListParametersResult &&
          _listEquals(other.names, names) &&
          _listEquals(other.prefixes, prefixes));

  @override
  int get hashCode => Object.hashAll([
        ...names,
        ...prefixes,
      ]);

  @override
  String toString() => 'ListParametersResult(${toJson()})';
}

/// #
/// # Severity level constants
/// #
/// # These logging levels follow the Python Standard
/// # https://docs.python.org/3/library/logging.html#logging-levels
/// # And are implemented in rcutils as well
/// # https://github.com/ros2/rcutils/blob/35f29850064e0c33a4063cbc947ebbfeada11dba/include/rcutils/logging.h#L164-L172
/// # This leaves space for other standard logging levels to be inserted in the middle in the future,
/// # as well as custom user defined levels.
/// # Since there are several other logging enumeration standard for different implementations,
/// # other logging implementations may need to provide level mappings to match their internal implementations.
/// #
///
/// `rcl_interfaces/msg/Log`
final class Log implements RosMessage {
  Log({
    ros2.RosTime? stamp,
    this.level = 0,
    this.name = '',
    this.msg = '',
    this.file = '',
    this.function = '',
    this.line = 0,
  }) : stamp = stamp ?? ros2.RosTime();

  factory Log.fromJson(Map<String, Object?> json) => Log(
        stamp: Field.asMessage(json['stamp'], ros2.RosTime.fromJson),
        level: Field.intAt(json, 'level'),
        name: Field.stringAt(json, 'name'),
        msg: Field.stringAt(json, 'msg'),
        file: Field.stringAt(json, 'file'),
        function: Field.stringAt(json, 'function'),
        line: Field.intAt(json, 'line'),
      );

  static const int debug = 10;
  static const int info = 20;
  static const int warn = 30;
  static const int error = 40;
  static const int fatal = 50;

  final ros2.RosTime stamp;
  final int level;
  final String name;
  final String msg;
  final String file;
  final String function;
  final int line;

  @override
  String get rosType => 'rcl_interfaces/msg/Log';

  @override
  Map<String, Object?> toJson() => {
        'stamp': stamp.toJson(),
        'level': level,
        'name': name,
        'msg': msg,
        'file': file,
        'function': function,
        'line': line,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Log &&
          other.stamp == stamp &&
          other.level == level &&
          other.name == name &&
          other.msg == msg &&
          other.file == file &&
          other.function == function &&
          other.line == line);

  @override
  int get hashCode => Object.hashAll([
        stamp,
        level,
        name,
        msg,
        file,
        function,
        line,
      ]);

  @override
  String toString() => 'Log(${toJson()})';
}

/// All available logger levels; these correspond to the enum in rcutils/logger.h
///
/// `rcl_interfaces/msg/LoggerLevel`
final class LoggerLevel implements RosMessage {
  const LoggerLevel({
    this.name = '',
    this.level = 0,
  });

  factory LoggerLevel.fromJson(Map<String, Object?> json) => LoggerLevel(
        name: Field.stringAt(json, 'name'),
        level: Field.intAt(json, 'level'),
      );

  static const int logLevelUnknown = 0;
  static const int logLevelDebug = 10;
  static const int logLevelInfo = 20;
  static const int logLevelWarn = 30;
  static const int logLevelError = 40;
  static const int logLevelFatal = 50;

  final String name;
  final int level;

  @override
  String get rosType => 'rcl_interfaces/msg/LoggerLevel';

  @override
  Map<String, Object?> toJson() => {
        'name': name,
        'level': level,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LoggerLevel && other.name == name && other.level == level);

  @override
  int get hashCode => Object.hashAll([
        name,
        level,
      ]);

  @override
  String toString() => 'LoggerLevel(${toJson()})';
}

/// This is the message to communicate a parameter. It is an open struct with an enum in
/// the descriptor to select which value is active.
///
/// `rcl_interfaces/msg/Parameter`
final class Parameter implements RosMessage {
  Parameter({
    this.name = '',
    ParameterValue? value,
  }) : value = value ?? ParameterValue();

  factory Parameter.fromJson(Map<String, Object?> json) => Parameter(
        name: Field.stringAt(json, 'name'),
        value: Field.asMessage(json['value'], ParameterValue.fromJson),
      );

  final String name;
  final ParameterValue value;

  @override
  String get rosType => 'rcl_interfaces/msg/Parameter';

  @override
  Map<String, Object?> toJson() => {
        'name': name,
        'value': value.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Parameter && other.name == name && other.value == value);

  @override
  int get hashCode => Object.hashAll([
        name,
        value,
      ]);

  @override
  String toString() => 'Parameter(${toJson()})';
}

/// This is the message to communicate a parameter's descriptor.
///
/// `rcl_interfaces/msg/ParameterDescriptor`
final class ParameterDescriptor implements RosMessage {
  const ParameterDescriptor({
    this.name = '',
    this.type = 0,
    this.description = '',
    this.additionalConstraints = '',
    this.readOnly = false,
    this.dynamicTyping = false,
    this.floatingPointRange = const [],
    this.integerRange = const [],
  });

  factory ParameterDescriptor.fromJson(Map<String, Object?> json) =>
      ParameterDescriptor(
        name: Field.stringAt(json, 'name'),
        type: Field.intAt(json, 'type'),
        description: Field.stringAt(json, 'description'),
        additionalConstraints: Field.stringAt(json, 'additional_constraints'),
        readOnly: Field.boolAt(json, 'read_only', false),
        dynamicTyping: Field.boolAt(json, 'dynamic_typing', false),
        floatingPointRange: Field.asList<FloatingPointRange>(
            json['floating_point_range'], FloatingPointRange.fromJson),
        integerRange: Field.asList<IntegerRange>(
            json['integer_range'], IntegerRange.fromJson),
      );

  final String name;
  final int type;
  final String description;
  final String additionalConstraints;
  final bool readOnly;
  final bool dynamicTyping;

  /// At most 1 elements.
  final List<FloatingPointRange> floatingPointRange;

  /// At most 1 elements.
  final List<IntegerRange> integerRange;

  @override
  String get rosType => 'rcl_interfaces/msg/ParameterDescriptor';

  @override
  Map<String, Object?> toJson() => {
        'name': name,
        'type': type,
        'description': description,
        'additional_constraints': additionalConstraints,
        'read_only': readOnly,
        'dynamic_typing': dynamicTyping,
        'floating_point_range': floatingPointRange
            .map((FloatingPointRange e) => e.toJson())
            .toList(),
        'integer_range':
            integerRange.map((IntegerRange e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParameterDescriptor &&
          other.name == name &&
          other.type == type &&
          other.description == description &&
          other.additionalConstraints == additionalConstraints &&
          other.readOnly == readOnly &&
          other.dynamicTyping == dynamicTyping &&
          _listEquals(other.floatingPointRange, floatingPointRange) &&
          _listEquals(other.integerRange, integerRange));

  @override
  int get hashCode => Object.hashAll([
        name,
        type,
        description,
        additionalConstraints,
        readOnly,
        dynamicTyping,
        ...floatingPointRange,
        ...integerRange,
      ]);

  @override
  String toString() => 'ParameterDescriptor(${toJson()})';
}

/// This message contains a parameter event.
/// Because the parameter event was an atomic update, a specific parameter name
/// can only be in one of the three sets.
///
/// `rcl_interfaces/msg/ParameterEvent`
final class ParameterEvent implements RosMessage {
  ParameterEvent({
    ros2.RosTime? stamp,
    this.node = '',
    this.newParameters = const [],
    this.changedParameters = const [],
    this.deletedParameters = const [],
  }) : stamp = stamp ?? ros2.RosTime();

  factory ParameterEvent.fromJson(Map<String, Object?> json) => ParameterEvent(
        stamp: Field.asMessage(json['stamp'], ros2.RosTime.fromJson),
        node: Field.stringAt(json, 'node'),
        newParameters:
            Field.asList<Parameter>(json['new_parameters'], Parameter.fromJson),
        changedParameters: Field.asList<Parameter>(
            json['changed_parameters'], Parameter.fromJson),
        deletedParameters: Field.asList<Parameter>(
            json['deleted_parameters'], Parameter.fromJson),
      );

  final ros2.RosTime stamp;
  final String node;
  final List<Parameter> newParameters;
  final List<Parameter> changedParameters;
  final List<Parameter> deletedParameters;

  @override
  String get rosType => 'rcl_interfaces/msg/ParameterEvent';

  @override
  Map<String, Object?> toJson() => {
        'stamp': stamp.toJson(),
        'node': node,
        'new_parameters':
            newParameters.map((Parameter e) => e.toJson()).toList(),
        'changed_parameters':
            changedParameters.map((Parameter e) => e.toJson()).toList(),
        'deleted_parameters':
            deletedParameters.map((Parameter e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParameterEvent &&
          other.stamp == stamp &&
          other.node == node &&
          _listEquals(other.newParameters, newParameters) &&
          _listEquals(other.changedParameters, changedParameters) &&
          _listEquals(other.deletedParameters, deletedParameters));

  @override
  int get hashCode => Object.hashAll([
        stamp,
        node,
        ...newParameters,
        ...changedParameters,
        ...deletedParameters,
      ]);

  @override
  String toString() => 'ParameterEvent(${toJson()})';
}

/// This message contains descriptors of a parameter event.
/// It was an atomic update.
/// A specific parameter name can only be in one of the three sets.
///
/// `rcl_interfaces/msg/ParameterEventDescriptors`
final class ParameterEventDescriptors implements RosMessage {
  const ParameterEventDescriptors({
    this.newParameters = const [],
    this.changedParameters = const [],
    this.deletedParameters = const [],
  });

  factory ParameterEventDescriptors.fromJson(Map<String, Object?> json) =>
      ParameterEventDescriptors(
        newParameters: Field.asList<ParameterDescriptor>(
            json['new_parameters'], ParameterDescriptor.fromJson),
        changedParameters: Field.asList<ParameterDescriptor>(
            json['changed_parameters'], ParameterDescriptor.fromJson),
        deletedParameters: Field.asList<ParameterDescriptor>(
            json['deleted_parameters'], ParameterDescriptor.fromJson),
      );

  final List<ParameterDescriptor> newParameters;
  final List<ParameterDescriptor> changedParameters;
  final List<ParameterDescriptor> deletedParameters;

  @override
  String get rosType => 'rcl_interfaces/msg/ParameterEventDescriptors';

  @override
  Map<String, Object?> toJson() => {
        'new_parameters':
            newParameters.map((ParameterDescriptor e) => e.toJson()).toList(),
        'changed_parameters': changedParameters
            .map((ParameterDescriptor e) => e.toJson())
            .toList(),
        'deleted_parameters': deletedParameters
            .map((ParameterDescriptor e) => e.toJson())
            .toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParameterEventDescriptors &&
          _listEquals(other.newParameters, newParameters) &&
          _listEquals(other.changedParameters, changedParameters) &&
          _listEquals(other.deletedParameters, deletedParameters));

  @override
  int get hashCode => Object.hashAll([
        ...newParameters,
        ...changedParameters,
        ...deletedParameters,
      ]);

  @override
  String toString() => 'ParameterEventDescriptors(${toJson()})';
}

/// These types correspond to the value that is set in the ParameterValue message.
///
/// `rcl_interfaces/msg/ParameterType`
final class ParameterType implements RosMessage {
  const ParameterType();

  factory ParameterType.fromJson(Map<String, Object?> json) => ParameterType();

  static const int parameterNotSet = 0;
  static const int parameterBool = 1;
  static const int parameterInteger = 2;
  static const int parameterDouble = 3;
  static const int parameterString = 4;
  static const int parameterByteArray = 5;
  static const int parameterBoolArray = 6;
  static const int parameterIntegerArray = 7;
  static const int parameterDoubleArray = 8;
  static const int parameterStringArray = 9;

  @override
  String get rosType => 'rcl_interfaces/msg/ParameterType';

  @override
  Map<String, Object?> toJson() => {};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ParameterType;

  @override
  int get hashCode => Object.hashAll([]);

  @override
  String toString() => 'ParameterType(${toJson()})';
}

/// Used to determine which of the next *_value fields are set.
/// ParameterType.PARAMETER_NOT_SET indicates that the parameter was not set
/// (if gotten) or is uninitialized.
/// Values are enumerated in `ParameterType.msg`.
///
/// `rcl_interfaces/msg/ParameterValue`
final class ParameterValue implements RosMessage {
  ParameterValue({
    this.type = 0,
    this.boolValue = false,
    this.integerValue = 0,
    this.doubleValue = 0,
    this.stringValue = '',
    Uint8List? byteArrayValue,
    this.boolArrayValue = const [],
    Int64List? integerArrayValue,
    Float64List? doubleArrayValue,
    this.stringArrayValue = const [],
  })  : byteArrayValue = byteArrayValue ?? Uint8List(0),
        integerArrayValue = integerArrayValue ?? Int64List(0),
        doubleArrayValue = doubleArrayValue ?? Float64List(0);

  factory ParameterValue.fromJson(Map<String, Object?> json) => ParameterValue(
        type: Field.intAt(json, 'type'),
        boolValue: Field.boolAt(json, 'bool_value'),
        integerValue: Field.intAt(json, 'integer_value'),
        doubleValue: Field.doubleAt(json, 'double_value'),
        stringValue: Field.stringAt(json, 'string_value'),
        byteArrayValue: json['byte_array_value'] == null
            ? null
            : Field.asBytes(json['byte_array_value']),
        boolArrayValue: Field.asBoolList(json['bool_array_value']),
        integerArrayValue: json['integer_array_value'] == null
            ? null
            : Field.asInt64List(json['integer_array_value']),
        doubleArrayValue: json['double_array_value'] == null
            ? null
            : Field.asFloat64List(json['double_array_value']),
        stringArrayValue: Field.asStringList(json['string_array_value']),
      );

  final int type;
  final bool boolValue;
  final int integerValue;
  final double doubleValue;
  final String stringValue;
  final Uint8List byteArrayValue;
  final List<bool> boolArrayValue;
  final Int64List integerArrayValue;
  final Float64List doubleArrayValue;
  final List<String> stringArrayValue;

  @override
  String get rosType => 'rcl_interfaces/msg/ParameterValue';

  @override
  Map<String, Object?> toJson() => {
        'type': type,
        'bool_value': boolValue,
        'integer_value': integerValue,
        'double_value': doubleValue,
        'string_value': stringValue,
        'byte_array_value': Field.encodeNumbers(byteArrayValue),
        'bool_array_value': boolArrayValue,
        'integer_array_value': Field.encodeNumbers(integerArrayValue),
        'double_array_value': Field.encodeNumbers(doubleArrayValue),
        'string_array_value': stringArrayValue,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ParameterValue &&
          other.type == type &&
          other.boolValue == boolValue &&
          other.integerValue == integerValue &&
          other.doubleValue == doubleValue &&
          other.stringValue == stringValue &&
          _listEquals(other.byteArrayValue, byteArrayValue) &&
          _listEquals(other.boolArrayValue, boolArrayValue) &&
          _listEquals(other.integerArrayValue, integerArrayValue) &&
          _listEquals(other.doubleArrayValue, doubleArrayValue) &&
          _listEquals(other.stringArrayValue, stringArrayValue));

  @override
  int get hashCode => Object.hashAll([
        type,
        boolValue,
        integerValue,
        doubleValue,
        stringValue,
        ...byteArrayValue,
        ...boolArrayValue,
        ...integerArrayValue,
        ...doubleArrayValue,
        ...stringArrayValue,
      ]);

  @override
  String toString() => 'ParameterValue(${toJson()})';
}

/// True when succeed, false when failed.
///
/// `rcl_interfaces/msg/SetLoggerLevelsResult`
final class SetLoggerLevelsResult implements RosMessage {
  const SetLoggerLevelsResult({
    this.successful = false,
    this.reason = '',
  });

  factory SetLoggerLevelsResult.fromJson(Map<String, Object?> json) =>
      SetLoggerLevelsResult(
        successful: Field.boolAt(json, 'successful'),
        reason: Field.stringAt(json, 'reason'),
      );

  final bool successful;
  final String reason;

  @override
  String get rosType => 'rcl_interfaces/msg/SetLoggerLevelsResult';

  @override
  Map<String, Object?> toJson() => {
        'successful': successful,
        'reason': reason,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetLoggerLevelsResult &&
          other.successful == successful &&
          other.reason == reason);

  @override
  int get hashCode => Object.hashAll([
        successful,
        reason,
      ]);

  @override
  String toString() => 'SetLoggerLevelsResult(${toJson()})';
}

/// A true value of the same index indicates that the parameter was set
/// successfully. A false value indicates the change was rejected.
///
/// `rcl_interfaces/msg/SetParametersResult`
final class SetParametersResult implements RosMessage {
  const SetParametersResult({
    this.successful = false,
    this.reason = '',
  });

  factory SetParametersResult.fromJson(Map<String, Object?> json) =>
      SetParametersResult(
        successful: Field.boolAt(json, 'successful'),
        reason: Field.stringAt(json, 'reason'),
      );

  final bool successful;
  final String reason;

  @override
  String get rosType => 'rcl_interfaces/msg/SetParametersResult';

  @override
  Map<String, Object?> toJson() => {
        'successful': successful,
        'reason': reason,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetParametersResult &&
          other.successful == successful &&
          other.reason == reason);

  @override
  int get hashCode => Object.hashAll([
        successful,
        reason,
      ]);

  @override
  String toString() => 'SetParametersResult(${toJson()})';
}

/// A list of parameters of which to get the descriptor.
///
/// `rcl_interfaces/msg/DescribeParameters_Request`
final class DescribeParametersRequest implements RosMessage {
  const DescribeParametersRequest({
    this.names = const [],
  });

  factory DescribeParametersRequest.fromJson(Map<String, Object?> json) =>
      DescribeParametersRequest(
        names: Field.asStringList(json['names']),
      );

  final List<String> names;

  @override
  String get rosType => 'rcl_interfaces/msg/DescribeParameters_Request';

  @override
  Map<String, Object?> toJson() => {
        'names': names,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DescribeParametersRequest && _listEquals(other.names, names));

  @override
  int get hashCode => Object.hashAll([
        ...names,
      ]);

  @override
  String toString() => 'DescribeParametersRequest(${toJson()})';
}

/// A list of the descriptors of all parameters requested in the same order
/// as they were requested. This list has the same length as the list of
/// parameters requested.
///
/// `rcl_interfaces/msg/DescribeParameters_Response`
final class DescribeParametersResponse implements RosMessage {
  const DescribeParametersResponse({
    this.descriptors = const [],
  });

  factory DescribeParametersResponse.fromJson(Map<String, Object?> json) =>
      DescribeParametersResponse(
        descriptors: Field.asList<ParameterDescriptor>(
            json['descriptors'], ParameterDescriptor.fromJson),
      );

  final List<ParameterDescriptor> descriptors;

  @override
  String get rosType => 'rcl_interfaces/msg/DescribeParameters_Response';

  @override
  Map<String, Object?> toJson() => {
        'descriptors':
            descriptors.map((ParameterDescriptor e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DescribeParametersResponse &&
          _listEquals(other.descriptors, descriptors));

  @override
  int get hashCode => Object.hashAll([
        ...descriptors,
      ]);

  @override
  String toString() => 'DescribeParametersResponse(${toJson()})';
}

/// A list of logger names to get.
///
/// `rcl_interfaces/msg/GetLoggerLevels_Request`
final class GetLoggerLevelsRequest implements RosMessage {
  const GetLoggerLevelsRequest({
    this.names = const [],
  });

  factory GetLoggerLevelsRequest.fromJson(Map<String, Object?> json) =>
      GetLoggerLevelsRequest(
        names: Field.asStringList(json['names']),
      );

  final List<String> names;

  @override
  String get rosType => 'rcl_interfaces/msg/GetLoggerLevels_Request';

  @override
  Map<String, Object?> toJson() => {
        'names': names,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetLoggerLevelsRequest && _listEquals(other.names, names));

  @override
  int get hashCode => Object.hashAll([
        ...names,
      ]);

  @override
  String toString() => 'GetLoggerLevelsRequest(${toJson()})';
}

/// List of logger levels which is the same order as the provided names. If a
/// logger was not yet set, the value will have 'unknown' as the value.
///
/// `rcl_interfaces/msg/GetLoggerLevels_Response`
final class GetLoggerLevelsResponse implements RosMessage {
  const GetLoggerLevelsResponse({
    this.levels = const [],
  });

  factory GetLoggerLevelsResponse.fromJson(Map<String, Object?> json) =>
      GetLoggerLevelsResponse(
        levels: Field.asList<LoggerLevel>(json['levels'], LoggerLevel.fromJson),
      );

  final List<LoggerLevel> levels;

  @override
  String get rosType => 'rcl_interfaces/msg/GetLoggerLevels_Response';

  @override
  Map<String, Object?> toJson() => {
        'levels': levels.map((LoggerLevel e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetLoggerLevelsResponse && _listEquals(other.levels, levels));

  @override
  int get hashCode => Object.hashAll([
        ...levels,
      ]);

  @override
  String toString() => 'GetLoggerLevelsResponse(${toJson()})';
}

/// A list of parameter names.
/// TODO(wjwwood): link to parameter naming rules.
///
/// `rcl_interfaces/msg/GetParameterTypes_Request`
final class GetParameterTypesRequest implements RosMessage {
  const GetParameterTypesRequest({
    this.names = const [],
  });

  factory GetParameterTypesRequest.fromJson(Map<String, Object?> json) =>
      GetParameterTypesRequest(
        names: Field.asStringList(json['names']),
      );

  final List<String> names;

  @override
  String get rosType => 'rcl_interfaces/msg/GetParameterTypes_Request';

  @override
  Map<String, Object?> toJson() => {
        'names': names,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetParameterTypesRequest && _listEquals(other.names, names));

  @override
  int get hashCode => Object.hashAll([
        ...names,
      ]);

  @override
  String toString() => 'GetParameterTypesRequest(${toJson()})';
}

/// List of types which is the same length and order as the provided names.
///
/// The type enum is defined in ParameterType.msg. ParameterType.PARAMETER_NOT_SET
/// indicates that the parameter is not currently set.
///
/// `rcl_interfaces/msg/GetParameterTypes_Response`
final class GetParameterTypesResponse implements RosMessage {
  GetParameterTypesResponse({
    Uint8List? types,
  }) : types = types ?? Uint8List(0);

  factory GetParameterTypesResponse.fromJson(Map<String, Object?> json) =>
      GetParameterTypesResponse(
        types: json['types'] == null ? null : Field.asBytes(json['types']),
      );

  final Uint8List types;

  @override
  String get rosType => 'rcl_interfaces/msg/GetParameterTypes_Response';

  @override
  Map<String, Object?> toJson() => {
        'types': Field.encodeBytes(types),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetParameterTypesResponse && _listEquals(other.types, types));

  @override
  int get hashCode => Object.hashAll([
        ...types,
      ]);

  @override
  String toString() => 'GetParameterTypesResponse(${toJson()})';
}

/// TODO(wjwwood): Decide on the rules for grouping, nodes, and parameter "names"
/// in general, then link to that.
///
/// For more information about parameters and naming rules, see:
/// https://design.ros2.org/articles/ros_parameters.html
/// https://github.com/ros2/design/pull/241
///
/// `rcl_interfaces/msg/GetParameters_Request`
final class GetParametersRequest implements RosMessage {
  const GetParametersRequest({
    this.names = const [],
  });

  factory GetParametersRequest.fromJson(Map<String, Object?> json) =>
      GetParametersRequest(
        names: Field.asStringList(json['names']),
      );

  final List<String> names;

  @override
  String get rosType => 'rcl_interfaces/msg/GetParameters_Request';

  @override
  Map<String, Object?> toJson() => {
        'names': names,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetParametersRequest && _listEquals(other.names, names));

  @override
  int get hashCode => Object.hashAll([
        ...names,
      ]);

  @override
  String toString() => 'GetParametersRequest(${toJson()})';
}

/// List of values which is the same length and order as the provided names. If a
/// parameter was not yet set, the value will have PARAMETER_NOT_SET as the
/// type.
///
/// `rcl_interfaces/msg/GetParameters_Response`
final class GetParametersResponse implements RosMessage {
  const GetParametersResponse({
    this.values = const [],
  });

  factory GetParametersResponse.fromJson(Map<String, Object?> json) =>
      GetParametersResponse(
        values: Field.asList<ParameterValue>(
            json['values'], ParameterValue.fromJson),
      );

  final List<ParameterValue> values;

  @override
  String get rosType => 'rcl_interfaces/msg/GetParameters_Response';

  @override
  Map<String, Object?> toJson() => {
        'values': values.map((ParameterValue e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetParametersResponse && _listEquals(other.values, values));

  @override
  int get hashCode => Object.hashAll([
        ...values,
      ]);

  @override
  String toString() => 'GetParametersResponse(${toJson()})';
}

/// Recursively get parameters with unlimited depth.
///
/// `rcl_interfaces/msg/ListParameters_Request`
final class ListParametersRequest implements RosMessage {
  const ListParametersRequest({
    this.prefixes = const [],
    this.depth = 0,
  });

  factory ListParametersRequest.fromJson(Map<String, Object?> json) =>
      ListParametersRequest(
        prefixes: Field.asStringList(json['prefixes']),
        depth: Field.intAt(json, 'depth'),
      );

  static const int depthRecursive = 0;

  final List<String> prefixes;
  final int depth;

  @override
  String get rosType => 'rcl_interfaces/msg/ListParameters_Request';

  @override
  Map<String, Object?> toJson() => {
        'prefixes': prefixes,
        'depth': Field.encodeUint64(depth),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListParametersRequest &&
          _listEquals(other.prefixes, prefixes) &&
          other.depth == depth);

  @override
  int get hashCode => Object.hashAll([
        ...prefixes,
        depth,
      ]);

  @override
  String toString() => 'ListParametersRequest(${toJson()})';
}

/// The list of parameter names and their prefixes.
///
/// `rcl_interfaces/msg/ListParameters_Response`
final class ListParametersResponse implements RosMessage {
  ListParametersResponse({
    ListParametersResult? result,
  }) : result = result ?? ListParametersResult();

  factory ListParametersResponse.fromJson(Map<String, Object?> json) =>
      ListParametersResponse(
        result: Field.asMessage(json['result'], ListParametersResult.fromJson),
      );

  final ListParametersResult result;

  @override
  String get rosType => 'rcl_interfaces/msg/ListParameters_Response';

  @override
  Map<String, Object?> toJson() => {
        'result': result.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ListParametersResponse && other.result == result);

  @override
  int get hashCode => Object.hashAll([
        result,
      ]);

  @override
  String toString() => 'ListParametersResponse(${toJson()})';
}

/// A list of loggers to set.
///
/// `rcl_interfaces/msg/SetLoggerLevels_Request`
final class SetLoggerLevelsRequest implements RosMessage {
  const SetLoggerLevelsRequest({
    this.levels = const [],
  });

  factory SetLoggerLevelsRequest.fromJson(Map<String, Object?> json) =>
      SetLoggerLevelsRequest(
        levels: Field.asList<LoggerLevel>(json['levels'], LoggerLevel.fromJson),
      );

  final List<LoggerLevel> levels;

  @override
  String get rosType => 'rcl_interfaces/msg/SetLoggerLevels_Request';

  @override
  Map<String, Object?> toJson() => {
        'levels': levels.map((LoggerLevel e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetLoggerLevelsRequest && _listEquals(other.levels, levels));

  @override
  int get hashCode => Object.hashAll([
        ...levels,
      ]);

  @override
  String toString() => 'SetLoggerLevelsRequest(${toJson()})';
}

/// Indicates whether setting each logger succeeded or not and why.
///
/// `rcl_interfaces/msg/SetLoggerLevels_Response`
final class SetLoggerLevelsResponse implements RosMessage {
  const SetLoggerLevelsResponse({
    this.results = const [],
  });

  factory SetLoggerLevelsResponse.fromJson(Map<String, Object?> json) =>
      SetLoggerLevelsResponse(
        results: Field.asList<SetLoggerLevelsResult>(
            json['results'], SetLoggerLevelsResult.fromJson),
      );

  final List<SetLoggerLevelsResult> results;

  @override
  String get rosType => 'rcl_interfaces/msg/SetLoggerLevels_Response';

  @override
  Map<String, Object?> toJson() => {
        'results':
            results.map((SetLoggerLevelsResult e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetLoggerLevelsResponse && _listEquals(other.results, results));

  @override
  int get hashCode => Object.hashAll([
        ...results,
      ]);

  @override
  String toString() => 'SetLoggerLevelsResponse(${toJson()})';
}

/// A list of parameters to set.
///
/// `rcl_interfaces/msg/SetParameters_Request`
final class SetParametersRequest implements RosMessage {
  const SetParametersRequest({
    this.parameters = const [],
  });

  factory SetParametersRequest.fromJson(Map<String, Object?> json) =>
      SetParametersRequest(
        parameters:
            Field.asList<Parameter>(json['parameters'], Parameter.fromJson),
      );

  final List<Parameter> parameters;

  @override
  String get rosType => 'rcl_interfaces/msg/SetParameters_Request';

  @override
  Map<String, Object?> toJson() => {
        'parameters': parameters.map((Parameter e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetParametersRequest &&
          _listEquals(other.parameters, parameters));

  @override
  int get hashCode => Object.hashAll([
        ...parameters,
      ]);

  @override
  String toString() => 'SetParametersRequest(${toJson()})';
}

/// Indicates whether setting each parameter succeeded or not and why.
///
/// `rcl_interfaces/msg/SetParameters_Response`
final class SetParametersResponse implements RosMessage {
  const SetParametersResponse({
    this.results = const [],
  });

  factory SetParametersResponse.fromJson(Map<String, Object?> json) =>
      SetParametersResponse(
        results: Field.asList<SetParametersResult>(
            json['results'], SetParametersResult.fromJson),
      );

  final List<SetParametersResult> results;

  @override
  String get rosType => 'rcl_interfaces/msg/SetParameters_Response';

  @override
  Map<String, Object?> toJson() => {
        'results': results.map((SetParametersResult e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetParametersResponse && _listEquals(other.results, results));

  @override
  int get hashCode => Object.hashAll([
        ...results,
      ]);

  @override
  String toString() => 'SetParametersResponse(${toJson()})';
}

/// A list of parameters to set atomically.
///
/// This call will either set all values, or none of the values.
///
/// `rcl_interfaces/msg/SetParametersAtomically_Request`
final class SetParametersAtomicallyRequest implements RosMessage {
  const SetParametersAtomicallyRequest({
    this.parameters = const [],
  });

  factory SetParametersAtomicallyRequest.fromJson(Map<String, Object?> json) =>
      SetParametersAtomicallyRequest(
        parameters:
            Field.asList<Parameter>(json['parameters'], Parameter.fromJson),
      );

  final List<Parameter> parameters;

  @override
  String get rosType => 'rcl_interfaces/msg/SetParametersAtomically_Request';

  @override
  Map<String, Object?> toJson() => {
        'parameters': parameters.map((Parameter e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetParametersAtomicallyRequest &&
          _listEquals(other.parameters, parameters));

  @override
  int get hashCode => Object.hashAll([
        ...parameters,
      ]);

  @override
  String toString() => 'SetParametersAtomicallyRequest(${toJson()})';
}

/// Indicates whether setting all of the parameters succeeded or not and why.
///
/// `rcl_interfaces/msg/SetParametersAtomically_Response`
final class SetParametersAtomicallyResponse implements RosMessage {
  SetParametersAtomicallyResponse({
    SetParametersResult? result,
  }) : result = result ?? SetParametersResult();

  factory SetParametersAtomicallyResponse.fromJson(Map<String, Object?> json) =>
      SetParametersAtomicallyResponse(
        result: Field.asMessage(json['result'], SetParametersResult.fromJson),
      );

  final SetParametersResult result;

  @override
  String get rosType => 'rcl_interfaces/msg/SetParametersAtomically_Response';

  @override
  Map<String, Object?> toJson() => {
        'result': result.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetParametersAtomicallyResponse && other.result == result);

  @override
  int get hashCode => Object.hashAll([
        result,
      ]);

  @override
  String toString() => 'SetParametersAtomicallyResponse(${toJson()})';
}

/// Element-wise list comparison used by generated `==`.
bool _listEquals(List<Object?> a, List<Object?> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Registers every message in `rcl_interfaces`.
///
/// Call once at startup, before the first subscribe or advertise.
void registerRclInterfaces() {
  MessageRegistry.register(const MessageCodec<FloatingPointRange>(
    rosType: 'rcl_interfaces/msg/FloatingPointRange',
    fromJson: FloatingPointRange.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<IntegerRange>(
    rosType: 'rcl_interfaces/msg/IntegerRange',
    fromJson: IntegerRange.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ListParametersResult>(
    rosType: 'rcl_interfaces/msg/ListParametersResult',
    fromJson: ListParametersResult.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<Log>(
    rosType: 'rcl_interfaces/msg/Log',
    fromJson: Log.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<LoggerLevel>(
    rosType: 'rcl_interfaces/msg/LoggerLevel',
    fromJson: LoggerLevel.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<Parameter>(
    rosType: 'rcl_interfaces/msg/Parameter',
    fromJson: Parameter.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<ParameterDescriptor>(
    rosType: 'rcl_interfaces/msg/ParameterDescriptor',
    fromJson: ParameterDescriptor.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ParameterEvent>(
    rosType: 'rcl_interfaces/msg/ParameterEvent',
    fromJson: ParameterEvent.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<ParameterEventDescriptors>(
    rosType: 'rcl_interfaces/msg/ParameterEventDescriptors',
    fromJson: ParameterEventDescriptors.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ParameterType>(
    rosType: 'rcl_interfaces/msg/ParameterType',
    fromJson: ParameterType.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ParameterValue>(
    rosType: 'rcl_interfaces/msg/ParameterValue',
    fromJson: ParameterValue.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<SetLoggerLevelsResult>(
    rosType: 'rcl_interfaces/msg/SetLoggerLevelsResult',
    fromJson: SetLoggerLevelsResult.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetParametersResult>(
    rosType: 'rcl_interfaces/msg/SetParametersResult',
    fromJson: SetParametersResult.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<DescribeParametersRequest>(
    rosType: 'rcl_interfaces/msg/DescribeParameters_Request',
    fromJson: DescribeParametersRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<DescribeParametersResponse>(
    rosType: 'rcl_interfaces/msg/DescribeParameters_Response',
    fromJson: DescribeParametersResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetLoggerLevelsRequest>(
    rosType: 'rcl_interfaces/msg/GetLoggerLevels_Request',
    fromJson: GetLoggerLevelsRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetLoggerLevelsResponse>(
    rosType: 'rcl_interfaces/msg/GetLoggerLevels_Response',
    fromJson: GetLoggerLevelsResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetParameterTypesRequest>(
    rosType: 'rcl_interfaces/msg/GetParameterTypes_Request',
    fromJson: GetParameterTypesRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetParameterTypesResponse>(
    rosType: 'rcl_interfaces/msg/GetParameterTypes_Response',
    fromJson: GetParameterTypesResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetParametersRequest>(
    rosType: 'rcl_interfaces/msg/GetParameters_Request',
    fromJson: GetParametersRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetParametersResponse>(
    rosType: 'rcl_interfaces/msg/GetParameters_Response',
    fromJson: GetParametersResponse.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<ListParametersRequest>(
    rosType: 'rcl_interfaces/msg/ListParameters_Request',
    fromJson: ListParametersRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ListParametersResponse>(
    rosType: 'rcl_interfaces/msg/ListParameters_Response',
    fromJson: ListParametersResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetLoggerLevelsRequest>(
    rosType: 'rcl_interfaces/msg/SetLoggerLevels_Request',
    fromJson: SetLoggerLevelsRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetLoggerLevelsResponse>(
    rosType: 'rcl_interfaces/msg/SetLoggerLevels_Response',
    fromJson: SetLoggerLevelsResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetParametersRequest>(
    rosType: 'rcl_interfaces/msg/SetParameters_Request',
    fromJson: SetParametersRequest.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<SetParametersResponse>(
    rosType: 'rcl_interfaces/msg/SetParameters_Response',
    fromJson: SetParametersResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetParametersAtomicallyRequest>(
    rosType: 'rcl_interfaces/msg/SetParametersAtomically_Request',
    fromJson: SetParametersAtomicallyRequest.fromJson,
    toJson: _toJson,
    cborSafe: false,
  ));
  MessageRegistry.register(const MessageCodec<SetParametersAtomicallyResponse>(
    rosType: 'rcl_interfaces/msg/SetParametersAtomically_Response',
    fromJson: SetParametersAtomicallyResponse.fromJson,
    toJson: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<DescribeParametersRequest, DescribeParametersResponse>(
    serviceType: 'rcl_interfaces/srv/DescribeParameters',
    encodeRequest: _toJson,
    decodeResponse: DescribeParametersResponse.fromJson,
    decodeRequest: DescribeParametersRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetLoggerLevelsRequest, GetLoggerLevelsResponse>(
    serviceType: 'rcl_interfaces/srv/GetLoggerLevels',
    encodeRequest: _toJson,
    decodeResponse: GetLoggerLevelsResponse.fromJson,
    decodeRequest: GetLoggerLevelsRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetParameterTypesRequest, GetParameterTypesResponse>(
    serviceType: 'rcl_interfaces/srv/GetParameterTypes',
    encodeRequest: _toJson,
    decodeResponse: GetParameterTypesResponse.fromJson,
    decodeRequest: GetParameterTypesRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetParametersRequest, GetParametersResponse>(
    serviceType: 'rcl_interfaces/srv/GetParameters',
    encodeRequest: _toJson,
    decodeResponse: GetParametersResponse.fromJson,
    decodeRequest: GetParametersRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<ListParametersRequest, ListParametersResponse>(
    serviceType: 'rcl_interfaces/srv/ListParameters',
    encodeRequest: _toJson,
    decodeResponse: ListParametersResponse.fromJson,
    decodeRequest: ListParametersRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<SetLoggerLevelsRequest, SetLoggerLevelsResponse>(
    serviceType: 'rcl_interfaces/srv/SetLoggerLevels',
    encodeRequest: _toJson,
    decodeResponse: SetLoggerLevelsResponse.fromJson,
    decodeRequest: SetLoggerLevelsRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<SetParametersRequest, SetParametersResponse>(
    serviceType: 'rcl_interfaces/srv/SetParameters',
    encodeRequest: _toJson,
    decodeResponse: SetParametersResponse.fromJson,
    decodeRequest: SetParametersRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(const ServiceCodec<SetParametersAtomicallyRequest,
      SetParametersAtomicallyResponse>(
    serviceType: 'rcl_interfaces/srv/SetParametersAtomically',
    encodeRequest: _toJson,
    decodeResponse: SetParametersAtomicallyResponse.fromJson,
    decodeRequest: SetParametersAtomicallyRequest.fromJson,
    encodeResponse: _toJson,
  ));
}

Map<String, Object?> _toJson(RosMessage m) => m.toJson();
