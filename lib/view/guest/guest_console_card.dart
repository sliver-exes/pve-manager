import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/data/models/guest_terminal_info.dart';
import 'package:pve_manager/core/ui/app_section.dart';

/// Console buttons for a QEMU VM: serial Terminal and/or Display (VNC).
class GuestConsoleCard extends StatelessWidget {
  const GuestConsoleCard({
    required this.vmid,
    required this.info,
    required this.isLoading,
    required this.preferDisplay,
    required this.onPreferDisplayChanged,
    required this.onOpenTerminal,
    required this.onOpenDisplay,
    this.inSheet = false,
    super.key,
  });

  final int vmid;

  /// Null when the config could not be read; Display is then the only button.
  final GuestTerminalInfo? info;
  final bool isLoading;
  final bool preferDisplay;
  final ValueChanged<bool> onPreferDisplayChanged;
  final VoidCallback onOpenTerminal;
  final VoidCallback onOpenDisplay;

  /// Shown inside the console sheet: no card frame, sheet-style labels.
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final info = this.info;
    final hasSerial = info?.hasSerial ?? false;
    // Without a serial port a VM cannot have a text-only console, so Display
    // stays available even if vga says serial.
    final showDisplay = !hasSerial || !(info?.hasNoGraphics ?? false);

    Widget content;
    if (isLoading) {
      content = const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else {
      final order = <bool>[
        // true = terminal, false = display
        if (hasSerial && showDisplay)
          ...(preferDisplay ? [false, true] : [true, false])
        else if (hasSerial)
          true
        else
          false,
      ];

      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < order.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _ConsoleButton(
              key: ValueKey(order[i] ? 'console-terminal' : 'console-display'),
              primary: i == 0,
              icon: order[i]
                  ? Icons.terminal_rounded
                  : Icons.desktop_windows_rounded,
              label: order[i]
                  ? (inSheet ? l10n.consoleTextSerial : l10n.openTerminal)
                  : (inSheet ? l10n.consoleScreenVnc : l10n.openDisplayVnc),
              onPressed: order[i] ? onOpenTerminal : onOpenDisplay,
            ),
          ],
          if (hasSerial && showDisplay)
            SwitchListTile(
              key: const ValueKey('console-has-desktop'),
              secondary: const Icon(Icons.desktop_windows_rounded),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l10n.hasDesktopPreference),
              subtitle: Text(l10n.hasDesktopPreferenceHint),
              value: preferDisplay,
              onChanged: onPreferDisplayChanged,
            ),
          if (info != null && !hasSerial) ...[
            const SizedBox(height: 12),
            _NoSerialInfo(vmid: vmid),
          ],
        ],
      );
    }

    if (inSheet) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: content,
      );
    }
    return AppSection(
      child: Padding(padding: const EdgeInsets.all(12), child: content),
    );
  }
}

class _ConsoleButton extends StatelessWidget {
  const _ConsoleButton({
    required this.primary,
    required this.icon,
    required this.label,
    required this.onPressed,
    super.key,
  });

  final bool primary;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return primary
        ? FilledButton.tonalIcon(
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            icon: Icon(icon),
            label: Text(label),
          );
  }
}

class _NoSerialInfo extends StatelessWidget {
  const _NoSerialInfo({required this.vmid});

  final int vmid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline_rounded, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.noSerialConsoleIntro)),
              ],
            ),
            const SizedBox(height: 8),
            Text('1. ${l10n.noSerialConsoleStepHost}'),
            _CommandRow(command: 'qm set $vmid -serial0 socket'),
            const SizedBox(height: 8),
            Text('2. ${l10n.noSerialConsoleStepGuest}'),
            const _CommandRow(
              command: 'systemctl enable --now serial-getty@ttyS0',
            ),
          ],
        ),
      ),
    );
  }
}

class _CommandRow extends StatelessWidget {
  const _CommandRow({required this.command});

  final String command;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: SelectableText(
            command,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
        ),
        IconButton(
          tooltip: l10n.copyCommand,
          icon: const Icon(Icons.copy_rounded, size: 18),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: command));
            if (!context.mounted) {
              return;
            }
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(l10n.commandCopied)));
          },
        ),
      ],
    );
  }
}
