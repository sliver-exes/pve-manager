import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';

/// Compares two strings without returning early at the first difference, so
/// the time taken does not reveal how much of a guessed token matched.
@visibleForTesting
bool constantTimeEquals(String a, String b) {
  final x = utf8.encode(a);
  final y = utf8.encode(b);
  var diff = x.length ^ y.length;
  if (y.isEmpty) {
    return diff == 0;
  }
  for (var i = 0; i < x.length; i++) {
    diff |= x[i] ^ y[i % y.length];
  }
  return diff == 0;
}

final _consoleGuestWebsocket = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+(?:/(?:qemu|lxc)/[0-9]+)?/vncwebsocket$',
);
final _consoleTicketCall = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+/'
  r'(?:(?:qemu|lxc)/[0-9]+/(?:vncproxy|termproxy)|vncshell|termproxy)$',
);
// What the console pages request, read from the Proxmox sources on
// git.proxmox.com (line numbers are lines of the quoted file):
// - novnc-pve debian/patches/0001-add-PVE-specific-JS-code.patch (adds
//   app/pve.js): POST <base>/vncproxy | vncshell (l.53-72, 385-387), GET
//   /cluster/resources (l.174, 225), GET lxc <base>/config (l.205), POST
//   qemu|lxc <base>/status/<cmd> for start, shutdown, stop, reset, suspend,
//   resume (l.258-264, 292-293), websocket api2/json<base>/vncwebsocket
//   (l.397). Patch 0018 l.84 adds GET <base>/status/current.
// - pve-xtermjs xterm.js/src/main.js: GET <base>/status/current (l.62, 227,
//   292), POST <base>/status/start (l.63, 165-167), POST <base>/termproxy
//   (l.145), GET /cluster/resources (l.323-326), websocket
//   /api2/json<base>/vncwebsocket (l.149); util.js l.123 prefixes "/api2/json".
// - pve-manager PVE/Service/pveproxy.pm l.258-317: GET "/?console=...&novnc=1"
//   or "&xtermjs=1" renders the page; assets come from /novnc/ and /xtermjs/
//   (l.81, 95). Neither page loads /pve2/ or /pwt/ (grep of the patches,
//   main.js, util.js, style.css and both templates), so those are not listed.
// The remote (PDM) variants under /<type>/remotes/ are not PVE paths.
final _consoleGuestWebsocket = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+(?:/(?:qemu|lxc)/[0-9]+)?/vncwebsocket$',
);
final _consoleTicketCall = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+/'
  r'(?:(?:qemu|lxc)/[0-9]+/(?:vncproxy|termproxy)|vncshell|termproxy)$',
);
final _consoleGuestStatus = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+/(?:qemu|lxc)/[0-9]+/status/current$',
);
final _consoleLxcConfig = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+/lxc/[0-9]+/config$',
);
final _consolePowerCommand = RegExp(
  r'^/api2/json/nodes/[A-Za-z0-9._-]+/(?:qemu|lxc)/[0-9]+/status/'
  r'(?:start|shutdown|stop|reset|suspend|resume)$',
);
const _consoleClusterResources = '/api2/json/cluster/resources';
final _consoleAssetPrefixes = ['/novnc/', '/xtermjs/'];

/// Whether the console proxy may forward a request with the user's
/// credentials. Only what the noVNC / xterm.js page needs passes: the console
/// document, its static assets, the status, config and resource reads, the
/// ticket calls (`vncproxy`, `termproxy`, `vncshell`), the power commands the
/// noVNC menu and the "Start Now" button send, and the console websocket.
/// Any other API path or method is refused.
@visibleForTesting
bool isAllowedConsoleRequest(
  String method,
  Uri uri, {
  required bool websocket,
}) {
  final path = uri.path;
  // No encoded or relative segments: they could hide a path from the checks.
  if (path.contains('%') ||
      path.contains('\\') ||
      path.split('/').any((segment) => segment == '.' || segment == '..')) {
    return false;
  }
  if (websocket) {
    return method == 'GET' && _consoleGuestWebsocket.hasMatch(path);
  }
  if (method == 'GET' || method == 'HEAD') {
    if (path == '/') {
      return uri.queryParameters.containsKey('console');
    }
    if (method == 'GET' &&
        (path == _consoleClusterResources ||
            _consoleGuestStatus.hasMatch(path) ||
            _consoleLxcConfig.hasMatch(path))) {
      return true;
    }
    return _consoleAssetPrefixes.any(
      (prefix) => path.startsWith(prefix) && path.length > prefix.length,
    );
  }
  if (method == 'POST') {
    return _consoleTicketCall.hasMatch(path) ||
        _consolePowerCommand.hasMatch(path);
  }
  return false;
}

