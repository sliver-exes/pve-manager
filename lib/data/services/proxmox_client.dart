import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:pve_manager/core/diagnostics/diagnostics_log.dart';
import 'package:pve_manager/core/security/certificate_pin.dart';
import 'package:pve_manager/data/models/guest_action.dart';
import 'package:pve_manager/data/models/guest_config.dart';
import 'package:pve_manager/data/models/guest_rrd_point.dart';
import 'package:pve_manager/data/models/guest_snapshot.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/data/models/node_log_entry.dart';
import 'package:pve_manager/data/models/node_power_action.dart';
import 'package:pve_manager/data/models/node_rrd_point.dart';
import 'package:pve_manager/data/models/node_status.dart';
import 'package:pve_manager/data/models/node_task.dart';
import 'package:pve_manager/data/models/node_terminal_session.dart';
import 'package:pve_manager/data/models/paged_result.dart';
import 'package:pve_manager/data/models/proxmox_auth_mode.dart';
import 'package:pve_manager/data/models/pve_admin.dart';
import 'package:pve_manager/data/models/pve_node.dart';
import 'package:pve_manager/data/models/pve_resource.dart';
import 'package:pve_manager/data/models/pve_storage.dart';
import 'package:pve_manager/data/services/error_messages.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';

/// Response bodies above [kIsolateJsonThreshold] bytes (big task logs, long
/// guest lists) are UTF-8 decoded and parsed on a worker isolate so the UI
/// thread keeps drawing. The bytes move by [TransferableTypedData], so the
/// body is neither copied into the worker nor turned into a big string first.
const kIsolateJsonThreshold = 64 * 1024;

Future<Object?> decodeJsonBytesOffThread(Uint8List bytes) {
  if (bytes.length <= kIsolateJsonThreshold) {
    return Future.value(jsonDecode(utf8.decode(bytes)));
  }
  final transferable = TransferableTypedData.fromList([bytes]);
  return Isolate.run(
    () => jsonDecode(utf8.decode(transferable.materialize().asUint8List()))
        as Object?,
  );
}

/// A cached value that remembers how long ago it was stored.
class _Timed<T> {
  _Timed(this.value) : _age = Stopwatch()..start();

  final T value;
  final Stopwatch _age;

  bool isFresh(Duration ttl) => _age.elapsed < ttl;
}

class ProxmoxClient {
  ProxmoxClient({
    required this.origin,
    required this.username,
    required this.password,
    this.realm = 'pam',
    this.authMode = ProxmoxAuthMode.password,
    this.apiTokenId = '',
    this.apiTokenSecret = '',
    this.ignoreCertificateErrors = false,
    this.serverId,
    String? certificatePin,
    this.telemetryCacheDuration = const Duration(seconds: 30),
    this.ticketRenewAfter = const Duration(minutes: 90),
    DateTime Function()? now,
  }) : _httpClient = HttpClient(),
       _certificatePin = certificatePin,
       _now = now ?? DateTime.now {
    _httpClient.connectionTimeout = const Duration(seconds: 15);
    // One keep-alive client per server: connections stay open between the
    // periodic refreshes instead of redoing the TLS handshake every time.
    _httpClient.idleTimeout = const Duration(seconds: 90);
    _httpClient.badCertificateCallback =
        (X509Certificate cert, String host, int port) =>
            acceptCertificate(cert, host: host);
  }

  final String origin;
  final String username;
  final String password;
  final String realm;
  final ProxmoxAuthMode authMode;
  final String apiTokenId;
  final String apiTokenSecret;
  final bool ignoreCertificateErrors;

  /// Id of the saved server this client belongs to, when it has one.
  final int? serverId;

  /// Stable key for per-server local state (snapshot cache, dashboard prefs,
  /// display preference). The saved id keeps two servers on one host and user
  /// (root@pam and root@pve) apart; unsaved clients fall back to origin|user.
  String get serverKey =>
      serverId != null ? 'id$serverId' : '$origin|$username';

  /// SHA-256 fingerprint of the one self-signed certificate this server may
  /// present. Empty means the next certificate is trusted and pinned.
  String? _certificatePin;
  String? get certificatePin => _certificatePin;

  /// Fingerprint of the last certificate refused for not matching the pin.
  String? rejectedFingerprint;

  /// Fingerprint pinned during this session, for the caller to persist.
  String? adoptedFingerprint;

  /// How long guest disk usage and node thermal data count as fresh. Older
  /// entries are still used for instant paint but get refetched.
  final Duration telemetryCacheDuration;

  /// PVE tickets are valid for two hours; renew well before that.
  final Duration ticketRenewAfter;
  final HttpClient _httpClient;
  final DateTime Function() _now;
  bool _closed = false;
  String? _ticket;
  String? _csrfToken;
  DateTime? _ticketIssuedAt;
  Future<bool>? _sessionRefresh;
  DateTime? _renewFailedAt;
  bool _reauthRequired = false;
  final StreamController<void> _reauthRequests =
      StreamController<void>.broadcast();
  bool _apiTokenAuthenticated = false;
  final Map<String, _Timed<NodeThermalState>> _nodeThermalStateCache =
      <String, _Timed<NodeThermalState>>{};
  final Map<String, Future<NodeThermalState>> _nodeThermalStateRequests =
      <String, Future<NodeThermalState>>{};
  final Map<String, DateTime> _nodeThermalAttemptedAt = <String, DateTime>{};
  final Map<String, _Timed<_GuestDiskUsage>> _guestDiskUsageCache =
      <String, _Timed<_GuestDiskUsage>>{};
  final Map<String, Future<_GuestDiskUsage?>> _guestDiskUsageRequests =
      <String, Future<_GuestDiskUsage?>>{};
  final Map<String, DateTime> _guestDiskUsageFailedAt = <String, DateTime>{};
  final Map<String, GuestConfigEditSchema> _editSchemaCache =
      <String, GuestConfigEditSchema>{};

  static const Duration _requestTimeout = Duration(seconds: 12);
  // Changes and power actions can legitimately take a while on slow storage.
  static const Duration _writeTimeout = Duration(seconds: 60);
  static const Duration _thermalPreloadRetryAfter = Duration(minutes: 10);
  static const Duration _thermalRefreshAfter = Duration(seconds: 90);
  static const Duration _guestDiskRetryAfter = Duration(minutes: 10);
  static const int _guestDiskPreloadBatch = 4;
  // SMART reads can spin up disks, so only a few run at once per node.
  static const int _smartConcurrency = 3;
  Future<void> _thermalPreloadChain = Future<void>.value();
  final Set<String> _thermalPreloadQueued = <String>{};
  static const Duration _guestAgentStatusTimeout = Duration(seconds: 3);

  /// After a failed renewal no new login is tried for this long, so a dead
  /// ticket cannot turn every poll into a password attempt.
  static const Duration renewCooldown = Duration(seconds: 30);

  /// True when the session cannot be renewed without the user, for example a
  /// TFA account whose ticket ran out. The UI routes this to its TFA dialog;
  /// it clears again after the next successful login.
  bool get reauthRequired => _reauthRequired;

  /// Fires once each time [reauthRequired] turns true.
  Stream<void> get reauthRequests => _reauthRequests.stream;

  bool get usesApiToken => authMode == ProxmoxAuthMode.apiToken;
  bool get hasActiveSession =>
      !_closed && (usesApiToken ? _apiTokenAuthenticated : _ticket != null);
  String get host => Uri.parse(origin).host;
  String get _configuredUserId =>
      username.contains('@') ? username : '$username@$realm';
  ProxmoxApiTokenCredentials get _apiTokenCredentials =>
      ProxmoxApiTokenCredentials.fromInput(
        username: username,
        realm: realm,
        tokenId: apiTokenId,
        tokenSecret: apiTokenSecret,
      );
  String get userId =>
      usesApiToken ? _apiTokenCredentials.userId : _configuredUserId;

