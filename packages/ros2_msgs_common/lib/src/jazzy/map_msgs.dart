// GENERATED CODE - DO NOT EDIT BY HAND.
//
// Regenerate with:
//   dart run ros2_client:generate --package map_msgs

import 'dart:typed_data';

import 'package:ros2_client/codegen_support.dart';
import 'package:ros2_client/ros2_client.dart' as ros2;

/// `map_msgs/msg/OccupancyGridUpdate`
final class OccupancyGridUpdate implements RosMessage {
  OccupancyGridUpdate({
    ros2.Header? header,
    this.x = 0,
    this.y = 0,
    this.width = 0,
    this.height = 0,
    Int8List? data,
  })  : header = header ?? ros2.Header(),
        data = data ?? Int8List(0);

  factory OccupancyGridUpdate.fromJson(Map<String, Object?> json) =>
      OccupancyGridUpdate(
        header: Field.asMessage(json['header'], ros2.Header.fromJson),
        x: Field.intAt(json, 'x'),
        y: Field.intAt(json, 'y'),
        width: Field.intAt(json, 'width'),
        height: Field.intAt(json, 'height'),
        data: json['data'] == null ? null : Field.asInt8List(json['data']),
      );

  final ros2.Header header;
  final int x;
  final int y;
  final int width;
  final int height;
  final Int8List data;

  @override
  String get rosType => 'map_msgs/msg/OccupancyGridUpdate';

  @override
  Map<String, Object?> toJson() => {
        'header': header.toJson(),
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'data': Field.encodeNumbers(data),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OccupancyGridUpdate &&
          other.header == header &&
          other.x == x &&
          other.y == y &&
          other.width == width &&
          other.height == height &&
          _listEquals(other.data, data));

  @override
  int get hashCode => Object.hashAll([
        header,
        x,
        y,
        width,
        height,
        ...data,
      ]);

  @override
  String toString() => 'OccupancyGridUpdate(${toJson()})';
}

/// `map_msgs/msg/PointCloud2Update`
final class PointCloud2Update implements RosMessage {
  PointCloud2Update({
    ros2.Header? header,
    this.type = 0,
    ros2.PointCloud2? points,
  })  : header = header ?? ros2.Header(),
        points = points ?? ros2.PointCloud2();

  factory PointCloud2Update.fromJson(Map<String, Object?> json) =>
      PointCloud2Update(
        header: Field.asMessage(json['header'], ros2.Header.fromJson),
        type: Field.intAt(json, 'type'),
        points: Field.asMessage(json['points'], ros2.PointCloud2.fromJson),
      );

  static const int add = 0;
  static const int delete = 1;

  final ros2.Header header;

  /// type of update, one of ADD or DELETE
  final int type;
  final ros2.PointCloud2 points;

  @override
  String get rosType => 'map_msgs/msg/PointCloud2Update';

  @override
  Map<String, Object?> toJson() => {
        'header': header.toJson(),
        'type': type,
        'points': points.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PointCloud2Update &&
          other.header == header &&
          other.type == type &&
          other.points == points);

  @override
  int get hashCode => Object.hashAll([
        header,
        type,
        points,
      ]);

  @override
  String toString() => 'PointCloud2Update(${toJson()})';
}

/// `map_msgs/msg/ProjectedMap`
final class ProjectedMap implements RosMessage {
  ProjectedMap({
    ros2.OccupancyGrid? map,
    this.minZ = 0,
    this.maxZ = 0,
  }) : map = map ?? ros2.OccupancyGrid.fromJson(const {});

  factory ProjectedMap.fromJson(Map<String, Object?> json) => ProjectedMap(
        map: Field.asMessage(json['map'], ros2.OccupancyGrid.fromJson),
        minZ: Field.doubleAt(json, 'min_z'),
        maxZ: Field.doubleAt(json, 'max_z'),
      );

  final ros2.OccupancyGrid map;
  final double minZ;
  final double maxZ;

  @override
  String get rosType => 'map_msgs/msg/ProjectedMap';

  @override
  Map<String, Object?> toJson() => {
        'map': map.toJson(),
        'min_z': minZ,
        'max_z': maxZ,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProjectedMap &&
          other.map == map &&
          other.minZ == minZ &&
          other.maxZ == maxZ);

  @override
  int get hashCode => Object.hashAll([
        map,
        minZ,
        maxZ,
      ]);

