# PVE Manager performance pass (branch perf/opt)

Benchmark: `flutter test test/perf_bench_test.dart` (debug-mode widget test, Linux, 150 guests,
3 nodes; counts widget rebuilds via `debugOnRebuildDirtyWidget`, counts offscreen layers).
Timings are debug CPU (build+layout+paint, no raster), only comparable on the same machine.
Rebuild counts and layer counts are the reliable numbers.

| Scenario | Before | After |
|---|---|---|
| Dashboard scroll, 40 drags: rebuilds | 16730 | 569 |
| Dashboard scroll: ms per drag | 12.5 | 8.8-10 |
| Dashboard refresh, data unchanged, 6 ticks: rebuilds | 99561 | 28 |
| Dashboard refresh, unchanged: ms per tick | 107 | 9-11 |
| Dashboard refresh, data changed, 6 ticks: rebuilds | 99486 | 22098 |
| Dashboard refresh, changed: ms per tick | 78 | 32-36 |
| BackdropFilter layers on a page (app bar) | 1 | 0 |
| Guest detail poll, 8 ticks: rebuilds | 2400 | 2260 |
| Filter sheet open: ms / rebuilds | 118 / 1907 | 96-100 / 1907 |
| Node charts update, rebuilds | 1641 | 1641 (already RepaintBoundary) |
| Terminal inset changes, rebuilds | 2364 | 2364 (unchanged by design) |

## What changed
- Dashboard: a refresh that returns the same numbers no longer rebuilds anything
  (`PveSnapshot.fingerprint`); a changed one rebuilds once instead of twice.
- Guest list: each row is a `_GuestTile` cached per guest signature, so unchanged rows are
  not rebuilt; the guest panel is kept alive, so scrolling past 150 rows no longer tears it
  down and rebuilds it (this was the main scroll cost).
- Guest detail: history refresh only rebuilds the charts when the points changed.
- App bar: near-opaque fill, no live BackdropFilter over scrolling content. Blur stays behind
  modals (sheets, dialogs).
- JSON over 64 KB (big task logs, guest lists) is decoded on a worker isolate.
- Release build: `--split-debug-info=build/symbols`.

## Already in place, left alone
- Refresh pauses in the background (RefreshScheduler), backoff, visibility check.
- Deferred startup (background alerts after 3 s). Charts and terminal already in RepaintBoundary.
- R8: Flutter's Gradle plugin shrinks release builds by default.

## Skipped and why
- PlatformView mode (TLHC): the Termux view uses hybrid composition; texture layer risks
  soft-keyboard input and selection, which a widget test cannot verify. Not changed.
- Rust: numbers show no Dart-compute bottleneck (rebuilds were the cost), so no crate.
- Lazy sliver rows for the guest list: needs the AppSection card look rebuilt as slivers;
  the cached rows and keep-alive remove most of the cost. Cold build is still ~9000 rebuilds.
- Opacity/clip layers: counted (about 11 opacity layers on the dashboard, from fades); left.
- Splitting files over 400 lines (guest_config_screen 2255, node_detail 1179, ...): not done.

## Removed (behaviour unchanged)
- `cluster_summary.dart` (unused widget), `GlassSurface` (folded into the app bar),
  `terminalStatusBanner*Color`, `terminalBackgroundCssColor`, `_toCssColor`, `hasLink` (node_hardware),
  `ProxmoxClient.displayHost`, `nodeShellConsoleUri`, two unused page-size constants.
- 16 unused l10n strings (enterRealm, storageDetails, storageUsed, storageActive,
  storageVolume, storageFormat, storageCreatedAt, openVnc, openRemoteVnc, guestActionSent,
  onlineNodes, totalResources, appearanceSection, terminalScrollbackLines, filterPool, cloneMode).
- No unused pubspec dependencies found.
- `dart fix --apply`: 77 fixes in 58 files (import order, redundant args, lambdas).
- analysis_options: strict-casts, strict-raw-types and extra lints (no new findings in lib).
- lib/ lines (excluding generated l10n): 25844 before, 25761 after. Generated l10n 1662 -> 1608 lines.
- `TerminalExtraKeysBar` to EOF: sha256 dba3d86b... unchanged.

## Round 2: Termux-style defaults and motion (bench re-run, numbers held)
- Extra-keys bar default is now Always (setting kept). One-time migration (prefs flag
  `extra_keys_default_v2`) moves installs on Auto to Always; Never is kept. Tests added.
  The bar sits above the navigation bar when the keyboard is closed and on the keyboard
  while it is up; the terminal still resizes once (SettledKeyboardInset).
- Page transitions on Android: Flutter's PredictiveBackPageTransitionsBuilder (system slide
  plus predictive back), wrapped so each page keeps its opaque background.
- Content swaps (SmoothSwitcher): plain 150 ms fade, no scale. No Hero, no animated list.
  Sheets and dialogs keep the platform route motion. Zero durations under "Remove animations"
  (tests added).
- Bench after: dashboard scroll rebuilds 569, unchanged refresh 28, changed refresh 22092,
  filter sheet 1644 rebuilds, terminal inset 2674 rebuilds (bar now always built; was 2364).
- dart format applied to lib (formatting-only diffs in about 28 files).
