import 'dart:async';
import 'dart:convert';
import 'dart:io' show HandshakeException, SocketException, TlsException, WebSocket;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:pve_manager/data/models/node_hardware.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

/// Sent once before the probe. Keeps the probe out of root's shell history
/// (bash would otherwise write it to ~/.bash_history when the session ends).
const nodeHardwareProbeInit =
    "unset HISTFILE; set +o history 2>/dev/null; stty -echo 2>/dev/null; PS1=''; export PS1\n";

/// Fixed, read-only POSIX sh probe. No user input is interpolated into it.
const nodeHardwareProbeScript =
    r'''for h in /sys/class/hwmon/hwmon*; do n=$(cat $h/name 2>/dev/null); for t in $h/temp*_input; do [ -r "$t" ] || continue; b=${t%_input}; printf 'T|%s|%s|%s|%s\n' "$n" "${b##*/}" "$(cat ${b}_label 2>/dev/null)" "$(cat $t 2>/dev/null)"; done; for f in $h/fan*_input; do [ -e "$f" ] || continue; b=${f%_input}; printf 'F|%s|%s|%s|%s|%s\n' "$n" "${b##*/}" "$(cat ${b}_label 2>/dev/null)" "$(cat $f 2>/dev/null)" "$(cat ${b}_fault 2>/dev/null)"; done; done; for z in /sys/class/thermal/thermal_zone*; do printf 'Z|%s|%s\n' "$(cat $z/type 2>/dev/null)" "$(cat $z/temp 2>/dev/null)"; done; for i in /sys/class/net/*; do [ -e $i/device ] || [ -d $i/bonding ] || continue; printf 'N|%s|%s|%s|%s\n' "${i##*/}" "$(cat $i/speed 2>/dev/null)" "$(cat $i/duplex 2>/dev/null)" "$(cat $i/operstate 2>/dev/null)"; done''';

final _ansiPattern = RegExp(
  r'\x1B(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-Z\\-_])',
);

/// Removes ANSI escape sequences and carriage returns.
String stripTerminalControl(String raw) =>
    raw.replaceAll(_ansiPattern, '').replaceAll('\r', '');

class ProbeExtraction {
  const ProbeExtraction({
    required this.sawBegin,
    required this.lines,
    required this.rest,
  });

  /// True once a BEGIN marker line was seen.
  final bool sawBegin;

  /// Lines between a BEGIN and END marker, or null while incomplete.
  final List<String>? lines;

  /// Unconsumed buffer to keep for the next chunk.
  final String rest;
}

String probeBeginMarker(String nonce) => '__PVEM_${nonce}_BEGIN__';
String probeEndMarker(String nonce) => '__PVEM_${nonce}_END__';

/// Finds the first complete marked block. Markers must be whole lines, so the
/// echoed command (which contains them inside printf) never matches.
ProbeExtraction extractProbeBlock(String buffer, String nonce) {
  final clean = stripTerminalControl(buffer);
  final begin = probeBeginMarker(nonce);
  final end = probeEndMarker(nonce);
  final lines = clean.split('\n');
  final beginIndex = lines.indexWhere((l) => l.trim() == begin);
  if (beginIndex < 0) {
    return ProbeExtraction(sawBegin: false, lines: null, rest: clean);
  }
  final endIndex = lines.indexWhere((l) => l.trim() == end, beginIndex + 1);
  if (endIndex < 0) {
    return ProbeExtraction(
      sawBegin: true,
      lines: null,
      rest: lines.skip(beginIndex).join('\n'),
    );
  }
  return ProbeExtraction(
    sawBegin: true,
    lines: lines.sublist(beginIndex + 1, endIndex),
    rest: lines.skip(endIndex + 1).join('\n'),
  );
}

/// Byte-less text channel to a shell, so the probe can be tested with a fake.
abstract class ProbeTransport {
  Stream<String> get output;
  void send(String data);
  Future<void> close();
}

typedef ProbeTransportFactory = Future<ProbeTransport> Function();

/// Why a probe ended unavailable. [label] is the short text shown in the UI.
enum ProbeFailure {
  tls('tls'),
  auth('auth'),
  connect('connect'),
  timeout('timeout'),
  closed('closed'),
  parse('parse');

  const ProbeFailure(this.label);
  final String label;
}

/// Thrown by a transport when the session cannot be opened.
class ProbeException implements Exception {
  const ProbeException(this.failure);
  final ProbeFailure failure;

  @override
  String toString() => 'ProbeException(${failure.label})';
}

