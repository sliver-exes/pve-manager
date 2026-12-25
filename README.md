## About this copy

This repository is a copy of [Canary233/PVE_Manager](https://github.com/Canary233/PVE_Manager) by Canary233, released under the MIT licence. The `LICENSE` file is kept unchanged. Credit for all application code goes to the original author.

- Upstream version: v1.0.2, commit `6b4dde7`.
- What changed: only `REVIEW.md` (a security review), this section, and the release workflow in `.github/workflows/` (the old build-on-push workflow was removed; the release workflow now runs only on `v*` tags and no longer builds Windows), plus the application changes listed below.

### Changes in this copy

- English only, with the language picker removed.
- The update checker was removed, so the app now connects only to your Proxmox server.
- Unused `cupertino_icons` removed.
- README and tests translated to English.
- VMs: native serial terminal (Terminal) with Display (VNC) for desktop VMs; per-VM 'Has desktop' preference.
- Node hardware: CPU/board/NVMe temperatures, fans and NIC link speed via a fixed read-only probe in the node shell (no server changes; toggle in Settings).
- r5, strip and harden: Android only (windows/, ios/ and web/ folders, `webview_windows` and the Windows console path removed; `sqflite_common_ffi` is now a dev dependency used by one test only). A release build now fails when `android/key.properties` is missing instead of signing with the debug key. Gradle wrapper checksum added and the release workflow's actions pinned to commit SHAs.
- r5, hardware alerts: warning banner on the node screen and a badge in the node list for CPU or board temperature over your limit and for stalled fans (Settings, Alerts). Optional background checks (off by default; 30/60/120 minutes) post a notification; each check opens one read-only shell session per node.
- r5, snapshots: list, create (QEMU can include RAM), roll back (type the name to confirm) and delete snapshots of VMs and containers, following the Proxmox task to the end.
- r5, app lock: optional lock with the device PIN, pattern, password or biometrics (Settings), with a lock-after timeout, plus "Hide content in recent apps".
- r5, terminal: Ubuntu (default), Dark or App theme with the Tango ANSI colours; optional Ubuntu-style prompt (green user@host) for node and container shells, set up for the session only.
- Terminal looks like an SSH session into Ubuntu: black background ("Terminal (black)" is the new default; Ubuntu aubergine, Dark and App theme stay as options), Tango colours, and bold text drawn in the bright colour variant ("Bright bold colours", default on, via a small patch to a vendored xterm in `packages/xterm`).
- The green user@host prompt now works on every session, including VM serial consoles: it is set when the first shell prompt appears (never at a login or password prompt), for the session only. Serial consoles also get their window size set (`stty`) at that moment.
- r10, terminal: choice of bundled fonts (Ubuntu Mono default, JetBrains Mono, Fira Code, Source Code Pro, or system monospace), font size 8 to 28, pinch-to-zoom, and a scrollback of 1000/5000/10000 lines. The shortcut bar is unchanged. The Ubuntu-style prompt is now set up without an echo flash and without clearing the screen. Fonts are bundled with their licences in `assets/fonts/` (see `assets/fonts/FONTS.md`); nothing is downloaded at runtime.
- r10, look: glass design (frosted cards, translucent bars, sheets and dialogs, glowing status chips, gradient charts), accent colour (Crimson red default, Cyan, Purple, Green, Dynamic), "Reduce transparency" and an app "Display size" of 85 to 130 percent (Settings, Appearance).
- r10, speed: the dashboard shows the last cached snapshot at once (names and usage numbers only, app-private) and refreshes in the background; auto-refresh pauses in the background and on hidden screens and backs off after errors; one keep-alive HTTP client per server; WorkManager setup is deferred after start; terminal output and input are batched; charts repaint only when their data changes.
- r12, terminal (Android): Termux's own terminal emulator and TerminalView (`packages/termux_terminal_view`, taken unchanged from Termiux's `feat/termux-view` branch) renders the terminal on Android; xterm stays as the renderer on other platforms. The shortcut bar is unchanged. Termux's own Copy/Paste menu handles selection.
- r12, admin: guest administration actions, task log and snapshots screens (from the `feat/pve-admin` branch). The delete dialog now has the two Proxmox web UI checkboxes, "Purge from job configurations" and "Destroy unreferenced disks owned by guest" (both off by default) instead of always sending both.

### Third-party components