  @override
  String toString() => 'ProjectedMap(${toJson()})';
}

/// `map_msgs/msg/ProjectedMapInfo`
final class ProjectedMapInfo implements RosMessage {
  const ProjectedMapInfo({
    this.frameId = '',
    this.x = 0,
    this.y = 0,
    this.width = 0,
    this.height = 0,
    this.minZ = 0,
    this.maxZ = 0,
  });

  factory ProjectedMapInfo.fromJson(Map<String, Object?> json) =>
      ProjectedMapInfo(
        frameId: Field.stringAt(json, 'frame_id'),
        x: Field.doubleAt(json, 'x'),
        y: Field.doubleAt(json, 'y'),
        width: Field.doubleAt(json, 'width'),
        height: Field.doubleAt(json, 'height'),
        minZ: Field.doubleAt(json, 'min_z'),
        maxZ: Field.doubleAt(json, 'max_z'),
      );

  final String frameId;
  final double x;
  final double y;
  final double width;
  final double height;
  final double minZ;
  final double maxZ;

  @override
  String get rosType => 'map_msgs/msg/ProjectedMapInfo';

  @override
  Map<String, Object?> toJson() => {
        'frame_id': frameId,
        'x': x,
        'y': y,
        'width': width,
        'height': height,
        'min_z': minZ,
        'max_z': maxZ,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProjectedMapInfo &&
          other.frameId == frameId &&
          other.x == x &&
          other.y == y &&
          other.width == width &&
          other.height == height &&
          other.minZ == minZ &&
          other.maxZ == maxZ);

  @override
  int get hashCode => Object.hashAll([
        frameId,
        x,
        y,
        width,
        height,
        minZ,
        maxZ,
      ]);

  @override
  String toString() => 'ProjectedMapInfo(${toJson()})';
}

/// `map_msgs/msg/GetMapROI_Request`
final class GetMapROIRequest implements RosMessage {
  const GetMapROIRequest({
    this.x = 0,
    this.y = 0,
    this.lX = 0,
    this.lY = 0,
  });

  factory GetMapROIRequest.fromJson(Map<String, Object?> json) =>
      GetMapROIRequest(
        x: Field.doubleAt(json, 'x'),
        y: Field.doubleAt(json, 'y'),
        lX: Field.doubleAt(json, 'l_x'),
        lY: Field.doubleAt(json, 'l_y'),
      );

  final double x;
  final double y;
  final double lX;
  final double lY;

  @override
  String get rosType => 'map_msgs/msg/GetMapROI_Request';

  @override
  Map<String, Object?> toJson() => {
        'x': x,
        'y': y,
        'l_x': lX,
        'l_y': lY,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetMapROIRequest &&
          other.x == x &&
          other.y == y &&
          other.lX == lX &&
          other.lY == lY);

  @override
  int get hashCode => Object.hashAll([
        x,
        y,
        lX,
        lY,
      ]);

  @override
  String toString() => 'GetMapROIRequest(${toJson()})';
}

/// `map_msgs/msg/GetMapROI_Response`
final class GetMapROIResponse implements RosMessage {
  GetMapROIResponse({
    ros2.OccupancyGrid? subMap,
  }) : subMap = subMap ?? ros2.OccupancyGrid.fromJson(const {});

  factory GetMapROIResponse.fromJson(Map<String, Object?> json) =>
      GetMapROIResponse(
        subMap: Field.asMessage(json['sub_map'], ros2.OccupancyGrid.fromJson),
      );

  final ros2.OccupancyGrid subMap;

  @override
  String get rosType => 'map_msgs/msg/GetMapROI_Response';

  @override
  Map<String, Object?> toJson() => {
        'sub_map': subMap.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetMapROIResponse && other.subMap == subMap);

  @override
  int get hashCode => Object.hashAll([
        subMap,
      ]);

  @override
  String toString() => 'GetMapROIResponse(${toJson()})';
}

/// Get the map as a sensor_msgs/PointCloud2
///
/// `map_msgs/msg/GetPointMap_Request`
final class GetPointMapRequest implements RosMessage {
  const GetPointMapRequest();

  factory GetPointMapRequest.fromJson(Map<String, Object?> json) =>
      GetPointMapRequest();

  @override
  String get rosType => 'map_msgs/msg/GetPointMap_Request';

  @override
  Map<String, Object?> toJson() => {};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is GetPointMapRequest;

  @override
  int get hashCode => Object.hashAll([]);

