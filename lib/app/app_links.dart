import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/utils/proxmox_url.dart';

/// Something outside the app asked it to do: a shared address or a link
/// (add a server), or a tapped alert notification (open a node).
sealed class AppLink {
  const AppLink();
}

final class AddServerLink extends AppLink {
  const AddServerLink(this.origin);

  /// Normalised origin such as `https://pve.lan:8006`.
  final String origin;
}

final class OpenNodeLink extends AppLink {
  const OpenNodeLink({required this.serverId, required this.node});

  final int serverId;
  final String node;
}

/// Holds the link that is waiting for the home screen to pick it up.
class AppLinkInbox extends ValueNotifier<AppLink?> {
  AppLinkInbox() : super(null);

  static final AppLinkInbox instance = AppLinkInbox();

  void post(AppLink link) => value = link;

  /// Returns the waiting link and clears it.
  AppLink? take() {
    final link = value;
    if (link != null) {
      value = null;
    }
    return link;
  }
}

/// Finds a Proxmox address in shared text or a link: the first word that
/// looks like a host (has a scheme, a dot or a port). Returns the normalised
/// origin (https and port 8006 filled in), or null when there is none.
String? serverOriginFromText(String text) {
  final host = RegExp(
    r'^(?:https?://)?(?:[A-Za-z0-9-]+\.)*[A-Za-z0-9-]+(?::\d{1,5})?(?:[/?#].*)?$',
    caseSensitive: false,
  );
  for (final raw in text.split(RegExp(r'\s+'))) {
    final word = raw.replaceAll(RegExp('^[<("\']+|[>)"\',.;]+\$'), '');
    if (word.isEmpty || !host.hasMatch(word)) {
      continue;
    }
    final hasScheme = RegExp('^https?://', caseSensitive: false).hasMatch(word);
    final hostPart = word.split(RegExp('[/?#]')).first;
    if (!hasScheme && !hostPart.contains('.') && !hostPart.contains(':')) {
      continue;
    }
    try {
      return normalizeOrigin(word);
    } on FormatException {
      continue;
    }
  }
  return null;
}

/// Payload carried by an alert notification: which server and node it is
/// about, plus the dedupe key used for muting.
class AlertPayload {
  const AlertPayload({
    required this.serverId,
    required this.node,
    required this.key,
  });

  final int serverId;
  final String node;
  final String key;

  String encode() => jsonEncode({'s': serverId, 'n': node, 'k': key});

  static AlertPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final map = jsonDecode(raw);
      if (map is Map && map['s'] is int && map['n'] is String) {
        return AlertPayload(
          serverId: map['s'] as int,
          node: map['n'] as String,
          key: map['k'] is String ? map['k'] as String : '',
        );
      }
    } on FormatException {
      // Not one of ours.
    }
    return null;
  }
}

/// Bridge to the Android side: links the app was opened with, and sharing
/// text out.
class AppLinkBridge {
  const AppLinkBridge._();

  static const _channel = MethodChannel('pve_manager/links');

  /// Starts listening. A link that launched the app is delivered too.
  static Future<void> start([AppLinkInbox? inbox]) async {
    final target = inbox ?? AppLinkInbox.instance;
    _channel.setMethodCallHandler((call) async {
      final arguments = call.arguments;
      if (call.method == 'link' && arguments is String) {
        _post(target, arguments);
      }
    });
    try {
      final initial = await _channel.invokeMethod<String>('initial');
      if (initial != null) {
        _post(target, initial);
      }
    } on Object {
      // Not running on Android.
    }
  }

  static void _post(AppLinkInbox inbox, String text) {
    final origin = serverOriginFromText(text);
    if (origin != null) {
      inbox.post(AddServerLink(origin));
    }
  }

  /// Opens the system share sheet with [text]. False when it is unavailable.
  static Future<bool> share(String text, {String? subject}) async {
    try {
      await _channel.invokeMethod<void>('share', {
        'text': text,
        'subject': subject,
      });
      return true;
    } on Object {
      return false;
    }
  }
}
