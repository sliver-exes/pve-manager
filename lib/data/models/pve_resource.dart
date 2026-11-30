import 'package:pve_manager/core/utils/formatters.dart';

class PveResource {
  const PveResource({
    required this.id,
    required this.type,
    required this.name,
    required this.node,
    required this.status,
    required this.cpu,
    required this.memoryUsed,
    required this.memoryTotal,
    required this.diskUsed,
    required this.diskTotal,
    this.vmid,
    this.pool,
    this.tags = const [],
    this.uptime = 0,
    this.template = false,
  });

  factory PveResource.fromJson(Map<String, dynamic> json) {
    final type = json['type']?.toString() ?? 'unknown';
    final vmid = asNullableInt(json['vmid']);
    final fallbackName = vmid == null ? type : '$type $vmid';
    final id = json['id']?.toString() ?? fallbackName;
    final configuredName = json['name']?.toString().trim();
    final storageName = json['storage']?.toString().trim();
    final name = configuredName?.isNotEmpty == true
        ? configuredName!
        : type == 'storage' && storageName?.isNotEmpty == true
        ? storageName!
        : type == 'storage' && id.contains('/')
        ? id.split('/').last
        : fallbackName;

    return PveResource(
      id: id,
      type: type,
      name: name,
      node: json['node']?.toString() ?? '-',
      status: json['status']?.toString() ?? 'unknown',
      cpu: asDouble(json['cpu']),
      memoryUsed: asInt(json['mem']),
      memoryTotal: asInt(json['maxmem']),
      diskUsed: asInt(json['disk']),
      diskTotal: asInt(json['maxdisk']),
      vmid: vmid,
      pool: _nullableText(json['pool']),
      tags: _parseTags(json['tags']),
      uptime: asInt(json['uptime']),
      template: asInt(json['template']) == 1,
    );
  }

  /// Cache form (see SnapshotCache); not the API shape.
  factory PveResource.fromCacheJson(Map<String, dynamic> json) => PveResource(
    id: json['id']?.toString() ?? '-',
    type: json['type']?.toString() ?? 'unknown',
    name: json['name']?.toString() ?? '-',
    node: json['node']?.toString() ?? '-',
    status: json['status']?.toString() ?? 'unknown',
    cpu: asDouble(json['cpu']),
    memoryUsed: asInt(json['memoryUsed']),
    memoryTotal: asInt(json['memoryTotal']),
    diskUsed: asInt(json['diskUsed']),
    diskTotal: asInt(json['diskTotal']),
    vmid: asNullableInt(json['vmid']),
    pool: _nullableText(json['pool']),
    tags: _parseTags(json['tags']),
    uptime: asInt(json['uptime']),
    template: json['template'] == true,
  );

  Map<String, dynamic> toCacheJson() => {
    'id': id,
    'type': type,
    'name': name,
    'node': node,
    'status': status,
    'cpu': cpu,
    'memoryUsed': memoryUsed,
    'memoryTotal': memoryTotal,
    'diskUsed': diskUsed,
    'diskTotal': diskTotal,
    'vmid': vmid,
    'pool': pool,
    'tags': tags.join(';'),
    'uptime': uptime,
    'template': template,
  };

  final String id;
  final String type;
  final String name;
  final String node;
  final String status;
  final double cpu;
  final int memoryUsed;
  final int memoryTotal;
  final int diskUsed;
  final int diskTotal;
  final int? vmid;

  /// Resource pool the guest belongs to, if any.
  final String? pool;

  /// Guest tags (PVE sends them as one `a;b` string).
  final List<String> tags;

  /// Seconds since start; 0 when stopped.
  final int uptime;

  /// A template (PVE `template=1`): cannot be started, only cloned.
  final bool template;

  bool get isGuest => (type == 'qemu' || type == 'lxc') && vmid != null;

  double get memoryRatio =>
      memoryTotal == 0 ? 0 : (memoryUsed / memoryTotal).clamp(0, 1);

  double get diskRatio =>
      diskTotal == 0 ? 0 : (diskUsed / diskTotal).clamp(0, 1);

  PveResource copyWith({
    String? status,
    double? cpu,
    int? memoryUsed,
    int? memoryTotal,
    int? diskUsed,
    int? diskTotal,
  }) {
    return PveResource(
      id: id,
      type: type,
      name: name,
      node: node,
      status: status ?? this.status,
      cpu: cpu ?? this.cpu,
      memoryUsed: memoryUsed ?? this.memoryUsed,
      memoryTotal: memoryTotal ?? this.memoryTotal,
      diskUsed: diskUsed ?? this.diskUsed,
      diskTotal: diskTotal ?? this.diskTotal,
      vmid: vmid,
      pool: pool,
      tags: tags,
      uptime: uptime,
      template: template,
    );
  }

  PveResource mergeStatus(Map<String, dynamic> json) {
    return copyWith(
      status: json['status']?.toString(),
      cpu: json.containsKey('cpu')
          ? asDouble(json['cpu']).clamp(0, 1).toDouble()
          : null,
      memoryUsed: json.containsKey('mem') ? asInt(json['mem']) : null,
      memoryTotal: json.containsKey('maxmem') ? asInt(json['maxmem']) : null,
      diskUsed: json.containsKey('disk') ? asInt(json['disk']) : null,
      diskTotal: json.containsKey('maxdisk') ? asInt(json['maxdisk']) : null,
    );
  }
}

List<String> _parseTags(Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) {
    return const [];
  }
  return text
      .split(RegExp('[;, ]+'))
      .where((t) => t.isNotEmpty)
      .toSet()
      .toList()
    ..sort();
}

String? _nullableText(Object? value) {
  final text = value?.toString().trim();
  return text == null || text.isEmpty ? null : text;
}
