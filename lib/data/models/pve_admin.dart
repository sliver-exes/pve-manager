import 'package:pve_manager/core/utils/formatters.dart';

/// A storage as listed by `/nodes/{node}/storage` (optionally filtered by
/// content type).
class PveNodeStorage {
  const PveNodeStorage({
    required this.storage,
    required this.type,
    required this.content,
  });

  factory PveNodeStorage.fromJson(Map<String, dynamic> json) => PveNodeStorage(
    storage: json['storage']?.toString() ?? '',
    type: json['type']?.toString() ?? '-',
    content: (json['content']?.toString() ?? '')
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(),
  );

  final String storage;
  final String type;
  final List<String> content;
}

/// One line of a task log (`/nodes/{node}/tasks/{upid}/log`).
class TaskLogLine {
  const TaskLogLine({required this.number, required this.text});

  factory TaskLogLine.fromJson(Map<String, dynamic> json) => TaskLogLine(
    number: asInt(json['n']),
    text: json['t']?.toString() ?? '',
  );

  final int number;
  final String text;
}

/// A resource pool (`/pools`).
class PvePool {
  const PvePool({required this.id, this.comment = ''});

  factory PvePool.fromJson(Map<String, dynamic> json) => PvePool(
    id: json['poolid']?.toString() ?? '',
    comment: json['comment']?.toString() ?? '',
  );

  final String id;
  final String comment;
}

/// Backup modes accepted by vzdump.
enum BackupMode { snapshot, suspend, stop }

/// Compression values accepted by vzdump.
enum BackupCompress { zstd, gzip, lzo, none }

/// Matches a volume or disk key such as `scsi0`, `virtio1`, `rootfs`, `mp0`.
final RegExp diskKeyPattern = RegExp(
  r'^(?:(?:ide|sata|scsi|virtio|efidisk|tpmstate)\d+|unused\d+|rootfs|mp\d+)$',
);

/// True for a resize amount like `+10G`, `10G`, `512M`.
bool isValidDiskSize(String value) =>
    RegExp(r'^\+?\d+(\.\d+)?[KMGT]?$').hasMatch(value.trim());