/// Maps an error from opening the session to a short failure reason.
ProbeFailure classifyProbeError(Object error) {
  if (error is ProbeException) {
    return error.failure;
  }
  if (error is TimeoutException) {
    return ProbeFailure.timeout;
  }
  if (error is HandshakeException || error is TlsException) {
    return ProbeFailure.tls;
  }
  if (error is ProxmoxApiException) {
    return switch (error.code) {
      ProxmoxErrorCode.sessionExpired ||
      ProxmoxErrorCode.twoFactorRequired => ProbeFailure.auth,
      _ => ProbeFailure.connect,
    };
  }
  if (error is SocketException) {
    return ProbeFailure.connect;
  }
  final text = error.toString().toLowerCase();
  if (text.contains('certificate') || text.contains('handshake')) {
    return ProbeFailure.tls;
  }
  if (text.contains('401') || text.contains('403')) {
    return ProbeFailure.auth;
  }
  return ProbeFailure.connect;
}

/// Node shell over the existing termproxy + vncwebsocket transport.
class NodeShellProbeTransport implements ProbeTransport {
  NodeShellProbeTransport._(this._connection) {
    _subscription = _connection.socket.listen(
      _onMessage,
      onDone: () {
        _ping.cancel();
        _failAuth(const ProbeException(ProbeFailure.closed));
        unawaited(_controller.close());
      },
      onError: (Object _) {
        _ping.cancel();
        _failAuth(const ProbeException(ProbeFailure.closed));
        unawaited(_controller.close());
      },
    );
    _ping = Timer.periodic(const Duration(seconds: 30), (_) {
      _safeAdd('2');
    });
  }

  static Future<NodeShellProbeTransport> open(
    ProxmoxClient client,
    String node,
  ) async {
    final session = await client.createNodeTerminalSession(node);
    final connection = await client.connectTerminalWebSocket(
      apiPath: client.nodeTerminalApiPath(node),
      session: session,
    );
    final transport = NodeShellProbeTransport._(connection);
    connection.socket.add('${session.user}:${session.ticket}\n');
    // Like the terminal screen: nothing else is sent until the server has
    // answered "OK". Frames sent before that are dropped by termproxy, which
    // left the probe waiting for markers that never came.
    try {
      await transport._authenticated.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw const ProbeException(ProbeFailure.timeout),
      );
    } on Object {
      await transport.close();
      rethrow;
    }
    connection.socket.add('1:500:50:');
    return transport;
  }

  final Completer<void> _authenticated = Completer<void>();

  final ProxmoxTerminalConnection _connection;
  final StreamController<String> _controller = StreamController<String>();
  late final StreamSubscription<dynamic> _subscription;
  late final Timer _ping;
  var _authDone = false;

  void _failAuth(ProbeException error) {
    if (!_authenticated.isCompleted) {
      _authenticated.completeError(error);
    }
  }

  @override
  Stream<String> get output => _controller.stream;

  void _onMessage(dynamic message) {
    String text;
    if (message is String) {
      text = message;
    } else if (message is List<int>) {
      text = utf8.decode(
        message is Uint8List ? message : Uint8List.fromList(message),
        allowMalformed: true,
      );
    } else {
      return;
    }
    if (!_authDone) {
      // The first reply is "OK" on success; anything else is an auth failure.
      if (!text.startsWith('OK')) {
        _failAuth(const ProbeException(ProbeFailure.auth));
        return;
      }
      _authDone = true;
      if (!_authenticated.isCompleted) {
        _authenticated.complete();
      }
      text = text.substring(2);
    }
    if (text.isNotEmpty && !_controller.isClosed) {
      _controller.add(text);
    }
  }

  @override
  void send(String data) {
    _safeAdd('0:${utf8.encode(data).length}:$data');
  }

  // The socket may already be closed by the remote side; adding then throws.
  void _safeAdd(String data) {
    final socket = _connection.socket;
    if (socket.readyState != WebSocket.open) {
      return;
    }
    try {
      socket.add(data);
    } on StateError {
      // Closed between the check and the write; onDone handles teardown.
    }
  }

  @override
  Future<void> close() async {
    _ping.cancel();
    _failAuth(const ProbeException(ProbeFailure.closed));
    await _subscription.cancel();
    await _controller.close();
    await _connection.close();
  }
}

enum NodeHardwareProbeState { idle, connecting, available, unavailable }

/// Keeps ONE shell session open for a node screen visit and re-runs the probe
/// periodically on it. Never reconnects: each PVE shell creates a task entry.
class NodeHardwareProbe extends ChangeNotifier {
  NodeHardwareProbe({
    required this.transportFactory,
    this.interval = const Duration(seconds: 20),
    this.beginTimeout = const Duration(seconds: 20),
    this.shouldRun,
    String? nonce,
  }) : nonce = nonce ?? _randomNonce();

  final ProbeTransportFactory transportFactory;
  final Duration interval;
  final Duration beginTimeout;
  final bool Function()? shouldRun;
  final String nonce;

  NodeHardwareProbeState _state = NodeHardwareProbeState.idle;
  NodeHardware? _hardware;
  ProbeTransport? _transport;
  StreamSubscription<String>? _subscription;
  Timer? _beginTimer;
  Timer? _intervalTimer;
  String _buffer = '';
  final StringBuffer _pending = StringBuffer();
  var _started = false;
  var _disposed = false;

