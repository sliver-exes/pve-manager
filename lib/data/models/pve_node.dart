import 'package:pve_manager/core/utils/formatters.dart';

class PveNode {
  const PveNode({
    required this.name,
    required this.status,
    required this.cpu,
    required this.memoryUsed,
    required this.memoryTotal,
    this.hasDetailPermission = true,
    this.uptime = 0,
  });

  factory PveNode.fromJson(Map<String, dynamic> json) {
    return PveNode(
      name: json['node']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'unknown',
      cpu: asDouble(json['cpu']),
      memoryUsed: asInt(json['mem']),
      memoryTotal: asInt(json['maxmem']),
      uptime: asInt(json['uptime']),
    );
  }

  /// Cache form (see SnapshotCache); not the API shape.
  factory PveNode.fromCacheJson(Map<String, dynamic> json) => PveNode(
    name: json['name']?.toString() ?? '-',
    status: json['status']?.toString() ?? 'unknown',
    cpu: asDouble(json['cpu']),
    memoryUsed: asInt(json['memoryUsed']),
    memoryTotal: asInt(json['memoryTotal']),
    hasDetailPermission: json['perm'] != false,
    uptime: asInt(json['uptime']),
  );

  Map<String, dynamic> toCacheJson() => {
    'name': name,
    'status': status,
    'cpu': cpu,
    'memoryUsed': memoryUsed,
    'memoryTotal': memoryTotal,
    'perm': hasDetailPermission,
    'uptime': uptime,
  };

  final String name;
  final String status;
  final double cpu;
  final int memoryUsed;
  final int memoryTotal;
  final bool hasDetailPermission;

  /// Seconds since boot, from /cluster/resources.
  final int uptime;

  double get memoryRatio =>
      memoryTotal == 0 ? 0 : (memoryUsed / memoryTotal).clamp(0, 1);

  PveNode copyWith({
    String? name,
    String? status,
    double? cpu,
    int? memoryUsed,
    int? memoryTotal,
    bool? hasDetailPermission,
    int? uptime,
  }) {
    return PveNode(
      name: name ?? this.name,
      status: status ?? this.status,
      cpu: cpu ?? this.cpu,
      memoryUsed: memoryUsed ?? this.memoryUsed,
      memoryTotal: memoryTotal ?? this.memoryTotal,
      hasDetailPermission: hasDetailPermission ?? this.hasDetailPermission,
      uptime: uptime ?? this.uptime,
    );
  }
}
