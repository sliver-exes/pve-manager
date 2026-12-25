import 'package:pve_manager/core/utils/formatters.dart';

/// Valid Proxmox snapshot name: starts with a letter, 2-40 characters.
final RegExp snapshotNamePattern = RegExp(r'^[A-Za-z][A-Za-z0-9_-]{1,39}$');

bool isValidSnapshotName(String name) => snapshotNamePattern.hasMatch(name);

/// One entry of GET /nodes/{node}/{type}/{vmid}/snapshot.
class GuestSnapshotEntry {
  const GuestSnapshotEntry({
    required this.name,
    this.description = '',
    this.snapTime,
    this.parent,
    this.hasRam = false,
  });

  factory GuestSnapshotEntry.fromJson(Map<String, dynamic> json) {
    final time = asNullableInt(json['snaptime']);
    final parent = json['parent']?.toString();
    return GuestSnapshotEntry(
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString().trim() ?? '',
      snapTime: time == null || time <= 0 ? null : time,
      parent: parent == null || parent.isEmpty ? null : parent,
      hasRam: asInt(json['vmstate']) == 1,
    );
  }

  final String name;
  final String description;

  /// Unix seconds; null for the "current" pseudo-entry.
  final int? snapTime;
  final String? parent;

  /// QEMU snapshot that includes the RAM state.
  final bool hasRam;

  /// The "current" pseudo-entry means "you are here", not a real snapshot.
  bool get isCurrent => name == 'current';
}

/// GET /nodes/{node}/tasks/{upid}/status.
class TaskStatus {
  const TaskStatus({required this.status, this.exitStatus});

  factory TaskStatus.fromJson(Map<String, dynamic> json) => TaskStatus(
    status: json['status']?.toString() ?? 'running',
    exitStatus: json['exitstatus']?.toString(),
  );

  final String status;
  final String? exitStatus;

  bool get isRunning => status != 'stopped';
  bool get isOk =>
      !isRunning &&
      (exitStatus == 'OK' || (exitStatus?.startsWith('WARNINGS') ?? false));
}
