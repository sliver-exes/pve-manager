import 'dart:io' show Platform;

/// In-memory facts for the "Copy diagnostics" button. Holds no credentials:
/// only the app version, OS, the PVE version last seen and the last error text
/// shown to the user.
class DiagnosticsLog {
  DiagnosticsLog._();

  static final DiagnosticsLog instance = DiagnosticsLog._();

  /// Set at build time with `--dart-define=APP_VERSION=1.0.2+12`.
  static const appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'dev',
  );

  String? pveVersion;
  String? lastError;
  DateTime? lastErrorAt;

  static final _secret = RegExp(
    r'(PVEAPIToken|PVEAuthCookie|ticket|token|secret|password|CSRFPreventionToken)["'"'"']?\s*[=:]\s*["'"'"']?[^\s"'"'"',}]+',
    caseSensitive: false,
  );

  /// Hides tickets, tokens and passwords in [message].
  static String redact(String message) =>
      message.replaceAllMapped(_secret, (m) => '${m[1]}=[hidden]');

  void recordError(String message) {
    lastError = redact(message);
    lastErrorAt = DateTime.now();
  }

  /// Plain text for pasting into a bug report.
  String report({String? os, DateTime? now}) {
    final at = lastErrorAt;
    final lines = [
      'PVE Manager $appVersion',
      'OS: ${os ?? '${Platform.operatingSystem} ${Platform.operatingSystemVersion}'}',
      'PVE version: ${pveVersion ?? 'not seen yet'}',
      'Last error: ${lastError ?? 'none'}'
          '${at == null ? '' : ' (${at.toUtc().toIso8601String()})'}',
    ];
    return lines.join('\n');
  }
}