  @override
  String toString() => 'GetPointMapRequest(${toJson()})';
}

/// `map_msgs/msg/GetPointMap_Response`
final class GetPointMapResponse implements RosMessage {
  GetPointMapResponse({
    ros2.PointCloud2? map,
  }) : map = map ?? ros2.PointCloud2();

  factory GetPointMapResponse.fromJson(Map<String, Object?> json) =>
      GetPointMapResponse(
        map: Field.asMessage(json['map'], ros2.PointCloud2.fromJson),
      );

  final ros2.PointCloud2 map;

  @override
  String get rosType => 'map_msgs/msg/GetPointMap_Response';

  @override
  Map<String, Object?> toJson() => {
        'map': map.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetPointMapResponse && other.map == map);

  @override
  int get hashCode => Object.hashAll([
        map,
      ]);

  @override
  String toString() => 'GetPointMapResponse(${toJson()})';
}

/// `map_msgs/msg/GetPointMapROI_Request`
final class GetPointMapROIRequest implements RosMessage {
  const GetPointMapROIRequest({
    this.x = 0,
    this.y = 0,
    this.z = 0,
    this.r = 0,
    this.lX = 0,
    this.lY = 0,
    this.lZ = 0,
  });

  factory GetPointMapROIRequest.fromJson(Map<String, Object?> json) =>
      GetPointMapROIRequest(
        x: Field.doubleAt(json, 'x'),
        y: Field.doubleAt(json, 'y'),
        z: Field.doubleAt(json, 'z'),
        r: Field.doubleAt(json, 'r'),
        lX: Field.doubleAt(json, 'l_x'),
        lY: Field.doubleAt(json, 'l_y'),
        lZ: Field.doubleAt(json, 'l_z'),
      );

  final double x;
  final double y;
  final double z;

  /// if != 0, circular ROI of radius r
  final double r;

  /// if r == 0, length of AABB on x
  final double lX;

  /// if r == 0, length of AABB on y
  final double lY;

  /// if r == 0, length of AABB on z
  final double lZ;

  @override
  String get rosType => 'map_msgs/msg/GetPointMapROI_Request';

  @override
  Map<String, Object?> toJson() => {
        'x': x,
        'y': y,
        'z': z,
        'r': r,
        'l_x': lX,
        'l_y': lY,
        'l_z': lZ,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetPointMapROIRequest &&
          other.x == x &&
          other.y == y &&
          other.z == z &&
          other.r == r &&
          other.lX == lX &&
          other.lY == lY &&
          other.lZ == lZ);

  @override
  int get hashCode => Object.hashAll([
        x,
        y,
        z,
        r,
        lX,
        lY,
        lZ,
      ]);

  @override
  String toString() => 'GetPointMapROIRequest(${toJson()})';
}

/// `map_msgs/msg/GetPointMapROI_Response`
final class GetPointMapROIResponse implements RosMessage {
  GetPointMapROIResponse({
    ros2.PointCloud2? subMap,
  }) : subMap = subMap ?? ros2.PointCloud2();

  factory GetPointMapROIResponse.fromJson(Map<String, Object?> json) =>
      GetPointMapROIResponse(
        subMap: Field.asMessage(json['sub_map'], ros2.PointCloud2.fromJson),
      );

  final ros2.PointCloud2 subMap;

  @override
  String get rosType => 'map_msgs/msg/GetPointMapROI_Response';

  @override
  Map<String, Object?> toJson() => {
        'sub_map': subMap.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GetPointMapROIResponse && other.subMap == subMap);

  @override
  int get hashCode => Object.hashAll([
        subMap,
      ]);

  @override
  String toString() => 'GetPointMapROIResponse(${toJson()})';
}

/// `map_msgs/msg/ProjectedMapsInfo_Request`
final class ProjectedMapsInfoRequest implements RosMessage {
  const ProjectedMapsInfoRequest({
    this.projectedMapsInfo = const [],
  });

  factory ProjectedMapsInfoRequest.fromJson(Map<String, Object?> json) =>
      ProjectedMapsInfoRequest(
        projectedMapsInfo: Field.asList<ProjectedMapInfo>(
            json['projected_maps_info'], ProjectedMapInfo.fromJson),
      );

  final List<ProjectedMapInfo> projectedMapsInfo;

  @override
  String get rosType => 'map_msgs/msg/ProjectedMapsInfo_Request';

