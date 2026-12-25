import 'dart:convert';

import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';

class PveSnapshot {
  const PveSnapshot({
    required this.nodes,
    required this.resources,
    required this.clusterStatus,
    this.nodePermissionDenied = false,
    this.storagePermissionDenied = false,
  });

  factory PveSnapshot.fromCacheJson(Map<String, dynamic> json) => PveSnapshot(
    nodes: [
      for (final n in (json['nodes'] as List<dynamic>? ?? const []))
        PveNode.fromCacheJson(n as Map<String, dynamic>),
    ],
    resources: [
      for (final r in (json['resources'] as List<dynamic>? ?? const []))
        PveResource.fromCacheJson(r as Map<String, dynamic>),
    ],
    clusterStatus: {'name': json['clusterName']},
    nodePermissionDenied: json['nodeDenied'] == true,
    storagePermissionDenied: json['storageDenied'] == true,
  );

  /// Only what the dashboard shows is cached: names and usage numbers, never
  /// credentials. The cluster status is reduced to its name.
  Map<String, dynamic> toCacheJson() => {
    'nodes': [for (final n in nodes) n.toCacheJson()],
    'resources': [for (final r in resources) r.toCacheJson()],
    'clusterName': clusterStatus['name']?.toString(),
    'nodeDenied': nodePermissionDenied,
    'storageDenied': storagePermissionDenied,
  };

  /// Equal fingerprints mean the dashboard would render identically, so a
  /// refresh that returns the same numbers skips the rebuild.
  ///
  /// Encoded once per snapshot: the refresh tick, the change check and the
  /// offline cache all reuse the same string.
  String get fingerprint =>
      _fingerprints[this] ??= jsonEncode(toCacheJson());

  static final Expando<String> _fingerprints = Expando<String>(
    'PveSnapshot.fingerprint',
  );

  final List<PveNode> nodes;
  final List<PveResource> resources;
  final Map<String, dynamic> clusterStatus;
  final bool nodePermissionDenied;
  final bool storagePermissionDenied;

  int get runningGuests => resources
      .where((item) => item.isGuest && item.status == 'running')
      .length;

  int get totalGuests => resources.where((item) => item.isGuest).length;

  String get clusterName =>
      clusterStatus['name']?.toString().trim().isNotEmpty == true
      ? clusterStatus['name'].toString()
      : 'Proxmox VE';
}
