# Security review: PVE Manager v1.0.2

- Date: 2026-11-29
- Upstream: https://github.com/Canary233/PVE_Manager (MIT), tag v1.0.2, commit 6b4dde7
- Scope: `lib/`, `android/`, `pubspec.yaml`/`pubspec.lock`, `.github/workflows` (static read, no dynamic testing)

| # | Area | Result | Evidence |
|---|------|--------|----------|
| a | Network destinations | OK | Only the user-configured PVE host, plus `api.github.com/repos/Canary233/pve_manager/releases/latest` (`lib/data/services/app_update_service.dart:34`), called only when the user taps "Check for updates" (`lib/view/settings/settings_screen.dart:329`). No analytics, crash-reporting or ad SDKs in `lib/`, `android/` or `pubspec`. |
| b | Credential storage | OK | Password and API token secret live in `flutter_secure_storage` (`lib/data/repositories/server_repository.dart:262-290`). SQLite columns are blanked and legacy plaintext is migrated then wiped (`server_repository.dart:225-246`). No `print`/`debugPrint`/`log` calls in `lib/`; the only debug output is `kDebugMode`-guarded (`lib/data/services/proxmox_console_proxy.dart`). |
| c | TLS | RISK (opt-in) | Verification is on by default. A per-server "ignore certificate errors" toggle (default false, `lib/view/home/widgets/server_form_dialog.dart:49`) makes the callback `(cert, host, port) => ignoreCertificateErrors` (`lib/data/services/proxmox_client.dart:35-37`, `:1150`). It accepts any certificate for that server, with no fingerprint pinning, so it is open to MITM. The console proxy narrows it to the configured host (`proxmox_console_proxy.dart:18`). The Android WebView console always passes `ignoreCertificateErrors: false` (`lib/data/services/remote_console_launcher.dart:52`). |
| d | Console proxy | OK | Binds `InternetAddress.loopbackIPv4`, port 0 (`proxmox_console_proxy.dart:68`). Requires a random auth cookie, matching Host and Origin (`:107-117`). Forwards paths only. Closed when the console exits (`remote_console_launcher.dart:96`). |
| e | Android | OK | Only the INTERNET permission; `allowBackup=false`. Cleartext allowed only for `127.0.0.1` and `localhost` (`android/app/src/main/res/xml/network_security_config.xml`). Only `MainActivity` is exported; `RemoteConsoleActivity` is not. No committed binaries (`.so`, `.jar`, `.aar`, `.apk`). Repositories: google, mavenCentral, gradlePluginPortal. WebView has JavaScript on (needed for noVNC) and no JavaScript bridge. |
| f | Dependencies | OK | 12 direct dependencies, all common packages, versions in `pubspec.lock`. One git dependency: `xterm`, a fork (`leynier/xterm.dart`) pinned to commit `9bfa02d74b6c2137173bf4b32002841486ea65a8`. Low risk. |
| g | CI (upstream) | OK | Workflows only ran `pub get`, analyze, test and `flutter build apk`, signing from repo secrets. No extra download or inject steps. |

## TLS advice

Leave "ignore certificate errors" off. If your Proxmox uses a self-signed certificate, turn it on only for a server on a trusted LAN. Better: install a certificate your device trusts.

## Verdict

Nothing in the source sends credentials anywhere except the configured Proxmox host, and secrets are stored in the Android Keystore-backed secure storage. Safe to use, provided the TLS toggle stays off or is limited to a trusted LAN.


## Update 2026-11-29

The only network call that did not go to a Proxmox server, the GitHub update check (`api.github.com`), was removed in this copy. The app now connects only to the Proxmox servers you configure.

## Update 2026-11-29 (node hardware probe)

The node hardware probe is a fixed, read-only sysfs command (`/sys/class/hwmon`, `thermal_zone`, `net`). It runs only inside your own node shell session (the same termproxy session the Terminal button opens, with your own login) and no user input is interpolated into it. No data leaves the app or the Proxmox server. It opens one shell session per node visit, which appears in the Proxmox task log, and can be turned off in Settings.

## Update 2026-11-29 (release r5)

**New dependencies and why**
- `workmanager` 0.10.10 (fluttercommunity): schedules the optional periodic hardware check.
- `flutter_local_notifications` 22.3.3 (23.x needs compileSdk 37 and AGP 9.1, newer than this project): posts the alert notifications.
- `local_auth` 3.0.2 (flutter.dev): device-credential and biometric prompt for the app lock.
- `sqflite_common_ffi` moved to dev dependencies (tests only); `webview_windows` removed.

