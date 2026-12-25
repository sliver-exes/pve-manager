import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pve_manager/data/services/proxmox_api_exception.dart';
import 'package:pve_manager/data/services/proxmox_client.dart';
import 'package:pve_manager/data/services/proxmox_console_proxy.dart';
import 'package:pve_manager/l10n/generated/app_localizations.dart';

class RemoteConsoleLauncher {
  const RemoteConsoleLauncher._();

  static const MethodChannel _channel = MethodChannel(
    'pve_manager/remote_console',
  );

  static Future<void> open({
    required BuildContext context,
    required String title,
    required Uri uri,
    required ProxmoxClient client,
    required AppLocalizations l10n,
    bool terminalMode = false,
  }) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      throw const ProxmoxApiException(
        ProxmoxErrorCode.platformConsoleUnsupported,
      );
    }

    final proxy = await ProxmoxConsoleProxy.start(client);
    try {
      final consoleUri = proxy.consoleUri(uri);
      if (!context.mounted) {
        return;
      }
      try {
        await _channel.invokeMethod<void>('open', {
          'title': title,
          'url': consoleUri.toString(),
          'cookieDomain': consoleUri.host,
          'authCookie': proxy.authCookie,
          'authCookieName': proxy.authCookieName,
          'terminalMode': terminalMode,
          'ignoreCertificateErrors': false,
          // Native side proceeds on a certificate error only for this host
          // and this pinned SHA-256 (see RemoteConsoleActivity).
          'certificatePin': client.certificatePin,
          'consoleHost': consoleUri.host,
          'fallbackTitle': l10n.consoleFallbackTitle,
          'invalidArgumentsMessage': l10n.consoleInvalidArguments,
          'loadFailedTemplate': l10n.consoleLoadFailed('{description}'),
          'unknownErrorMessage': l10n.unknownError,
          'certificateErrorMessage': l10n.consoleCertificateError,
          'errorHint': l10n.consoleErrorHint,
        });
      } on MissingPluginException {
        throw const ProxmoxApiException(ProxmoxErrorCode.nativeConsoleMissing);
      } on PlatformException catch (error) {
        throw ProxmoxApiException(
          ProxmoxErrorCode.consoleOpenFailed,
          message: error.message,
        );
      }
    } finally {
      await proxy.close();
    }
  }
}