/// Keeps PVE credentials and certificate handling out of the embedded browser.
class ProxmoxConsoleProxy {
  ProxmoxConsoleProxy._(this._server, this._client)
    : authCookie = _randomToken(),
      authCookieName = 'PVEConsole_${_randomToken()}',
      _origin = Uri.parse(_client.origin) {
    _httpClient
      ..connectionTimeout = _timeout
      ..autoUncompress = false
      ..badCertificateCallback = (certificate, host, port) =>
          host == _origin.host && _client.acceptCertificate(certificate);
    _server.listen((request) {
      unawaited(_handleRequest(request));
    });
  }

  final HttpServer _server;
  final ProxmoxClient _client;
  final Uri _origin;
  final HttpClient _httpClient = HttpClient();
  final Set<WebSocket> _sockets = {};
  final String authCookie;
  final String authCookieName;
  bool _closed = false;

  static const _timeout = Duration(seconds: 15);
  static const _browserCompatibilityScript = '''
<script>
(() => {
  if (typeof window.VideoDecoder !== 'function') return;
  const decoder = window.VideoDecoder;
  const isConfigSupported = decoder.isConfigSupported.bind(decoder);
  decoder.isConfigSupported = (config) => {
    // WebView's H.264 probe can hang noVNC startup; use its other encodings.
    if (/^avc[13]\\./i.test(config.codec || '')) {
      return Promise.resolve({ supported: false, config });
    }
    return isConfigSupported(config);
  };
})();
</script>
''';
  static const _hopByHopHeaders = {
    'connection',
    'keep-alive',
    'proxy-authenticate',
    'proxy-authorization',
    'te',
    'trailer',
    'transfer-encoding',
    'upgrade',
  };

  Uri get origin =>
      Uri(scheme: 'http', host: _server.address.address, port: _server.port);

  static Future<ProxmoxConsoleProxy> start(ProxmoxClient client) async {
    // Validate authentication before allocating a listener.
    client.consoleAuthenticationHeaders;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return ProxmoxConsoleProxy._(server, client);
  }

  Uri consoleUri(Uri uri) {
    if (uri.origin != _origin.origin) {
      throw ArgumentError.value(uri, 'uri', 'Not a console on this server');
    }
    return origin.resolveUri(
      Uri(
        path: uri.path,
        queryParameters: {
          ...uri.queryParameters,
          // PVE defaults noVNC to WSS, but only the loopback hop uses WS.
          if (uri.queryParameters['novnc'] == '1') 'encrypt': '0',
        },
      ),
    );
  }

  Future<void>? _closeFuture;

  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    _closed = true;
    _httpClient.close(force: true);
    await Future.wait(_sockets.toList().map(_closeSocket));
    await _server.close(force: true);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final requestOrigin = request.headers.value('origin');
      final authorized = request.cookies.any(
        (cookie) => cookie.name == authCookieName &&
            constantTimeEquals(cookie.value, authCookie),
      );
      if (_closed ||
          !authorized ||
          request.headers.value(HttpHeaders.hostHeader) != origin.authority ||
          (requestOrigin != null && requestOrigin != origin.origin)) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      if (!isAllowedConsoleRequest(
        request.method,
        request.uri,
        websocket: WebSocketTransformer.isUpgradeRequest(request),
      )) {
        request.response.statusCode = HttpStatus.forbidden;
        await request.response.close();
        return;
      }