**New permissions** (Android manifest, merged from the plugins): `POST_NOTIFICATIONS` (asked at runtime only when background checks are switched on), `USE_BIOMETRIC` (app lock). The plugins also merge `VIBRATE`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SHORT_SERVICE` and, via WorkManager, `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK` and `ACCESS_NETWORK_STATE`.

**Background checks are opt-in.** They are off by default. When enabled, each run signs in to each saved server (servers that need two-factor login are skipped), and for every online node opens one shell session, takes one reading with the same fixed, read-only sysfs probe as the node screen, and closes it. No input is interpolated into the probe, and nothing is sent anywhere except to your own Proxmox hosts and a local notification. Each check shows in the Proxmox task log. The same alert on the same node is notified at most once per 6 hours. Nodes without shell access are skipped. The switch for the hardware probe in Settings also stops background checks.

**The app lock is local only.** It uses the Android system prompt (PIN, pattern, password or biometrics). Nothing is stored or sent; only the on/off choice and the timeout are kept in app preferences. If the device no longer has a screen lock, the app does not lock. "Hide content in recent apps" sets `FLAG_SECURE` on the main window (the full-screen console window is not covered).

**Snapshots** use the standard Proxmox snapshot API with the signed-in user's own permissions; rollback needs the snapshot name typed, delete needs a confirmation, and permission errors are shown as such.

**Terminal prompt setup** (optional, default on, node and container shells only, never VM serial) types one line into your session after login. It sets `TERM`, `PS1`, two aliases and `dircolors` in that one bash process and then deletes its own history entry. It is session-only and changes nothing on the server (no files written). Non-bash shells only run `clear`.

**Strip and hardening**
- Removed the Windows, iOS and web folders, `webview_windows` and the Windows/web code branches; non-Android platforms report the console as unsupported.
- `sqflite_common_ffi` no longer ships in the app.
- Release builds fail with a clear error when `key.properties` is missing (no debug-key fallback); debug builds are unaffected.
- `distributionSha256Sum` pinned for `gradle-9.1.0-all.zip`.
- Every `uses:` in the release workflow is pinned to a full commit SHA (tag kept in a comment); checked with actionlint.

## Update 2026-11-29 (vendored xterm)

The `xterm` dependency is no longer a git reference. The exact source of `leynier/xterm.dart` commit `9bfa02d74b6c2137173bf4b32002841486ea65a8` is copied into `packages/xterm/` (MIT licence kept in `packages/xterm/LICENSE`; provenance in `packages/xterm/NOTICE.md`; original by TerminalStudio, fork by leynier). Our only change is a bold-as-bright option, about 45 lines in `lib/src/ui/painter.dart`, `lib/src/ui/render.dart` and `lib/src/terminal_view.dart`: with `TerminalView(boldAsBright: true)`, a bold cell whose foreground is ANSI colour 0-7 is drawn with colour 8-15. Default off in the package, on in the app (Settings, "Bright bold colours"). Covered by `test/bold_as_bright_test.dart`. The pubspec now has no git dependency.

## Update 2026-11-29 (release r10)

- New assets: terminal fonts in `assets/fonts/` (Ubuntu Mono, Ubuntu Font Licence 1.0; JetBrains Mono, Fira Code and Source Code Pro, SIL OFL 1.1), Regular and Bold only, about 1.9 MB. Licence files, sources and sha256 are in `assets/fonts/FONTS.md`. They are bundled in the APK and loaded from assets; nothing is fetched at runtime.
- No new network destinations in `lib/`: the app still talks only to the Proxmox servers you configure. A grep of the r10 diff for URLs, new clients and sockets finds none. Still one HttpClient per server (now with a longer keep-alive).
- New local data: the dashboard cache in shared preferences holds node and guest names, status and usage numbers per server and user, for up to 7 days. It holds no credentials, tickets or tokens. It is app-private like the other settings.
- R8 code shrinking (`minifyEnabled`/`shrinkResources`) was considered and skipped on purpose: it adds build time, the size gain for a Flutter app is small, and missing keep rules could crash plugins at runtime in a way that cannot be fully tested here.
- Terminal prompt setup no longer runs `clear`. It still types one line into the shell (session only, removed from history) and now hides its echo locally; if no new prompt appears within 2 s, or output exceeds 64 KB, everything buffered is shown unchanged.