| Component | Author | Licence | Version | Use and changes |
| --- | --- | --- | --- | --- |
| [Termux](https://github.com/termux/termux-app) (`terminal-emulator` and `terminal-view` modules; built on [jackpal's Terminal Emulator for Android](https://github.com/jackpal/Android-Terminal-Emulator)) | Termux developers, jackpal, The Android Open Source Project | Apache-2.0 for these two modules (the rest of termux-app is GPLv3 and is not used); text in `assets/licenses/LICENSE-Termux-Apache-2.0.txt` and shown in the app under Settings, Open source licences | v0.118.3, commit 5b657c6adf4304e5198951ce815fe0205dcac29c | Vendored Java sources in `packages/termux_terminal_view`, copied unchanged from [sliver-exes/termiux](https://github.com/sliver-exes/termiux) (branch `feat/termux-view`), which made these changes to Termux: `TerminalSession` no longer final, optional bold-as-bright in `TerminalRenderer`, `R` import path in the selection classes, JNI library not built. Full list, licence notes and plugin glue code (MIT, sliver-exes) in `packages/termux_terminal_view/NOTICE` and `LICENSE`. |
| [Inter](https://github.com/rsms/inter) | Rasmus Andersson (rsms) and the Inter Project Authors | SIL OFL 1.1; text in `assets/fonts/LICENSE-Inter-OFL.txt` and shown under Settings, Open source licences | v4.1 | UI font. Static Regular, Medium, SemiBold and Bold TTFs from `Inter-4.1.zip` (`extras/ttf`), unmodified, in `assets/fonts/`. Terminal fonts are unchanged. |
| [xterm.dart](https://github.com/leynier/xterm.dart) | leynier and contributors | MIT | commit 9bfa02d | Vendored in `packages/xterm` (see its `NOTICE.md`). |

### CI and releases

Builds run only on `v*` tags (or a manual run) and need these repository secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.

To make a release: `git tag v1.0.2-r1 && git push origin v1.0.2-r1`, or GitHub > Releases > Draft new release with a new `v...` tag. The signed APKs and `SHA256SUMS.txt` then appear on that Release page.

### Rebuilding locally

Use the `ghcr.io/cirruslabs/flutter:stable` image (Flutter 3.44, linux/amd64), with your own keystore described in `android/key.properties` (not in this repo, mounted at `/secrets`):

```
docker run --rm --platform linux/amd64 -v "$PWD":/src -v ~/secrets:/secrets:ro \
  -e GRADLE_OPTS="-Xmx3g" -w /src ghcr.io/cirruslabs/flutter:stable bash -c '
git config --global --add safe.directory "*"
flutter pub get
flutter build apk --release --split-per-abi --target-platform android-arm64'
```

The APK is at `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`.

---

# PVE Manager

PVE Manager is a Flutter-based Proxmox VE management client for Android and
Windows. It offers central management of nodes, virtual machines, containers and
storage, with a built-in terminal suited to everyday administration.

## Screenshots

| Server list | Add server |
| --- | --- |
| ![Server list](docs/screenshots/home.png) | ![Add server](docs/screenshots/add-server.png) |

| Server overview | Node details |
| --- | --- |
| ![Server overview](docs/screenshots/dashboard.png) | ![Node details](docs/screenshots/node.png) |

| VM details | Node terminal |
| --- | --- |
| ![VM details](docs/screenshots/guest.png) | ![Node terminal](docs/screenshots/terminal.png) |

## Features

- Manage multiple Proxmox VE server profiles.
- Sign in with username and password, PVE two-factor authentication, or an API token.
- View cluster resources, nodes, virtual machines, containers and storage. After connecting to a server you can open the matching management pages.
- View node CPU, memory, swap, root partition, system load, CPU frequency, CPU temperature and disk temperature.
- View history charts for CPU, memory, network and disk usage.
- Start, stop, shut down and reboot virtual machines, containers and nodes.
- View virtual machine and container hardware configuration, and edit the supported settings.
- Browse node tasks and system logs page by page, with refresh.
- Terminals for nodes, virtual machines and containers, with local character rendering, text selection, copy, paste, system keyboard control and JuiceSSH-style shortcut keys.
- Supports self-signed Proxmox certificates and a configurable auto-refresh interval.
- Flat dark design with hairline panels, a light theme as its inverse, and dynamic colour on supported platforms.

## UI layer

Colours, type, spacing and motion come from tokens in `lib/ui/tokens.dart`; the theme is built once in `lib/ui/theme.dart` and read through `context.b` (`lib/ui/b_theme_extensions.dart`). Shared widgets live in `lib/ui/widgets/` (`BAppBar`, `BRow`, `BPanel`, `BSectionHeader`, `BButton`, `BProgress`, sheets and dialogs) and charts in `lib/ui/charts/`.

Rules the screens follow: no blur or shadows, lists are lazy (`ListView.builder` or slivers, no `shrinkWrap`), a refresh with unchanged data does not call `setState`, painters cache their `Paint`, `Path` and `TextPainter` objects per data version, and animations use transform or opacity only and honour reduced motion. `lib/core/ui/` still holds a few compatibility shims (`GlassCard`, `AppSection`, `StatusGlowChip`, `GlassProgressBar`, `GlassTokens`) that new code should not use.

## License

This project is released under the [MIT License](LICENSE).