      // Resolve paths only, never an absolute URL supplied by the browser.
      final upstreamUri = _origin.replace(
        path: request.uri.path,
        query: request.uri.hasQuery ? request.uri.query : null,
      );
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        await _forwardWebSocket(request, upstreamUri);
      } else {
        await _forwardHttp(request, upstreamUri);
      }
    } on Object catch (error, stackTrace) {
      if (!_closed) {
        if (kDebugMode) {
          debugPrintStack(
            label:
                'Console ${request.method} ${request.uri.path} failed '
                '(${error.runtimeType})',
            stackTrace: stackTrace,
          );
        }
        try {
          request.response.statusCode = HttpStatus.badGateway;
          request.response.write('Console upstream connection failed.');
          await request.response.close();
        } on Object {
          // The WebView may already have closed this request.
        }
      }
    }
  }

  Future<void> _forwardHttp(HttpRequest request, Uri uri) async {
    final upstream = await _httpClient
        .openUrl(request.method, uri)
        .timeout(_timeout);
    upstream.followRedirects = false;
    final consoleDocument =
        request.method == 'GET' &&
        uri.path == '/' &&
        uri.queryParameters['novnc'] == '1';
    final connectionHeaders = _connectionHeaders(request.headers);
    request.headers.forEach((name, values) {
      if (_hopByHopHeaders.contains(name) ||
          connectionHeaders.contains(name) ||
          name == HttpHeaders.hostHeader ||
          name == HttpHeaders.cookieHeader ||
          name == HttpHeaders.authorizationHeader ||
          name == 'csrfpreventiontoken') {
        return;
      }
      upstream.headers.set(name, values);
    });
    if (request.headers.value('origin') != null) {
      upstream.headers.set('origin', _origin.origin);
    }
    final referer = request.headers.value(HttpHeaders.refererHeader);
    if (referer != null) {
      final localReferer = Uri.tryParse(referer);
      if (localReferer != null &&
          localReferer.hasAuthority &&
          (localReferer.scheme == 'http' || localReferer.scheme == 'https') &&
          localReferer.origin == origin.origin) {
        upstream.headers.set(
          HttpHeaders.refererHeader,
          _origin.replace(path: localReferer.path, query: localReferer.query),
        );
      }
    }
    (await _client.consoleAuthenticationHeadersRenewed()).forEach(
      upstream.headers.set,
    );
    if (consoleDocument) {
      upstream.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
    }
    await upstream.addStream(request).timeout(_timeout);
    final response = await upstream.close().timeout(_timeout);
    final location = response.headers.value(HttpHeaders.locationHeader);
    final target = location == null ? null : uri.resolve(location);
    if (target != null && target.origin != _origin.origin) {
      await response.drain<void>();
      request.response.statusCode = HttpStatus.badGateway;
      await request.response.close();
      return;
    }
    String? consoleHtml;
    if (consoleDocument &&
        response.statusCode == HttpStatus.ok &&
        response.headers.contentType?.mimeType == 'text/html') {
      Stream<List<int>> body = response;
      final encoding = response.headers.value(
        HttpHeaders.contentEncodingHeader,
      );
      if (encoding == 'gzip') {
        body = body.transform(gzip.decoder);
      } else if (encoding == 'deflate') {
        body = body.transform(zlib.decoder);
      }
      final html = await utf8.decoder.bind(body).join().timeout(_timeout);
      consoleHtml = html.replaceFirstMapped(
        RegExp(r'<head\b[^>]*>', caseSensitive: false),
        (match) => '${match[0]}\n$_browserCompatibilityScript',
      );
    }
    request.response.statusCode = response.statusCode;
    final responseConnectionHeaders = _connectionHeaders(response.headers);
    response.headers.forEach((name, values) {
      if (!_hopByHopHeaders.contains(name) &&
          !responseConnectionHeaders.contains(name) &&
          name != HttpHeaders.setCookieHeader &&
          name != HttpHeaders.locationHeader &&
          !(consoleHtml != null &&
              {
                HttpHeaders.contentLengthHeader,
                HttpHeaders.contentEncodingHeader,
                HttpHeaders.etagHeader,
              }.contains(name))) {
        request.response.headers.set(name, values);
      }
    });
    if (target != null) {
      request.response.headers.set(
        HttpHeaders.locationHeader,
        consoleUri(target).toString(),
      );
    }
    if (consoleHtml != null) {
      request.response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      request.response.write(consoleHtml);
    } else {
      await request.response.addStream(response);
    }
    await request.response.close();
  }

  Future<void> _forwardWebSocket(HttpRequest request, Uri uri) async {
    final protocols = request.headers
        .value('sec-websocket-protocol')
        ?.split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
    final authHeaders = await _client.consoleAuthenticationHeadersRenewed();
    final upstream = await WebSocket.connect(
      uri.replace(scheme: uri.scheme == 'https' ? 'wss' : 'ws').toString(),
      protocols: protocols,
      headers: {
        ...authHeaders,
        'origin': _origin.origin,
      },
      customClient: _httpClient,
      compression: CompressionOptions.compressionOff,
    ).timeout(_timeout);
    // Detects a half-open link (Wi-Fi/mobile handover) that noVNC would never
    // notice on its own.
    upstream.pingInterval = ProxmoxClient.terminalPingInterval;
    _sockets.add(upstream);
    WebSocket? downstream;
    final subscriptions = <StreamSubscription<dynamic>>[];
    final writes = <Future<void>>{};
    try {
      if (_closed) {
        return;
      }
      downstream = await WebSocketTransformer.upgrade(
        request,
        protocolSelector: (offered) =>
            offered.contains(upstream.protocol) ? upstream.protocol : null,
        compression: CompressionOptions.compressionOff,
      );
      _sockets.add(downstream);
      // Each message is handed to the target with addStream, which only
      // completes once the target's socket has taken it. The source stays
      // paused until then, so a slow WebView stops the upstream read (and TCP
      // pushes back on the server) instead of letting frames pile up here.
      void pipe(WebSocket source, WebSocket target) {
        late final StreamSubscription<dynamic> subscription;
        subscription = source.listen(
          (message) {
            if (target.readyState != WebSocket.open) {
              return;
            }
            subscription.pause();
            final Future<void> write = target.addStream(
              Stream<dynamic>.value(message),
            );
            writes.add(write);
            unawaited(
              write
                  .catchError((Object error) => _closeSocket(target))
                  .whenComplete(() {
                    writes.remove(write);
                    subscription.resume();
                  }),
            );
          },
          onDone: () => unawaited(_closeSocket(target)),
          onError: (Object error) => unawaited(_closeSocket(target)),
        );
        subscriptions.add(subscription);
      }

      pipe(upstream, downstream);
      pipe(downstream, upstream);
      await Future.wait([upstream.done, downstream.done]);
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      // A socket cannot be closed while a write is still bound to it.
      for (final write in writes.toList()) {
        try {
          await write.timeout(_timeout);
        } on Object {
          // The socket is being dropped anyway.
        }
      }
      _sockets.remove(upstream);
      await _closeSocket(upstream);
      if (downstream != null) {
        _sockets.remove(downstream);
        await _closeSocket(downstream);
      }
    }
  }

  static Set<String> _connectionHeaders(HttpHeaders headers) =>
      (headers[HttpHeaders.connectionHeader] ?? const <String>[])
          .expand((value) => value.split(','))
          .map((value) => value.trim().toLowerCase())
          .toSet();

  static Future<void> _closeSocket(WebSocket socket) async {
    try {
      await socket.close(WebSocketStatus.goingAway).timeout(_timeout);
    } on Object {
      // Closing a console also closes any in-flight socket handshake.
    }
  }

  static String _randomToken() {
    final random = Random.secure();
    return base64Url
        .encode(List.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }
}