  @override
  Map<String, Object?> toJson() => {
        'projected_maps_info':
            projectedMapsInfo.map((ProjectedMapInfo e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProjectedMapsInfoRequest &&
          _listEquals(other.projectedMapsInfo, projectedMapsInfo));

  @override
  int get hashCode => Object.hashAll([
        ...projectedMapsInfo,
      ]);

  @override
  String toString() => 'ProjectedMapsInfoRequest(${toJson()})';
}

/// `map_msgs/msg/ProjectedMapsInfo_Response`
final class ProjectedMapsInfoResponse implements RosMessage {
  const ProjectedMapsInfoResponse();

  factory ProjectedMapsInfoResponse.fromJson(Map<String, Object?> json) =>
      ProjectedMapsInfoResponse();

  @override
  String get rosType => 'map_msgs/msg/ProjectedMapsInfo_Response';

  @override
  Map<String, Object?> toJson() => {};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is ProjectedMapsInfoResponse;

  @override
  int get hashCode => Object.hashAll([]);

  @override
  String toString() => 'ProjectedMapsInfoResponse(${toJson()})';
}

/// Save the map to the filesystem
///
/// `map_msgs/msg/SaveMap_Request`
final class SaveMapRequest implements RosMessage {
  SaveMapRequest({
    ros2.StringMsg? filename,
  }) : filename = filename ?? ros2.StringMsg();

  factory SaveMapRequest.fromJson(Map<String, Object?> json) => SaveMapRequest(
        filename: Field.asMessage(json['filename'], ros2.StringMsg.fromJson),
      );

  final ros2.StringMsg filename;

  @override
  String get rosType => 'map_msgs/msg/SaveMap_Request';

  @override
  Map<String, Object?> toJson() => {
        'filename': filename.toJson(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SaveMapRequest && other.filename == filename);

  @override
  int get hashCode => Object.hashAll([
        filename,
      ]);

  @override
  String toString() => 'SaveMapRequest(${toJson()})';
}

/// `map_msgs/msg/SaveMap_Response`
final class SaveMapResponse implements RosMessage {
  const SaveMapResponse();

  factory SaveMapResponse.fromJson(Map<String, Object?> json) =>
      SaveMapResponse();

  @override
  String get rosType => 'map_msgs/msg/SaveMap_Response';

  @override
  Map<String, Object?> toJson() => {};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SaveMapResponse;

  @override
  int get hashCode => Object.hashAll([]);

  @override
  String toString() => 'SaveMapResponse(${toJson()})';
}

/// `map_msgs/msg/SetMapProjections_Request`
final class SetMapProjectionsRequest implements RosMessage {
  const SetMapProjectionsRequest();

  factory SetMapProjectionsRequest.fromJson(Map<String, Object?> json) =>
      SetMapProjectionsRequest();

  @override
  String get rosType => 'map_msgs/msg/SetMapProjections_Request';

  @override
  Map<String, Object?> toJson() => {};

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is SetMapProjectionsRequest;

  @override
  int get hashCode => Object.hashAll([]);

  @override
  String toString() => 'SetMapProjectionsRequest(${toJson()})';
}

/// `map_msgs/msg/SetMapProjections_Response`
final class SetMapProjectionsResponse implements RosMessage {
  const SetMapProjectionsResponse({
    this.projectedMapsInfo = const [],
  });

  factory SetMapProjectionsResponse.fromJson(Map<String, Object?> json) =>
      SetMapProjectionsResponse(
        projectedMapsInfo: Field.asList<ProjectedMapInfo>(
            json['projected_maps_info'], ProjectedMapInfo.fromJson),
      );

  final List<ProjectedMapInfo> projectedMapsInfo;

  @override
  String get rosType => 'map_msgs/msg/SetMapProjections_Response';

  @override
  Map<String, Object?> toJson() => {
        'projected_maps_info':
            projectedMapsInfo.map((ProjectedMapInfo e) => e.toJson()).toList(),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SetMapProjectionsResponse &&
          _listEquals(other.projectedMapsInfo, projectedMapsInfo));

  @override
  int get hashCode => Object.hashAll([
        ...projectedMapsInfo,
      ]);

  @override
  String toString() => 'SetMapProjectionsResponse(${toJson()})';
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

/// Registers every message in `map_msgs`.
///
/// Call once at startup, before the first subscribe or advertise.
void registerMapMsgs() {
  MessageRegistry.register(const MessageCodec<OccupancyGridUpdate>(
    rosType: 'map_msgs/msg/OccupancyGridUpdate',
    fromJson: OccupancyGridUpdate.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<PointCloud2Update>(
    rosType: 'map_msgs/msg/PointCloud2Update',
    fromJson: PointCloud2Update.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ProjectedMap>(
    rosType: 'map_msgs/msg/ProjectedMap',
    fromJson: ProjectedMap.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ProjectedMapInfo>(
    rosType: 'map_msgs/msg/ProjectedMapInfo',
    fromJson: ProjectedMapInfo.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetMapROIRequest>(
    rosType: 'map_msgs/msg/GetMapROI_Request',
    fromJson: GetMapROIRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetMapROIResponse>(
    rosType: 'map_msgs/msg/GetMapROI_Response',
    fromJson: GetMapROIResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetPointMapRequest>(
    rosType: 'map_msgs/msg/GetPointMap_Request',
    fromJson: GetPointMapRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetPointMapResponse>(
    rosType: 'map_msgs/msg/GetPointMap_Response',
    fromJson: GetPointMapResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetPointMapROIRequest>(
    rosType: 'map_msgs/msg/GetPointMapROI_Request',
    fromJson: GetPointMapROIRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<GetPointMapROIResponse>(
    rosType: 'map_msgs/msg/GetPointMapROI_Response',
    fromJson: GetPointMapROIResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ProjectedMapsInfoRequest>(
    rosType: 'map_msgs/msg/ProjectedMapsInfo_Request',
    fromJson: ProjectedMapsInfoRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<ProjectedMapsInfoResponse>(
    rosType: 'map_msgs/msg/ProjectedMapsInfo_Response',
    fromJson: ProjectedMapsInfoResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SaveMapRequest>(
    rosType: 'map_msgs/msg/SaveMap_Request',
    fromJson: SaveMapRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SaveMapResponse>(
    rosType: 'map_msgs/msg/SaveMap_Response',
    fromJson: SaveMapResponse.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetMapProjectionsRequest>(
    rosType: 'map_msgs/msg/SetMapProjections_Request',
    fromJson: SetMapProjectionsRequest.fromJson,
    toJson: _toJson,
  ));
  MessageRegistry.register(const MessageCodec<SetMapProjectionsResponse>(
    rosType: 'map_msgs/msg/SetMapProjections_Response',
    fromJson: SetMapProjectionsResponse.fromJson,
    toJson: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetMapROIRequest, GetMapROIResponse>(
    serviceType: 'map_msgs/srv/GetMapROI',
    encodeRequest: _toJson,
    decodeResponse: GetMapROIResponse.fromJson,
    decodeRequest: GetMapROIRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetPointMapRequest, GetPointMapResponse>(
    serviceType: 'map_msgs/srv/GetPointMap',
    encodeRequest: _toJson,
    decodeResponse: GetPointMapResponse.fromJson,
    decodeRequest: GetPointMapRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<GetPointMapROIRequest, GetPointMapROIResponse>(
    serviceType: 'map_msgs/srv/GetPointMapROI',
    encodeRequest: _toJson,
    decodeResponse: GetPointMapROIResponse.fromJson,
    decodeRequest: GetPointMapROIRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<ProjectedMapsInfoRequest, ProjectedMapsInfoResponse>(
    serviceType: 'map_msgs/srv/ProjectedMapsInfo',
    encodeRequest: _toJson,
    decodeResponse: ProjectedMapsInfoResponse.fromJson,
    decodeRequest: ProjectedMapsInfoRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(const ServiceCodec<SaveMapRequest, SaveMapResponse>(
    serviceType: 'map_msgs/srv/SaveMap',
    encodeRequest: _toJson,
    decodeResponse: SaveMapResponse.fromJson,
    decodeRequest: SaveMapRequest.fromJson,
    encodeResponse: _toJson,
  ));
  ServiceRegistry.register(
      const ServiceCodec<SetMapProjectionsRequest, SetMapProjectionsResponse>(
    serviceType: 'map_msgs/srv/SetMapProjections',
    encodeRequest: _toJson,
    decodeResponse: SetMapProjectionsResponse.fromJson,
    decodeRequest: SetMapProjectionsRequest.fromJson,
    encodeResponse: _toJson,
  ));
}

Map<String, Object?> _toJson(RosMessage m) => m.toJson();