  Map<String, String> get consoleAuthenticationHeaders {
    if (!hasActiveSession) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }
    if (usesApiToken) {
      return {HttpHeaders.authorizationHeader: _apiTokenAuthorizationValue};
    }
    return {
      HttpHeaders.cookieHeader: 'PVEAuthCookie=$authCookieValue',
      'CSRFPreventionToken': ?_csrfToken,
    };
  }

  /// Like [consoleAuthenticationHeaders], but first renews a ticket that is
  /// close to its two hour end, so a long console keeps working when noVNC
  /// reconnects. A renewal that needs the user (TFA) keeps the old ticket and
  /// raises [reauthRequired] instead of failing the connection.
  Future<Map<String, String>> consoleAuthenticationHeadersRenewed() async {
    if (!usesApiToken && _ticketNeedsRenewal) {
      try {
        await _refreshSession();
      } on ProxmoxTfaRequiredException {
        // reauthRequired is set; the current ticket may still be accepted.
      }
    }
    return consoleAuthenticationHeaders;
  }

  ProxmoxClient forkSession() {
    if (!hasActiveSession) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }

    return ProxmoxClient(
        origin: origin,
        username: username,
        password: password,
        realm: realm,
        authMode: authMode,
        apiTokenId: apiTokenId,
        apiTokenSecret: apiTokenSecret,
        ignoreCertificateErrors: ignoreCertificateErrors,
        serverId: serverId,
        certificatePin: _certificatePin,
        now: _now,
        ticketRenewAfter: ticketRenewAfter,
      )
      .._ticket = _ticket
      .._csrfToken = _csrfToken
      .._ticketIssuedAt = _ticketIssuedAt
      .._apiTokenAuthenticated = _apiTokenAuthenticated;
  }

  String get authCookieValue {
    final ticket = _ticket;
    if (ticket == null) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }

    return ticket;
  }

  String get _apiTokenAuthorizationValue {
    return _apiTokenCredentials.authorizationValue;
  }

  Map<String, dynamic> get _authenticatedSocketHeaders {
    if (usesApiToken) {
      return <String, dynamic>{
        HttpHeaders.authorizationHeader: _apiTokenAuthorizationValue,
      };
    }
    return <String, dynamic>{
      HttpHeaders.cookieHeader: 'PVEAuthCookie=$authCookieValue',
    };
  }

  Uri guestConsoleUri(PveResource guest) {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestConsoleOnly);
    }

    final console = switch (guest.type) {
      'qemu' => 'kvm',
      'lxc' => 'lxc',
      _ => throw const ProxmoxApiException(
        ProxmoxErrorCode.unsupportedResourceType,
      ),
    };

    return _consoleUri('/', {
      'console': console,
      'node': guest.node,
      'vmid': '${guest.vmid}',
      'vmname': guest.name,
      'novnc': '1',
      'resize': 'scale',
    });
  }

  Future<void> login({String? tfaChallenge, String? tfaResponse}) async {
    if (usesApiToken) {
      await _request('GET', '/access/permissions');
      _apiTokenAuthenticated = true;
      return;
    }

    final response = await _request(
      'POST',
      '/access/ticket',
      body: {
        'username': userId,
        'password': _ticketPassword(tfaResponse),
        if (tfaChallenge?.trim().isNotEmpty ?? false)
          'tfa-challenge': tfaChallenge!.trim(),
      },
      needsAuth: false,
    );

    final data = _loginData(response);

    if (_boolValue(data['NeedTFA']) || _isTicketChallenge(data['ticket'])) {
      throw ProxmoxTfaRequiredException(challenge: Map.of(data));
    }

    _storeLoginData(data);
  }

  Future<void> completeTwoFactor(
    ProxmoxTfaRequiredException challenge,
    String response,
  ) async {
    if (challenge.usesTicketChallenge) {
      await login(tfaChallenge: challenge.ticket, tfaResponse: response);
      return;
    }

    final temporaryTicket = challenge.ticket;
    if (temporaryTicket == null || temporaryTicket.isEmpty) {
      throw const ProxmoxApiException(ProxmoxErrorCode.loginTicketMissing);
    }

    final result = await _request(
      'POST',
      '/access/tfa',
      body: {'response': response.trim()},
      authTicket: temporaryTicket,
      csrfToken: challenge.csrfToken,
    );

    final data = _loginData(result);
    data['CSRFPreventionToken'] ??= challenge.csrfToken;
    _storeLoginData(data);
  }

  String _ticketPassword(String? tfaResponse) {
    final response = tfaResponse?.trim();
    if (response == null || response.isEmpty) {
      return password;
    }
    if (response.contains(':')) {
      return response;
    }
    return 'totp:$response';
  }

  Future<List<PveResource>> getResources({String? type}) async {
    final response = await _request(
      'GET',
      '/cluster/resources',
      queryParameters: type == null ? null : {'type': type},
    );
    final data = response['data'];

    if (data is! List) {
      return <PveResource>[];
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(PveResource.fromJson)
        .toList()
      ..sort((a, b) {
        final typeOrder = _typeRank(a.type).compareTo(_typeRank(b.type));
        if (typeOrder != 0) {
          return typeOrder;
        }
        if (a.isGuest && b.isGuest) {
          return (a.vmid ?? 0).compareTo(b.vmid ?? 0);
        }
        return a.name.compareTo(b.name);
      });
  }

  Future<List<PveNode>> getNodes() async {
    final response = await _request('GET', '/nodes');
    final data = response['data'];

    if (data is! List) {
      return <PveNode>[];
    }

    return data.whereType<Map<String, dynamic>>().map(PveNode.fromJson).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<Map<String, dynamic>> getClusterStatus() async {
    final response = await _request('GET', '/cluster/status');
    final data = response['data'];

    if (data is List) {
      final cluster = data.whereType<Map<String, dynamic>>().firstWhere(
        (item) => item['type'] == 'cluster',
        orElse: () => <String, dynamic>{},
      );
      return cluster;
    }

    return <String, dynamic>{};
  }

  Future<bool> canReadStorageConfig() async {
    await _request('GET', '/storage');
    return true;
  }

  Future<PveStorageStatus> getNodeStorageStatus(
    String node,
    String storage,
  ) async {
    final response = await _request(
      'GET',
      '/nodes/${node.trim()}/storage/${storage.trim()}/status',
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw ProxmoxApiException(
        ProxmoxErrorCode.apiFormatInvalid,
        values: {'statusCode': 200},
      );
    }
    return PveStorageStatus.fromJson(data, fallbackStorage: storage.trim());
  }

  Future<PveStorageConfig> getStorageConfig(String storage) async {
    final normalizedStorage = storage.trim();
    final response = await _request('GET', '/storage/$normalizedStorage');
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw ProxmoxApiException(
        ProxmoxErrorCode.apiFormatInvalid,
        values: {'statusCode': 200},
      );
    }
    return PveStorageConfig.fromJson(data, fallbackStorage: normalizedStorage);
  }

  Future<PveStorageDetail> getNodeStorageDetail(
    String node,
    String storage,
  ) async {
    final results = await Future.wait<Object>([
      getNodeStorageStatus(node, storage),
      getStorageConfig(storage),
    ]);
    return PveStorageDetail(
      node: node.trim(),
      status: results[0] as PveStorageStatus,
      config: results[1] as PveStorageConfig,
    );
  }

  Future<List<PveStorageContent>> getNodeStorageContent(
    String node,
    String storage, {
    String? content,
  }) async {
    final response = await _request(
      'GET',
      '/nodes/${node.trim()}/storage/${storage.trim()}/content',
      queryParameters: content == null ? null : {'content': content},
    );
    final data = response['data'];
    if (data is! List) {
      return <PveStorageContent>[];
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(PveStorageContent.fromJson)
        .toList()
      ..sort((a, b) => a.volumeId.compareTo(b.volumeId));
  }

  Future<NodeStatus> getNodeStatus(String node) async {
    final response = await _request('GET', '/nodes/$node/status');
    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ProxmoxApiException(ProxmoxErrorCode.nodeStatusInvalid);
    }

    final status = NodeStatus.fromJson(data);
    DiagnosticsLog.instance.pveVersion =
        status.pveVersion ?? DiagnosticsLog.instance.pveVersion;
    return status;
  }

  /// Returns the cached reading unless [refresh] is set. Concurrent calls
  /// share one request.
  Future<NodeThermalState> getNodeThermalState(
    String node, {
    bool refresh = false,
  }) async {
    final cached = _nodeThermalStateCache[node];
    if (!refresh && cached != null && cached.isFresh(telemetryCacheDuration)) {
      return cached.value;
    }

    final pending = _nodeThermalStateRequests[node];
    if (pending != null) {
      return pending;
    }

    final request = _fetchNodeThermalState(node);
    _nodeThermalStateRequests[node] = request;
    return request;
  }

  NodeThermalState? cachedNodeThermalState(String node) {
    return _nodeThermalStateCache[node]?.value;
  }

  /// True when the node was never queried or the last attempt (successful
  /// or not) is older than the refresh interval.
  bool isNodeThermalStateStale(String node) {
    final attemptedAt = _nodeThermalAttemptedAt[node];
    return attemptedAt == null ||
        _now().difference(attemptedAt) >= _thermalRefreshAfter;
  }

  void preloadNodeThermalStates(Iterable<String> nodes) {
    final uniqueNodes = nodes
        .map((node) => node.trim())
        .where((node) => node.isNotEmpty)
        .toSet();

    for (final node in uniqueNodes) {
      final attemptedAt = _nodeThermalAttemptedAt[node];
      final cached = _nodeThermalStateCache[node];
      // A cached state is refreshed at most every _thermalRefreshAfter, not
      // on every 30 s cache expiry: the SMART reads are costly on the node.
      if (cached?.isFresh(telemetryCacheDuration) == true ||
          (cached != null && !isNodeThermalStateStale(node)) ||
          _nodeThermalStateRequests.containsKey(node) ||
          (cached == null &&
              attemptedAt != null &&
              _now().difference(attemptedAt) < _thermalPreloadRetryAfter)) {
        continue;
      }
      if (_closed || !_thermalPreloadQueued.add(node)) {
        continue;
      }
      // One node after another so SMART reads never hit every node at once.
      _thermalPreloadChain = _thermalPreloadChain.then((_) async {
        try {
          if (!_closed) {
            await getNodeThermalState(node);
          }
        } on Object {
          // SMART details are optional.
        } finally {
          _thermalPreloadQueued.remove(node);
        }
      });
    }
  }

  void preloadClusterNodeThermalStates() {
    unawaited(() async {
      try {
        final nodes = await getNodes();
        preloadNodeThermalStates(nodes.map((node) => node.name));
      } on Object {
        // SMART details are optional; connection should not wait on preloading.
      }
    }());
  }

  Future<void> preloadClusterGuestDiskUsage() async {
    try {
      final resources = await getResources(type: 'vm');
      await preloadGuestDiskUsage(resources);
    } on Object {
      // Guest agent disk details are optional and should not block connection.
    }
  }

  Future<void> preloadGuestDiskUsage(Iterable<PveResource> guests) async {
    if (_closed) {
      return;
    }
    final pending = <PveResource>[];

    for (final guest in guests) {
      if (!_shouldLoadGuestDiskUsage(guest)) {
        continue;
      }

      final key = _guestDiskUsageCacheKey(guest);
      if (key == null ||
          _guestDiskUsageCache[key]?.isFresh(telemetryCacheDuration) == true ||
          _guestDiskUsageRequests.containsKey(key)) {
        continue;
      }
      final failedAt = _guestDiskUsageFailedAt[key];
      if (failedAt != null &&
          _now().difference(failedAt) < _guestDiskRetryAfter) {
        continue;
      }

      pending.add(guest);
    }

    for (var i = 0; i < pending.length; i += _guestDiskPreloadBatch) {
      if (_closed) {
        return;
      }
      final end = i + _guestDiskPreloadBatch > pending.length
          ? pending.length
          : i + _guestDiskPreloadBatch;
      await Future.wait(
        pending.sublist(i, end).map(_getQemuGuestAgentDiskUsage),
      );
    }
  }

  PveResource applyCachedGuestDiskUsage(PveResource guest) {
    final usage = _cachedGuestDiskUsage(guest);
    if (usage == null) {
      return guest;
    }
    return guest.copyWith(diskUsed: usage.used, diskTotal: usage.total);
  }

  Future<NodeThermalState> _fetchNodeThermalState(String node) async {
    try {
      final thermalState = await _fetchNodeThermalStateFromApi(node);
      if (!thermalState.isEmpty) {
        _nodeThermalStateCache[node] = _Timed(thermalState);
      }
      return thermalState;
    } finally {
      _nodeThermalAttemptedAt[node] = _now();
      _nodeThermalStateRequests.remove(node);
    }
  }

  Future<NodeThermalState> _fetchNodeThermalStateFromApi(String node) async {
    final results = await Future.wait<Object>([
      getNodeStatus(node),
      _request('GET', '/nodes/$node/disks/list'),
    ]);
    final nodeThermalState = (results[0] as NodeStatus).thermalState;
    final diskListResponse = results[1] as Map<String, dynamic>;
    final diskList = diskListResponse['data'];
    if (diskList is! List) {
      return nodeThermalState;
    }

    final disks = diskList
        .whereType<Map<String, dynamic>>()
        .where((disk) => _diskDevicePath(disk).isNotEmpty)
        .toList();
    final smartResults = List<_PveDiskSmartResult?>.filled(disks.length, null);
    var nextDisk = 0;
    Future<void> smartWorker() async {
      while (nextDisk < disks.length && !_closed) {
        final index = nextDisk++;
        final disk = disks[index];
        final device = _diskDevicePath(disk);
        try {
          final response = await _request(
            'GET',
            '/nodes/$node/disks/smart',
            queryParameters: {'disk': device},
          );
          smartResults[index] = _PveDiskSmartResult(
            disk: disk,
            response: response,
          );
        } on Object {
          smartResults[index] = _PveDiskSmartResult(disk: disk);
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < _smartConcurrency && i < disks.length; i++)
        smartWorker(),
    ]);

    final diskOutput = StringBuffer();
    for (final result in smartResults.whereType<_PveDiskSmartResult>()) {
      _writePveDiskSmartOutput(diskOutput, result);
    }
    final diskThermalState = NodeThermalState.fromJson(diskOutput.toString());
    return NodeThermalState(
      sensors: <NodeTemperatureSensor>[
        ...nodeThermalState.sensors,
        ...diskThermalState.sensors,
      ],
      diskInfos: <NodeDiskInfo>[
        ...nodeThermalState.diskInfos,
        ...diskThermalState.diskInfos,
      ],
    );
  }

  Future<List<NodeRrdPoint>> getNodeRrdData(
    String node, {
    String timeframe = 'hour',
  }) async {
    final response = await _request(
      'GET',
      '/nodes/$node/rrddata',
      queryParameters: {'timeframe': timeframe, 'cf': 'AVERAGE'},
    );
    final data = response['data'];

    if (data is! List) {
      return <NodeRrdPoint>[];
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(NodeRrdPoint.fromJson)
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  Future<List<GuestRrdPoint>> getGuestRrdData(
    PveResource guest, {
    String timeframe = 'hour',
  }) async {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }

    final guestPath = switch (guest.type) {
      'qemu' => 'qemu',
      'lxc' => 'lxc',
      _ => throw const ProxmoxApiException(
        ProxmoxErrorCode.unsupportedResourceType,
      ),
    };

    final response = await _request(
      'GET',
      '/nodes/${guest.node}/$guestPath/${guest.vmid}/rrddata',
      queryParameters: {'timeframe': timeframe, 'cf': 'AVERAGE'},
    );
    final data = response['data'];

    if (data is! List) {
      return <GuestRrdPoint>[];
    }

    return data
        .whereType<Map<String, dynamic>>()
        .map(GuestRrdPoint.fromJson)
        .toList()
      ..sort((a, b) => a.time.compareTo(b.time));
  }

  Future<PveResource> getGuestCurrentStatus(PveResource guest) async {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }

    final guestPath = switch (guest.type) {
      'qemu' => 'qemu',
      'lxc' => 'lxc',
      _ => throw const ProxmoxApiException(
        ProxmoxErrorCode.unsupportedResourceType,
      ),
    };

    final response = await _request(
      'GET',
      '/nodes/${guest.node}/$guestPath/${guest.vmid}/status/current',
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      return guest;
    }

    final currentStatus = guest.mergeStatus(data);
    if (!_shouldLoadGuestDiskUsage(currentStatus)) {
      return currentStatus;
    }

    // A guest whose agent is not up yet must not hold the status back; the
    // probe keeps running and fills the cache when it answers.
    final agentDiskUsage =
        await _getQemuGuestAgentDiskUsage(
          currentStatus,
        ).timeout(
          _guestAgentStatusTimeout,
          onTimeout: () => _cachedGuestDiskUsage(currentStatus),
        );
    if (agentDiskUsage == null) {
      return currentStatus;
    }

    return currentStatus.copyWith(
      diskUsed: agentDiskUsage.used,
      diskTotal: agentDiskUsage.total,
    );
  }

  /// The PUT schema only depends on the guest type and the PVE version, so a
  /// schema that was read successfully is kept for the session. Any failure
  /// leaves every field editable, as before.
  Future<GuestConfigEditSchema> _loadEditSchema(String key, String path) async {
    try {
      final response = await _request('OPTIONS', path);
      final schema = GuestConfigEditSchema.fromOptions(response['data']);
      if (schema.isAvailable) {
        _editSchemaCache[key] = schema;
      }
      return schema;
    } on Object {
      return const GuestConfigEditSchema.unavailable();
    }
  }

  Future<_GuestDiskUsage?> _getQemuGuestAgentDiskUsage(
    PveResource guest, {
    bool useCached = true,
  }) async {
    final key = _guestDiskUsageCacheKey(guest);
    if (key == null) {
      return null;
    }

    if (useCached) {
      final cached = _guestDiskUsageCache[key];
      if (cached != null && cached.isFresh(telemetryCacheDuration)) {
        return cached.value;
      }
    }

    final pending = _guestDiskUsageRequests[key];
    if (pending != null) {
      return pending;
    }

    final request = _fetchQemuGuestAgentDiskUsage(guest, key);
    _guestDiskUsageRequests[key] = request;
    return request;
  }

  Future<_GuestDiskUsage?> _fetchQemuGuestAgentDiskUsage(
    PveResource guest,
    String key,
  ) async {
    try {
      final response = await _request(
        'GET',
        '/nodes/${guest.node}/qemu/${guest.vmid}/agent/get-fsinfo',
      );
      final usage = _parseGuestAgentDiskUsage(response['data']);
      if (usage != null) {
        _guestDiskUsageCache[key] = _Timed(usage);
        _guestDiskUsageFailedAt.remove(key);
      } else {
        if (!_closed) _guestDiskUsageFailedAt[key] = _now();
      }
      return usage;
    } on ProxmoxApiException catch (error) {
      if (error.code != ProxmoxErrorCode.sessionExpired) {
        if (!_closed) _guestDiskUsageFailedAt[key] = _now();
      }
      return _guestDiskUsageCache[key]?.value;
    } on Object {
      if (!_closed) _guestDiskUsageFailedAt[key] = _now();
      return _guestDiskUsageCache[key]?.value;
    } finally {
      _guestDiskUsageRequests.remove(key);
    }
  }

  Future<GuestConfig> getGuestConfig(PveResource guest) async {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }

    final guestPath = _guestApiPath(guest);
    final path = '/nodes/${guest.node}/$guestPath/${guest.vmid}/config';
    final schemaKey = '${guest.node}/$guestPath';
    final cachedSchema = _editSchemaCache[schemaKey];
    final results = await Future.wait<Object>([
      _request('GET', path),
      cachedSchema == null
          ? _loadEditSchema(schemaKey, path)
          : Future.value(cachedSchema),
    ]);
    final data = (results[0] as Map<String, dynamic>)['data'];
    final editSchema = results[1] as GuestConfigEditSchema;

    if (data is! Map<String, dynamic>) {
      return GuestConfig(
        values: const <String, String>{},
        editSchema: editSchema,
      );
    }

    final config = <String, String>{};
    for (final entry in data.entries) {
      if (entry.key == 'digest') {
        continue;
      }
      config[entry.key] = entry.value?.toString() ?? '';
    }
    return GuestConfig(values: config, editSchema: editSchema);
  }

  /// The guest's Notes (`description`), or '' when none or unreadable.
  Future<String> getGuestNotes(PveResource guest) async {
    if (!guest.isGuest) {
      return '';
    }
    final path =
        '/nodes/${guest.node}/${_guestApiPath(guest)}/${guest.vmid}/config';
    final data = (await _request('GET', path))['data'];
    if (data is Map<String, dynamic>) {
      return data['description']?.toString().trim() ?? '';
    }
    return '';
  }

  Future<void> updateGuestConfig(
    PveResource guest,
    String key,
    String value,
  ) async {
    await updateGuestConfigValues(guest, {key: value});
  }

  Future<void> updateGuestConfigValues(
    PveResource guest,
    Map<String, String> values,
  ) async {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }
    if (values.isEmpty) {
      return;
    }

    final guestPath = _guestApiPath(guest);
    await _request(
      'PUT',
      '/nodes/${guest.node}/$guestPath/${guest.vmid}/config',
      body: values,
    );
  }

  Future<PagedResult<NodeTask>> getNodeTasks(
    String node, {
    int start = 0,
    int limit = 20,
    int? vmid,
  }) async {
    final response = await _getWithParameterFallback(
      '/nodes/$node/tasks',
      queryParameters: {
        'start': '$start',
        'limit': '$limit',
        if (vmid != null) 'vmid': '$vmid',
      },
    );
    final data = response.body['data'];

    if (data is! List) {
      return const PagedResult<NodeTask>(items: <NodeTask>[], hasMore: false);
    }

    // The fallback answer is the whole task list, so cut it before mapping.
    final rows = data.whereType<Map<String, dynamic>>();
    final items = (response.usedFallback ? rows.take(limit) : rows)
        .map(NodeTask.fromJson)
        .toList();
    final visibleItems = items;

    return PagedResult<NodeTask>(
      items: visibleItems,
      hasMore: !response.usedFallback && items.length >= limit,
      nextStart: !response.usedFallback ? start + visibleItems.length : null,
    );
  }

  Future<PagedResult<NodeLogEntry>> getNodeSyslog(
    String node, {
    int? start,
    int limit = 30,
  }) async {
    if (start == null) {
      return _getLatestNodeSyslog(node, limit: limit);
    }

    return _getNodeSyslogPage(node, end: start, limit: limit);
  }

  /// Reads [limit] journal lines, newest page first, newest line first.
  ///
  /// Parameters are those of `GET /nodes/{node}/journal` in pve-manager
  /// (PVE/API2/Nodes.pm): `lastentries` limits the page to the last N lines and
  /// `endcursor` ends it before the given cursor. The data array is
  /// `[firstCursor, line..., lastCursor]` (mini-journalreader `-j`), so the
  /// first element is the cursor to pass as [endCursor] for the next older
  /// page. A page shorter than [limit] is the start of the journal.
  Future<PagedResult<NodeLogEntry>> getNodeJournal(
    String node, {
    String? endCursor,
    int limit = 100,
  }) async {
    final body = await _request(
      'GET',
      '/nodes/$node/journal',
      queryParameters: {
        'lastentries': '$limit',
        'endcursor': ?endCursor,
      },
    );
    final data = body['data'];
    if (data is! List) {
      throw const ProxmoxApiException(
        ProxmoxErrorCode.apiFormatInvalid,
        values: {'statusCode': 200},
      );
    }
    final strings = data.map((e) => e.toString()).toList();
    if (strings.length < 2) {
      return const PagedResult<NodeLogEntry>(
        items: <NodeLogEntry>[],
        hasMore: false,
      );
    }
    final lines = strings.sublist(1, strings.length - 1);
    final items = <NodeLogEntry>[
      for (var i = lines.length - 1; i >= 0; i--)
        NodeLogEntry.fromJournalLine(lines[i], lines.length - i),
    ];
    final more = lines.length >= limit;
    return PagedResult<NodeLogEntry>(
      items: items,
      hasMore: more,
      nextCursor: more ? strings.first : null,
    );
  }

  Future<PagedResult<NodeLogEntry>> _getLatestNodeSyslog(
    String node, {
    required int limit,
  }) async {
    final response = await _getWithParameterFallback(
      '/nodes/$node/syslog',
      queryParameters: {'start': '0', 'limit': '1'},
    );
    final data = response.body['data'];

    if (data is! List) {
      return const PagedResult<NodeLogEntry>(
        items: <NodeLogEntry>[],
        hasMore: false,
      );
    }

    if (response.usedFallback) {
      final items =
          data
              .whereType<Map<String, dynamic>>()
              .map(NodeLogEntry.fromJson)
              .toList()
            ..sort((a, b) => b.lineNumber.compareTo(a.lineNumber));
      return PagedResult<NodeLogEntry>(
        items: items.take(limit).toList(),
        hasMore: false,
      );
    }

    final total = _intValue(response.body['total']);
    if (total <= 0) {
      return const PagedResult<NodeLogEntry>(
        items: <NodeLogEntry>[],
        hasMore: false,
      );
    }

    return _getNodeSyslogPage(node, end: total, limit: limit);
  }

  /// Reads the page of lines that ends just before [end] (exclusive), so the
  /// next page never overlaps this one.
  Future<PagedResult<NodeLogEntry>> _getNodeSyslogPage(
    String node, {
    required int end,
    required int limit,
  }) async {
    final pageSize = limit < end ? limit : end;
    if (pageSize <= 0) {
      return const PagedResult<NodeLogEntry>(
        items: <NodeLogEntry>[],
        hasMore: false,
      );
    }
    final start = end - pageSize;
    final response = await _getWithParameterFallback(
      '/nodes/$node/syslog',
      queryParameters: {'start': '$start', 'limit': '$pageSize'},
    );
    final data = response.body['data'];

    if (data is! List) {
      return const PagedResult<NodeLogEntry>(
        items: <NodeLogEntry>[],
        hasMore: false,
      );
    }

    final items =
        data
            .whereType<Map<String, dynamic>>()
            .map(NodeLogEntry.fromJson)
            .toList()
          ..sort((a, b) => b.lineNumber.compareTo(a.lineNumber));
    final visibleItems = response.usedFallback
        ? items.take(limit).toList()
        : items;

    return PagedResult<NodeLogEntry>(
      items: visibleItems,
      hasMore: !response.usedFallback && items.isNotEmpty && start > 0,
      nextStart: !response.usedFallback && items.isNotEmpty && start > 0
          ? start
          : null,
    );
  }

  Future<NodeTerminalSession> createNodeTerminalSession(String node) async {
    return _createTerminalSession(nodeTerminalApiPath(node));
  }

  /// Opens a terminal session. For QEMU VMs [serial] (for example `serial0`)
  /// selects the serial port that termproxy attaches to.
  Future<NodeTerminalSession> createGuestTerminalSession(
    PveResource guest, {
    String? serial,
  }) async {
    return _createTerminalSession(
      guestTerminalApiPath(guest),
      serial: guest.type == 'qemu' ? serial : null,
    );
  }

  /// Reads the serial port and `vga` settings of a QEMU VM.
  Future<GuestTerminalInfo> getGuestTerminalInfo(PveResource guest) async {
    if (!guest.isGuest || guest.type != 'qemu') {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }
    final response = await _request(
      'GET',
      '/nodes/${guest.node}/qemu/${guest.vmid}/config',
    );
    final data = response['data'];
    return GuestTerminalInfo.fromConfig(
      data is Map<String, dynamic> ? data : const <String, dynamic>{},
    );
  }

  String nodeTerminalApiPath(String node) {
    return '/nodes/$node';
  }

  String guestTerminalApiPath(PveResource guest) {
    if (!guest.isGuest || (guest.type != 'lxc' && guest.type != 'qemu')) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }

    return '/nodes/${guest.node}/${guest.type}/${guest.vmid}';
  }

  static const terminalPingInterval = Duration(seconds: 15);

  Future<ProxmoxTerminalConnection> connectTerminalWebSocket({
    required String apiPath,
    required NodeTerminalSession session,
  }) async {
    final client = _createHttpClient();
    try {
      final socket = await WebSocket.connect(
        _terminalWebSocketUri(apiPath, session).toString(),
        protocols: const <String>['binary'],
        headers: _authenticatedSocketHeaders,
        customClient: client,
      ).timeout(_requestTimeout);
      // dart:io pings every interval and drops the socket when nothing at all
      // (pong or data) arrives for another interval, so a dead link ends the
      // stream within about 30 s and the screen can offer Reconnect.
      socket.pingInterval = terminalPingInterval;

      return ProxmoxTerminalConnection(socket, client);
    } on Object {
      client.close(force: true);
      rethrow;
    }
  }

  Future<void> executeNodePowerAction(
    String node,
    NodePowerAction action,
  ) async {
    await _request(
      'POST',
      '/nodes/$node/status',
      body: {'command': action.command},
    );
  }

  Future<void> executeGuestAction(PveResource guest, GuestAction action) async {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }

    if (!action.isAvailableFor(guest.type)) {
      throw const ProxmoxApiException(ProxmoxErrorCode.unsupportedResourceType);
    }

    final path = switch (guest.type) {
      'qemu' => '/nodes/${guest.node}/qemu/${guest.vmid}/status/${action.api}',
      'lxc' => '/nodes/${guest.node}/lxc/${guest.vmid}/status/${action.api}',
      _ => throw const ProxmoxApiException(
        ProxmoxErrorCode.unsupportedResourceType,
      ),
    };

    await _request('POST', path);
  }

  String _snapshotPath(PveResource guest) {
    if (!guest.isGuest) {
      throw const ProxmoxApiException(ProxmoxErrorCode.guestActionOnly);
    }
    return '/nodes/${guest.node}/${_guestApiPath(guest)}/${guest.vmid}/snapshot';
  }

  static void _requireValidSnapshotName(String name) {
    if (!isValidSnapshotName(name)) {
      throw const FormatException('Invalid snapshot name');
    }
  }

  Future<List<GuestSnapshotEntry>> getGuestSnapshots(PveResource guest) async {
    final response = await _request('GET', _snapshotPath(guest));
    final data = response['data'];
    if (data is! List) {
      return const <GuestSnapshotEntry>[];
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(GuestSnapshotEntry.fromJson)
        .toList();
  }

  /// Returns the task UPID.
  Future<String> createGuestSnapshot(
    PveResource guest, {
    required String name,
    String description = '',
    bool includeRam = false,
  }) async {
    _requireValidSnapshotName(name);
    final body = <String, String>{'snapname': name};
    final trimmed = description.trim();
    if (trimmed.isNotEmpty) {
      body['description'] = trimmed;
    }
    if (includeRam && guest.type == 'qemu') {
      body['vmstate'] = '1';
    }
    final response = await _request('POST', _snapshotPath(guest), body: body);
    return response['data']?.toString() ?? '';
  }

  /// Returns the task UPID.
  Future<String> rollbackGuestSnapshot(PveResource guest, String name) async {
    _requireValidSnapshotName(name);
    final response = await _request(
      'POST',
      '${_snapshotPath(guest)}/$name/rollback',
    );
    return response['data']?.toString() ?? '';
  }

  /// Returns the task UPID.
  Future<String> deleteGuestSnapshot(PveResource guest, String name) async {
    _requireValidSnapshotName(name);
    final response = await _request('DELETE', '${_snapshotPath(guest)}/$name');
    return response['data']?.toString() ?? '';
  }

  /// Polls the task until it stops or [timeout] passes. Returns the last
  /// status seen (still running when it timed out). A failed poll is retried
  /// up to [_taskPollRetries] times, since the task keeps running on the
  /// server; a lost session or a missing permission is raised at once.
  Future<TaskStatus> waitForTask(
    String node,
    String upid, {
    Duration interval = const Duration(seconds: 2),
    Duration timeout = const Duration(minutes: 10),
    void Function(TaskStatus status)? onStatus,
    bool Function()? isCancelled,
  }) async {
    final elapsed = Stopwatch()..start();
    var failedPolls = 0;
    while (true) {
      if (_closed || (isCancelled?.call() ?? false)) {
        // The caller is gone; the task keeps running on the server.
        return const TaskStatus(status: 'running');
      }
      final TaskStatus status;
      try {
        status = await getTaskStatus(node, upid);
      } on Object catch (error) {
        if (_isFatalPollError(error) || ++failedPolls > _taskPollRetries) {
          rethrow;
        }
        await Future<void>.delayed(interval);
        continue;
      }
      failedPolls = 0;
      onStatus?.call(status);
      if (!status.isRunning || elapsed.elapsed >= timeout) {
        return status;
      }
      await Future<void>.delayed(interval);
    }
  }

  static const int _taskPollRetries = 3;

  static bool _isFatalPollError(Object error) {
    return error is ProxmoxApiException &&
        (error.code == ProxmoxErrorCode.sessionExpired ||
            (error.code == ProxmoxErrorCode.requestFailed &&
                error.values['statusCode'] == HttpStatus.forbidden));
  }

  Future<TaskStatus> getTaskStatus(String node, String upid) async {
    final response = await _request('GET', '/nodes/$node/tasks/$upid/status');
    final data = response['data'];
    return TaskStatus.fromJson(
      data is Map<String, dynamic> ? data : const <String, dynamic>{},
    );
  }

  // ---- Admin features: backup, restore, tasks, delete, disks, pools -------

  Future<List<PveNodeStorage>> getNodeStorages(
    String node, {
    String? content,
  }) async {
    final response = await _request(
      'GET',
      '/nodes/${node.trim()}/storage',
      queryParameters: content == null
          ? null
          : {'content': content, 'enabled': '1'},
    );
    final data = response['data'];
    if (data is! List) {
      return const <PveNodeStorage>[];
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(PveNodeStorage.fromJson)
        .where((s) => s.storage.isNotEmpty)
        .toList();
  }

  /// Backup volumes of one storage, optionally only those of [vmid].
  Future<List<PveStorageContent>> getBackupVolumes(
    String node,
    String storage, {
    int? vmid,
  }) async {
    final all = await getNodeStorageContent(node, storage, content: 'backup');
    return vmid == null ? all : all.where((v) => v.vmid == vmid).toList();
  }

  /// Starts a vzdump backup of [guest]. Returns the task UPID.
  Future<String> backupGuest(
    PveResource guest, {
    required String storage,
    BackupMode mode = BackupMode.snapshot,
    BackupCompress compress = BackupCompress.zstd,
  }) async {
    _guestApiPath(guest);
    final response = await _request(
      'POST',
      '/nodes/${guest.node}/vzdump',
      body: {
        'vmid': '${guest.vmid}',
        'storage': storage,
        'mode': mode.name,
        'compress': compress == BackupCompress.none ? '0' : compress.name,
      },
    );
    return response['data']?.toString() ?? '';
  }

  /// Restores [volumeId] (a backup volume) over [vmid] on [node]. The type
  /// ('qemu' or 'lxc') decides the endpoint. Returns the task UPID.
  Future<String> restoreBackup({
    required String node,
    required String type,
    required int vmid,
    required String volumeId,
    String? storage,
    bool force = false,
  }) async {
    final body = <String, String>{'vmid': '$vmid'};
    if (storage != null && storage.isNotEmpty) {
      body['storage'] = storage;
    }
    if (force) {
      body['force'] = '1';
    }
    final String path;
    switch (type) {
      case 'qemu':
        path = '/nodes/$node/qemu';
        body['archive'] = volumeId;
      case 'lxc':
        path = '/nodes/$node/lxc';
        body['ostemplate'] = volumeId;
        body['restore'] = '1';
      default:
        throw const ProxmoxApiException(
          ProxmoxErrorCode.unsupportedResourceType,
        );
    }
    final response = await _request('POST', path, body: body);
    return response['data']?.toString() ?? '';
  }

  /// The task log, [limit] lines from line [start].
  Future<List<TaskLogLine>> getTaskLog(
    String node,
    String upid, {
    int start = 0,
    int limit = 500,
  }) async {
    final response = await _request(
      'GET',
      '/nodes/$node/tasks/$upid/log',
      queryParameters: {'start': '$start', 'limit': '$limit'},
    );
    final data = response['data'];
    if (data is! List) {
      return const <TaskLogLine>[];
    }
    return data
        .whereType<Map<String, dynamic>>()
        .map(TaskLogLine.fromJson)
        .toList();
  }

  Future<void> stopTask(String node, String upid) async {
    await _request('DELETE', '/nodes/$node/tasks/$upid');
  }

  /// Deletes the guest and the disks it uses. [purge] also removes it from
  /// backup/replication job configurations; [destroyUnreferenced] also
  /// destroys disks it owns that its config does not reference (both are
  /// checkboxes in the Proxmox web UI). Returns the task UPID.
  Future<String> deleteGuest(
    PveResource guest, {
    bool purge = false,
    bool destroyUnreferenced = false,
  }) async {
    final path = '/nodes/${guest.node}/${_guestApiPath(guest)}/${guest.vmid}';
    final query = <String, String>{
      if (purge) 'purge': '1',
      if (destroyUnreferenced) 'destroy-unreferenced-disks': '1',
    };
    final response = await _request(
      'DELETE',
      path,
      queryParameters: query.isEmpty ? null : query,
    );
    return response['data']?.toString() ?? '';
  }

  /// Next free VMID (`GET /cluster/nextid`).
  Future<int> getNextVmid() async {
    final response = await _request('GET', '/cluster/nextid');
    return int.tryParse('${response['data']}') ?? 100;
  }

  /// Clones [guest] (`POST /nodes/{node}/{qemu|lxc}/{vmid}/clone`). A linked
  /// clone (`full: false`) never sends a storage. Returns the task UPID.
  Future<String> cloneGuest(
    PveResource guest, {
    required int newVmid,
    String? name,
    required bool full,
    String? storage,
    String? target,
    String? pool,
  }) async {
    final type = _guestApiPath(guest);
    String? clean(String? v) => v == null || v.trim().isEmpty ? null : v.trim();
    final response = await _request(
      'POST',
      '/nodes/${guest.node}/$type/${guest.vmid}/clone',
      body: {
        'newid': '$newVmid',
        if (clean(name) != null) 'name': clean(name)!,
        'full': full ? '1' : '0',
        if (full && clean(storage) != null) 'storage': clean(storage)!,
        if (clean(target) != null) 'target': clean(target)!,
        if (clean(pool) != null) 'pool': clean(pool)!,
      },
    );
    return response['data']?.toString() ?? '';
  }

  /// Converts [guest] to a template (`POST .../template`). Cannot be undone.
  Future<String> convertToTemplate(PveResource guest) async {
    final type = _guestApiPath(guest);
    final response = await _request(
      'POST',
      '/nodes/${guest.node}/$type/${guest.vmid}/template',
    );
    return response['data']?.toString() ?? '';
  }

  /// Whether the user may clone and convert [guest] (VM.Clone and VM.Allocate
  /// on its path). True when the permissions cannot be read.
  Future<bool> canCloneGuest(PveResource guest) async {
    try {
      final path = '/vms/${guest.vmid}';
      final response = await _request(
        'GET',
        '/access/permissions',
        queryParameters: {'path': path},
      );
      final data = response['data'];
      if (data is! Map) return true;
      final privs = data[path];
      if (privs is! Map) return false;
      return privs.containsKey('VM.Clone') && privs.containsKey('VM.Allocate');
    } on Object {
      return true;
    }
  }

  /// Changes the description of a snapshot.
  Future<void> updateSnapshotDescription(
    PveResource guest,
    String name,
    String description,
  ) async {
    _requireValidSnapshotName(name);
    await _request(
      'PUT',
      '${_snapshotPath(guest)}/$name/config',
      body: {'description': description},
    );
  }

  /// Grows a disk or volume. [size] is `+10G` (relative) or `32G` (absolute).
  Future<void> resizeGuestDisk(
    PveResource guest, {
    required String disk,
    required String size,
  }) async {
    if (!diskKeyPattern.hasMatch(disk) || !isValidDiskSize(size)) {
      throw const FormatException('Invalid disk or size');
    }
    await _request(
      'PUT',
      '/nodes/${guest.node}/${_guestApiPath(guest)}/${guest.vmid}/resize',
      body: {'disk': disk, 'size': size.trim()},
    );
  }

  /// Moves a VM disk (move_disk) or container volume (move_volume) to
  /// [storage]. Returns the task UPID.
  Future<String> moveGuestDisk(
    PveResource guest, {
    required String disk,
    required String storage,
    bool deleteSource = true,
  }) async {
    if (!diskKeyPattern.hasMatch(disk)) {
      throw const FormatException('Invalid disk');
    }
    final isQemu = _guestApiPath(guest) == 'qemu';
    final response = await _request(
      'POST',
      '/nodes/${guest.node}/${_guestApiPath(guest)}/${guest.vmid}/'
          '${isQemu ? 'move_disk' : 'move_volume'}',
      body: {
        isQemu ? 'disk' : 'volume': disk,
        'storage': storage,
        'delete': deleteSource ? '1' : '0',
      },
    );
    return response['data']?.toString() ?? '';
  }

  /// Mounts [volumeId] (for example `local:iso/debian.iso`) as a CD-ROM on
  /// [slot] (for example `ide2`). VMs only.
  Future<void> mountIso(
    PveResource guest, {
    required String slot,
    required String volumeId,
  }) async {
    if (guest.type != 'qemu' || !diskKeyPattern.hasMatch(slot)) {
      throw const FormatException('Invalid CD-ROM slot');
    }
    await updateGuestConfig(guest, slot, '$volumeId,media=cdrom');
  }

  /// Ejects the medium of the CD-ROM in [slot]. VMs only.
  Future<void> ejectIso(PveResource guest, {required String slot}) async {
    if (guest.type != 'qemu' || !diskKeyPattern.hasMatch(slot)) {
      throw const FormatException('Invalid CD-ROM slot');
    }
    await updateGuestConfig(guest, slot, 'none,media=cdrom');
  }

  String _guestApiPath(PveResource guest) {
    return switch (guest.type) {
      'qemu' => 'qemu',
      'lxc' => 'lxc',
      _ => throw const ProxmoxApiException(
        ProxmoxErrorCode.unsupportedResourceType,
      ),
    };
  }

  /// Largest response body the client accepts. A real cluster answer is far
  /// below this; the cap stops a hostile host from streaming the app out of
  /// memory inside the request timeout.
  static const int maxResponseBytes = 32 * 1024 * 1024;

  Future<Uint8List> _readCappedBody(HttpClientResponse response) async {
    if (response.contentLength > maxResponseBytes) {
      throw const ProxmoxApiException(ProxmoxErrorCode.responseTooLarge);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > maxResponseBytes) {
        throw const ProxmoxApiException(ProxmoxErrorCode.responseTooLarge);
      }
    }
    return bytes.takeBytes();
  }

  Future<_ApiResponse> _getWithParameterFallback(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    try {
      final body = await _request(
        'GET',
        path,
        queryParameters: queryParameters,
      );
      return _ApiResponse(body: body, usedFallback: false);
    } on ProxmoxApiException catch (error) {
      if (queryParameters == null || !_isParameterVerificationFailure(error)) {
        rethrow;
      }
      final body = await _request('GET', path);
      return _ApiResponse(body: body, usedFallback: true);
    }
  }

  void close() {
    _closed = true;
    _ticket = null;
    _csrfToken = null;
    _ticketIssuedAt = null;
    _apiTokenAuthenticated = false;
    unawaited(_reauthRequests.close());
    _nodeThermalStateCache.clear();
    _guestDiskUsageCache.clear();
    _nodeThermalStateRequests.clear();
    _guestDiskUsageRequests.clear();
    _nodeThermalAttemptedAt.clear();
    _guestDiskUsageFailedAt.clear();
    _editSchemaCache.clear();
    _thermalPreloadQueued.clear();
    _httpClient.close(force: true);
  }

  Future<NodeTerminalSession> _createTerminalSession(
    String apiPath, {
    String? serial,
  }) async {
    final response = await _request(
      'POST',
      '$apiPath/termproxy',
      body: serial == null ? null : {'serial': serial},
    );
    final data = response['data'];

    if (data is! Map<String, dynamic>) {
      throw const ProxmoxApiException(ProxmoxErrorCode.terminalSessionInvalid);
    }

    return NodeTerminalSession.fromJson(data);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, String>? body,
    Map<String, String>? queryParameters,
    bool needsAuth = true,
    String? authTicket,
    String? csrfToken,
  }) async {
    if (_closed) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }
    final usesSessionTicket = needsAuth && authTicket == null && !usesApiToken;
    if (usesSessionTicket && _ticketNeedsRenewal) {
      try {
        await _refreshSession();
      } on ProxmoxTfaRequiredException {
        // The old ticket may still be valid; the request tries it and
        // reauthRequired already tells the UI to ask for the code.
      }
    }
    final sentTicket = _ticket;

    Future<Map<String, dynamic>> send() => _send(
      method,
      path,
      body: body,
      queryParameters: queryParameters,
      needsAuth: needsAuth,
      authTicket: authTicket,
      csrfToken: csrfToken,
    );

    if (!usesSessionTicket || sentTicket == null) {
      return send();
    }

    var retried = false;
    try {
      try {
        return await send();
      } on ProxmoxApiException catch (error) {
        if (error.code != ProxmoxErrorCode.sessionExpired ||
            !await _refreshSession(failedTicket: sentTicket)) {
          rethrow;
        }
      }
      retried = true;
      return await send();
    } on ProxmoxApiException catch (error) {
      // A ticket that was just issued and still gets a 401 is dead too, so
      // after a retry it is cleared even though it differs from sentTicket.
      if (error.code == ProxmoxErrorCode.sessionExpired &&
          (retried || _ticket == sentTicket)) {
        _ticket = null;
        _csrfToken = null;
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? body,
    Map<String, String>? queryParameters,
    bool needsAuth = true,
    String? authTicket,
    String? csrfToken,
  }) async {
    // Background work (task polls, preloads) can outlive close(); fail with a
    // handled error instead of the raw StateError from the closed HttpClient.
    if (_closed) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }
    final timeout = needsAuth && method != 'GET' && method != 'OPTIONS'
        ? _writeTimeout
        : _requestTimeout;
    if (_closed) {
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }
    final uri = _apiUri(path, queryParameters: queryParameters);
    // Future.timeout does not cancel the connect; a late connection would
    // otherwise leak, so abort it once the timeout already fired.
    var abandoned = false;
    final request = await _httpClient
        .openUrl(method, uri)
        .then((request) {
          if (abandoned) {
            request.done.ignore();
            request.abort();
          }
          return request;
        })
        .timeout(
          timeout,
          onTimeout: () {
            abandoned = true;
            throw TimeoutException('Connecting to $uri timed out', timeout);
          },
        );
    request.followRedirects = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');

    if (needsAuth) {
      if (authTicket != null) {
        request.headers.set(
          HttpHeaders.cookieHeader,
          'PVEAuthCookie=$authTicket',
        );
        if (method != 'GET' && csrfToken != null) {
          request.headers.set('CSRFPreventionToken', csrfToken);
        }
      } else if (usesApiToken) {
        request.headers.set(
          HttpHeaders.authorizationHeader,
          _apiTokenAuthorizationValue,
        );
      } else {
        final ticket = _ticket;
        if (ticket == null) {
          throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
        }
        request.headers.set(HttpHeaders.cookieHeader, 'PVEAuthCookie=$ticket');
        final token = csrfToken ?? _csrfToken;
        if (method != 'GET' && token != null) {
          request.headers.set('CSRFPreventionToken', token);
        }
      }
    }

    if (body != null) {
      final payload = Uri(queryParameters: body).query;
      final payloadBytes = utf8.encode(payload);
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      request.contentLength = payloadBytes.length;
      request.add(payloadBytes);
    } else if (method != 'GET') {
      request.contentLength = 0;
    }

    final HttpClientResponse response;
    final Uint8List content;
    try {
      response = await request.close().timeout(timeout);
      content = await _readCappedBody(response).timeout(timeout);
    } on TimeoutException {
      request.abort();
      rethrow;
    }

    if (response.isRedirect) {
      final location = response.headers.value(HttpHeaders.locationHeader);
      throw ProxmoxApiException(
        ProxmoxErrorCode.redirectResponse,
        values: {
          'statusCode': response.statusCode,
          'location': location == null ? '' : ' -> $location',
        },
      );
    }

    // Checked before decoding: a proxy may answer 401 with a non-JSON body.
    if (response.statusCode == HttpStatus.unauthorized &&
        needsAuth &&
        hasActiveSession) {
      if (!usesApiToken && authTicket == null) {
        // _request decides whether the ticket can be renewed.
        throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
      }
      _ticket = null;
      _csrfToken = null;
      _apiTokenAuthenticated = false;
      throw const ProxmoxApiException(ProxmoxErrorCode.sessionExpired);
    }

    final Object? decoded;
    try {
      decoded = content.isEmpty
          ? <String, dynamic>{}
          : await decodeJsonBytesOffThread(content);
    } on FormatException {
      // Only the head of the body is shown, so decode just that much.
      final head = content.length > 4096 ? content.sublist(0, 4096) : content;
      throw nonJsonResponseException(
        uri,
        response,
        utf8.decode(head, allowMalformed: true),
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ProxmoxApiException(
        ProxmoxErrorCode.apiFormatInvalid,
        values: {'statusCode': response.statusCode},
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message = _errorMessage(decoded);
      throw ProxmoxApiException(
        ProxmoxErrorCode.requestFailed,
        message: message,
        values: {'statusCode': response.statusCode},
      );
    }

    return decoded;
  }

  /// PVE puts the per-field reasons of a 400 in `errors`, next to a generic
  /// `message`. The message stays first so callers can still match on it.
  static String? _errorMessage(Map<String, dynamic> body) {
    final message = body['message']?.toString().trim() ?? '';
    final errors = body['errors'];
    final details = errors is Map
        ? errors.entries.map((entry) => '${entry.key}: ${entry.value}')
        : const Iterable<String>.empty();
    final text = [if (message.isNotEmpty) message, ...details].join('\n');
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> _loginData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const ProxmoxApiException(ProxmoxErrorCode.loginResponseInvalid);
    }
    return data;
  }

  void _storeLoginData(Map<String, dynamic> data) {
    final ticket = data['ticket'];
    final csrfToken = data['CSRFPreventionToken'];

    // Validate first so a bad response never replaces a working session.
    if (ticket is! String ||
        ticket.isEmpty ||
        csrfToken is! String ||
        csrfToken.isEmpty) {
      throw const ProxmoxApiException(ProxmoxErrorCode.loginTicketMissing);
    }
    _ticket = ticket;
    _csrfToken = csrfToken;
    _ticketIssuedAt = _now();
    _renewFailedAt = null;
    _reauthRequired = false;
  }

  bool get _ticketNeedsRenewal {
    final issuedAt = _ticketIssuedAt;
    return _ticket != null &&
        issuedAt != null &&
        _now().difference(issuedAt) >= ticketRenewAfter;
  }

  /// Gets a fresh ticket without asking the user again. [failedTicket] is the
  /// ticket a request was rejected with; if another request already replaced
  /// it, there is nothing left to do.
  Future<bool> _refreshSession({String? failedTicket}) {
    final current = _ticket;
    if (failedTicket != null && current != null && current != failedTicket) {
      return Future.value(true);
    }
    final failedAt = _renewFailedAt;
    if (failedAt != null && _now().difference(failedAt) < renewCooldown) {
      return Future.value(false);
    }
    return _sessionRefresh ??= _renewSession().whenComplete(() {
      _sessionRefresh = null;
    });
  }

  Future<bool> _renewSession() async {
    final ticket = _ticket;
    if (ticket != null) {
      try {
        // PVE accepts the current ticket as the password of a renewal.
        final response = await _request(
          'POST',
          '/access/ticket',
          body: {'username': userId, 'password': ticket},
          needsAuth: false,
        );
        final data = _loginData(response);
        if (!_boolValue(data['NeedTFA']) &&
            !_isTicketChallenge(data['ticket'])) {
          _storeLoginData(data);
          return true;
        }
      } on Object {
        // Fall through to a plain login.
      }
    }
    if (password.isEmpty) {
      _renewFailedAt = _now();
      return false;
    }
    try {
      await login();
      return true;
    } on ProxmoxTfaRequiredException {
      _renewFailedAt = _now();
      if (!_reauthRequired && !_closed) {
        _reauthRequired = true;
        _reauthRequests.add(null);
      }
      rethrow;
    } on Object {
      _renewFailedAt = _now();
      return false;
    }
  }

  Uri _apiUri(String path, {Map<String, String>? queryParameters}) {
    final base = Uri.parse(origin);
    final apiPath = path.startsWith('/') ? path.substring(1) : path;
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      pathSegments: [
        'api2',
        'json',
        ...apiPath.split('/').where((segment) => segment.isNotEmpty),
      ],
      queryParameters: queryParameters,
    );
  }

  Uri _consoleUri(String path, Map<String, String> queryParameters) {
    final base = Uri.parse(origin);
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: path,
      queryParameters: queryParameters,
    );
  }

  Uri _terminalWebSocketUri(String apiPath, NodeTerminalSession session) {
    final base = Uri.parse(origin);
    final normalizedPath = apiPath.startsWith('/')
        ? apiPath.substring(1)
        : apiPath;
    return Uri(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      host: base.host,
      port: base.hasPort ? base.port : null,
      pathSegments: [
        'api2',
        'json',
        ...normalizedPath.split('/').where((segment) => segment.isNotEmpty),
        'vncwebsocket',
      ],
      queryParameters: {'port': '${session.port}', 'vncticket': session.ticket},
    );
  }

  HttpClient _createHttpClient() {
    return HttpClient()
      ..connectionTimeout = const Duration(seconds: 15)
      ..badCertificateCallback =
          (X509Certificate cert, String host, int port) =>
              acceptCertificate(cert, host: host);
  }

  /// Decides on a certificate the system does not trust: only the pinned
  /// one passes, and only when the server allows self-signed certificates.
  /// When the callback reports a [host], it must be this server's own host:
  /// a pin is never adopted or matched for any other host.
  bool acceptCertificate(X509Certificate cert, {String? host}) {
    if (host != null && host.toLowerCase() != this.host.toLowerCase()) {
      return false;
    }
    final fingerprint = certificateFingerprint(cert.der);
    switch (judgeCertificate(
      ignoreErrors: ignoreCertificateErrors,
      pin: _certificatePin,
      fingerprint: fingerprint,
    )) {
      case CertificateVerdict.accept:
        return true;
      case CertificateVerdict.adopt:
        _certificatePin = fingerprint;
        adoptedFingerprint = fingerprint;
        return true;
      case CertificateVerdict.reject:
        // Only a server that allows self-signed certificates can be asked
        // to trust one; otherwise a dialog could never fix the connection.
        if (ignoreCertificateErrors) {
          rejectedFingerprint = fingerprint;
        }
        return false;
    }
  }

  static int _typeRank(String type) {
    return switch (type) {
      'node' => 0,
      'qemu' => 1,
      'lxc' => 2,
      'storage' => 3,
      _ => 4,
    };
  }

  _GuestDiskUsage? _cachedGuestDiskUsage(PveResource guest) {
    final key = _guestDiskUsageCacheKey(guest);
    if (key == null) {
      return null;
    }
    return _guestDiskUsageCache[key]?.value;
  }

  static bool _shouldLoadGuestDiskUsage(PveResource guest) {
    return guest.type == 'qemu' &&
        guest.vmid != null &&
        guest.status == 'running';
  }

  static String? _guestDiskUsageCacheKey(PveResource guest) {
    final vmid = guest.vmid;
    if (guest.type != 'qemu' || vmid == null) {
      return null;
    }
    return '${guest.node}/$vmid';
  }

  static _GuestDiskUsage? _parseGuestAgentDiskUsage(Object? value) {
    final entries = _guestAgentFileSystems(value);
    if (entries.isEmpty) {
      return null;
    }

    var used = 0;
    var total = 0;
    final seenMounts = <String>{};

    for (final entry in entries) {
      if (!_isRealGuestFileSystem(entry)) {
        continue;
      }

      final entryTotal = _intValue(
        entry['total-bytes'] ?? entry['total_bytes'] ?? entry['total'],
      );
      final entryUsed = _intValue(
        entry['used-bytes'] ?? entry['used_bytes'] ?? entry['used'],
      );
      if (entryTotal <= 0 || entryUsed < 0) {
        continue;
      }

      final mountKey = _guestFileSystemMountKey(entry);
      if (mountKey != null && !seenMounts.add(mountKey)) {
        continue;
      }

      used += entryUsed > entryTotal ? entryTotal : entryUsed;
      total += entryTotal;
    }

    if (total <= 0) {
      return null;
    }
    return _GuestDiskUsage(used: used, total: total);
  }

  static List<Map<String, dynamic>> _guestAgentFileSystems(Object? value) {
    final rawEntries = switch (value) {
      {'result': final Object? result} => result,
      {'data': final Object? data} => data,
      _ => value,
    };
    if (rawEntries is! Iterable) {
      return const <Map<String, dynamic>>[];
    }
    return rawEntries.whereType<Map<String, dynamic>>().toList();
  }

  static bool _isRealGuestFileSystem(Map<String, dynamic> entry) {
    final type = entry['type']?.toString().trim().toLowerCase();
    const pseudoTypes = <String>{
      'autofs',
      'bpf',
      'cgroup',
      'cgroup2',
      'configfs',
      'debugfs',
      'devpts',
      'devtmpfs',
      'efivarfs',
      'fusectl',
      'hugetlbfs',
      'mqueue',
      'nsfs',
      'proc',
      'pstore',
      'ramfs',
      'securityfs',
      'squashfs',
      'sysfs',
      'tmpfs',
      'tracefs',
    };
    if (type == null || type.isEmpty) {
      return true;
    }
    return !pseudoTypes.contains(type);
  }

  static String? _guestFileSystemMountKey(Map<String, dynamic> entry) {
    final mountpoint = entry['mountpoint']?.toString().trim();
    if (mountpoint != null && mountpoint.isNotEmpty) {
      return mountpoint.toLowerCase();
    }
    final name = entry['name']?.toString().trim();
    if (name != null && name.isNotEmpty) {
      return name.toLowerCase();
    }
    return null;
  }

  static bool _isParameterVerificationFailure(ProxmoxApiException error) {
    if (error.code != ProxmoxErrorCode.requestFailed) {
      return false;
    }
    return error.message?.toLowerCase().contains(
          'parameter verification failed',
        ) ??
        false;
  }

  static int _intValue(Object? value) {
    if (value is num) {
      return value.round();
    }
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static bool _boolValue(Object? value) {
    if (value is bool) {
      return value;
    }
    if (value is num) {
      return value != 0;
    }
    final normalized = value?.toString().toLowerCase();
    return normalized == '1' || normalized == 'true' || normalized == 'yes';
  }

  static bool _isTicketChallenge(Object? value) {
    return value?.toString().contains(':!tfa!') ?? false;
  }

  static String _diskDevicePath(Map<String, dynamic> disk) {
    return disk['devpath']?.toString().trim() ?? '';
  }

  static void _writePveDiskSmartOutput(
    StringBuffer output,
    _PveDiskSmartResult result,
  ) {
    final device = _diskDevicePath(result.disk);
    if (device.isEmpty) {
      return;
    }

    final diskType = result.disk['type']?.toString().toLowerCase() ?? '';
    output.writeln(
      diskType == 'nvme' ? 'smartctl $device -d nvme' : 'smartctl $device',
    );
    final model = _normalizePveDiskModel(result.disk['model']);
    if (model.isNotEmpty) {
      output.writeln(
        diskType == 'nvme' ? 'Model Number: $model' : 'Device Model: $model',
      );
    }

    final data = result.response?['data'];
    if (data is! Map<String, dynamic>) {
      return;
    }
    final temperature = _pveSmartTemperature(data);
    if (temperature != null) {
      output.writeln('Current Drive Temperature: $temperature C');
    }
  }

  static String _normalizePveDiskModel(Object? value) {
    return value
            ?.toString()
            .trim()
            .replaceAll(RegExp(r'^_+|_+$'), '')
            .replaceAll('_', ' ') ??
        '';
  }

  static num? _pveSmartTemperature(Map<String, dynamic> data) {
    final directTemperature = data['temperature'];
    if (directTemperature is num) {
      return directTemperature;
    }
    final parsedDirectTemperature = num.tryParse(
      directTemperature?.toString() ?? '',
    );
    if (parsedDirectTemperature != null) {
      return parsedDirectTemperature;
    }

    final text = data['text']?.toString() ?? '';
    final textTemperature = RegExp(
      r'^Temperature:\s*([-+]?\d+(?:\.\d+)?)\s*(?:C|Celsius)\b',
      caseSensitive: false,
      multiLine: true,
    ).firstMatch(text);
    if (textTemperature != null) {
      return num.tryParse(textTemperature.group(1)!);
    }

    final attributes = data['attributes'];
    if (attributes is! List) {
      return null;
    }
    Map<String, dynamic>? temperatureAttribute;
    for (final attribute in attributes.whereType<Map<String, dynamic>>()) {
      final id = attribute['id']?.toString();
      final name = attribute['name']?.toString().toLowerCase() ?? '';
      if (id == '194' || name == 'temperature_celsius') {
        temperatureAttribute = attribute;
        break;
      }
      if (temperatureAttribute == null &&
          name.contains('temperature') &&
          !name.contains('throttle')) {
        temperatureAttribute = attribute;
      }
    }
    if (temperatureAttribute == null) {
      return null;
    }

    final raw = temperatureAttribute['raw']?.toString() ?? '';
    final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(raw);
    if (match != null) {
      return num.tryParse(match.group(0)!);
    }
    return null;
  }
}

class _PveDiskSmartResult {
  const _PveDiskSmartResult({required this.disk, this.response});

  final Map<String, dynamic> disk;
  final Map<String, dynamic>? response;
}

class _ApiResponse {
  const _ApiResponse({required this.body, required this.usedFallback});

  final Map<String, dynamic> body;
  final bool usedFallback;
}

class _GuestDiskUsage {
  const _GuestDiskUsage({required this.used, required this.total});

  final int used;
  final int total;
}

class ProxmoxTerminalConnection {
  ProxmoxTerminalConnection(
    this.socket,
    this._httpClient, {
    this.closeTimeout = const Duration(seconds: 3),
  });

  final WebSocket socket;
  final HttpClient _httpClient;

  /// How long to wait for the peer's close frame before dropping the socket.
  final Duration closeTimeout;

  Future<void> close([int? code, String? reason]) async {
    try {
      // WebSocket.close waits for the peer's close frame. On a dead or
      // half-open link that never comes, so give up and force-close.
      await socket.close(code, reason).timeout(closeTimeout);
    } on Object {
      // Timed out or already broken: the forced close below ends it.
    } finally {
      _httpClient.close(force: true);
    }
  }

  void dispose() {
    _httpClient.close(force: true);
  }
}
