import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pve_manager/core/l10n/l10n_extensions.dart';
import 'package:pve_manager/core/security/app_lock_controller.dart';
import 'package:pve_manager/core/security/app_lock_policy.dart';
import 'package:pve_manager/ui/b_theme_extensions.dart';
import 'package:pve_manager/ui/tokens.dart';
import 'package:pve_manager/ui/widgets/b_button.dart';
import 'package:pve_manager/ui/widgets/b_section.dart';

/// Covers the app with a lock screen on cold start and when it returns from
/// the background after the chosen timeout. The app below stays mounted, so
/// nothing is lost while locked.
class AppLockGate extends StatefulWidget {
  const AppLockGate({
    super.key,
    required this.controller,
    required this.child,
    this.clock = DateTime.now,
    this.navigatorKey,
  });

  final AppLockController controller;
  final Widget child;
  final DateTime Function() clock;

  /// The app's root navigator. After unlocking, the gate tells the framework
  /// again whether back can pop it (see `_resyncBack`).
  final GlobalKey<NavigatorState>? navigatorKey;

  /// True while a gate is covering the app. The gate sits above the
  /// Navigator, where no PopScope can reach it, so the app root reads this
  /// from its own WidgetsBindingObserver.didPopRoute (see PveManagerApp) and
  /// swallows back while locked. It has to be the root: WidgetsApp registers
  /// its own observer in initState, and observers run in registration order,
  /// so one registered from this gate would see back after the Navigator.
  static bool get isLocked => _lockedNow;
  static var _lockedNow = false;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  var _lockedValue = true; // Covered until settings say otherwise.

  bool get _locked => _lockedValue;
  set _locked(bool value) {
    _lockedValue = value;
    AppLockGate._lockedNow = value;
    if (value) {
      // The covered app must not keep the IME or a hardware keyboard.
      FocusManager.instance.primaryFocus?.unfocus();
      // Keep back going through the framework (and so the root handler)
      // even when the hidden navigator is at its root.
      unawaited(SystemNavigator.setFrameworkHandlesBack(true));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resyncBack());
    }
  }

  /// Locking forces setFrameworkHandlesBack(true) and nothing sets it back:
  /// WidgetsApp only writes the flag from a NavigationNotification
  /// (flutter/lib/src/widgets/app.dart:1442-1452), and a Navigator sends one
  /// only when its history changes (navigator.dart:3744-3753). At the root
  /// route that left the flag true, which costs the predictive back-to-home
  /// animation. Send the notification the Navigator would have sent, so
  /// WidgetsApp's own listener writes the flag.
  void _resyncBack() {
    if (!mounted || _lockedValue) return;
    final nav = widget.navigatorKey?.currentState;
    if (nav == null) return;
    NavigationNotification(canHandlePop: nav.canPop()).dispatch(context);
  }

  var _authenticating = false;
  var _failed = false;
  DateTime? _backgroundedAt;

  AppLockController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _locked = true;
    WidgetsBinding.instance.addObserver(this);
    _c.addListener(_onControllerChanged);
    // After the first frame, so the lock screen can read the localizations.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_c.loaded) {
        _onControllerChanged();
      } else {
        _c.load();
      }
    });
  }

  @override
  void dispose() {
    AppLockGate._lockedNow = false;
    WidgetsBinding.instance.removeObserver(this);
    _c.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!_c.loaded || !mounted) {
      return;
    }
    if (!_c.enabled) {
      setState(() => _locked = false);
      return;
    }
    if (_locked && !_authenticating) {
      _unlock();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_authenticating) {
      return; // The system prompt itself pauses and resumes the app.
    }
    if (state == AppLifecycleState.paused) {
      _backgroundedAt ??= widget.clock();
    } else if (state == AppLifecycleState.resumed) {
      final lock = shouldLockOnResume(
        enabled: _c.enabled,
        backgroundedAt: _backgroundedAt,
        now: widget.clock(),
        timeout: _c.timeout,
      );
      _backgroundedAt = null;
      if (lock && !_locked) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_authenticating) {
      return;
    }
    _authenticating = true;
    final reason = context.l10n.appLockReason;
    var ok = false;
    try {
      // No screen lock on the device any more means there is nothing to ask.
      ok = !await _c.isAuthAvailable() || await _c.authenticate(reason);
    } on Object {
      // The check failed, which is not the same as "no screen lock".
      ok = false;
    } finally {
      _authenticating = false;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _failed = !ok;
      if (ok) {
        _locked = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Covered app: no semantics, no focus, no animation ticks.
        ExcludeSemantics(
          excluding: _locked,
          child: ExcludeFocus(
            excluding: _locked,
            child: TickerMode(enabled: !_locked, child: widget.child),
          ),
        ),
        if (_locked)
          Positioned.fill(
            child: _LockScreen(
              ready: _c.loaded,
              failed: _failed,
              onUnlock: _unlock,
            ),
          ),
      ],
    );
  }
}

class _LockScreen extends StatelessWidget {
  const _LockScreen({
    required this.ready,
    required this.failed,
    required this.onUnlock,
  });

  final bool ready;
  final bool failed;
  final VoidCallback onUnlock;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: context.b.bg,
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          child: Center(
            child: ready
                ? SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpace.lg),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Semantics(
                        scopesRoute: true,
                        explicitChildNodes: true,
                        child: BPanel(
                          padding: const EdgeInsets.all(
                            AppSpace.xl + AppSpace.sm,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_rounded,
                                size: 56,
                                color: scheme.primary,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                l10n.appLockedTitle,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (failed) ...[
                                const SizedBox(height: 8),
                                Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    l10n.appLockFailed,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(color: scheme.error),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 16),
                              BButton(
                                onPressed: onUnlock,
                                icon: Icons.lock_open_rounded,
                                label: l10n.unlock,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}