  NodeHardwareProbeState get state => _state;
  NodeHardware? get hardware => _hardware;

  ProbeFailure? _failure;

  /// Why the probe ended unavailable, or null.
  ProbeFailure? get failure => _failure;

  static String _randomNonce() {
    final random = Random.secure();
    return List.generate(
      12,
      (_) => random.nextInt(36).toRadixString(36),
    ).join();
  }

  String get _probeCommand =>
      "printf '\\n${probeBeginMarker(nonce)}\\n'; "
      '$nodeHardwareProbeScript; '
      "printf '${probeEndMarker(nonce)}\\n'\n";

  /// Opens the single session. A second call does nothing.
  Future<void> start() async {
    if (_started || _disposed) {
      return;
    }
    _started = true;
    _setState(NodeHardwareProbeState.connecting);
    try {
      final transport = await transportFactory();
      if (_disposed) {
        await transport.close();
        return;
      }
      _transport = transport;
      _subscription = transport.output.listen(
        _onOutput,
        onDone: () {
          if (_state != NodeHardwareProbeState.unavailable) {
            _markUnavailable(ProbeFailure.closed);
          }
        },
      );
      transport.send(nodeHardwareProbeInit);
      transport.send(_probeCommand);
      _beginTimer = Timer(beginTimeout, () {
        if (_state == NodeHardwareProbeState.connecting) {
          _markUnavailable(ProbeFailure.timeout);
        }
      });
      _intervalTimer = Timer.periodic(interval, (_) {
        if (_state == NodeHardwareProbeState.available &&
            (shouldRun?.call() ?? true)) {
          _transport?.send(_probeCommand);
        }
      });
    } on Object catch (error) {
      _markUnavailable(classifyProbeError(error));
    }
  }

  void _onOutput(String chunk) {
    // Markers are whole lines, so nothing can complete before a newline. Small
    // frames pile up in a StringBuffer and the full buffer is joined and
    // rescanned once per newline instead of once per frame.
    _pending.write(chunk);
    if (!chunk.contains('\n')) {
      if (_pending.length > 200000) {
        _buffer += _pending.toString();
        _pending.clear();
        _buffer = _buffer.substring(_buffer.length - 100000);
      }
      return;
    }
    _buffer += _pending.toString();
    _pending.clear();
    if (_buffer.length > 200000) {
      _buffer = _buffer.substring(_buffer.length - 100000);
    }
    while (true) {
      final result = extractProbeBlock(_buffer, nonce);
      _buffer = result.rest;
      if (result.sawBegin) {
        _beginTimer?.cancel();
      }
      final lines = result.lines;
      if (lines == null) {
        break;
      }
      final parsed = NodeHardware.parse(lines);
      if (parsed.isEmpty) {
        if (_state == NodeHardwareProbeState.connecting) {
          _markUnavailable(ProbeFailure.parse);
          return;
        }
        continue;
      }
      _hardware = parsed;
      _setState(NodeHardwareProbeState.available);
    }
  }

  void _markUnavailable(ProbeFailure failure) {
    _failure = failure;
    debugPrint('[hwprobe] unavailable: ${failure.label}');
    _beginTimer?.cancel();
    _intervalTimer?.cancel();
    _setState(NodeHardwareProbeState.unavailable);
    unawaited(_closeTransport());
  }

  Future<void> _closeTransport() async {
    final transport = _transport;
    final subscription = _subscription;
    _transport = null;
    _subscription = null;
    await subscription?.cancel();
    try {
      await transport?.close();
    } on Object {
      // Closing is best effort.
    }
  }

  void _setState(NodeHardwareProbeState state) {
    if (_disposed) {
      return;
    }
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _beginTimer?.cancel();
    _intervalTimer?.cancel();
    unawaited(_closeTransport());
    super.dispose();
  }
}

/// Opens one probe session, takes ONE reading, and closes the session.
/// Returns null when the probe is unavailable (no shell access, timeout).
/// Used by the background check; the node screen keeps its own long probe.
Future<NodeHardware?> readHardwareOnce(
  ProbeTransportFactory transportFactory, {
  Duration beginTimeout = const Duration(seconds: 15),
  Duration overallTimeout = const Duration(seconds: 30),
  String? nonce,
}) async {
  final probe = NodeHardwareProbe(
    transportFactory: transportFactory,
    interval: const Duration(days: 1),
    beginTimeout: beginTimeout,
    nonce: nonce,
  );
  final done = Completer<void>();
  void check() {
    if (probe.state == NodeHardwareProbeState.available ||
        probe.state == NodeHardwareProbeState.unavailable) {
      if (!done.isCompleted) {
        done.complete();
      }
    }
  }

  probe.addListener(check);
  try {
    unawaited(probe.start());
    await done.future.timeout(overallTimeout);
    return probe.state == NodeHardwareProbeState.available
        ? probe.hardware
        : null;
  } on TimeoutException {
    return null;
  } finally {
    probe.removeListener(check);
    probe.dispose();
  }
}
