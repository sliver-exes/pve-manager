// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'PVE Manager';

  @override
  String get addServer => 'Add server';

  @override
  String get settings => 'Settings';

  @override
  String get autoRefreshInterval => 'Auto refresh interval';

  @override
  String get selectAutoRefreshInterval => 'Select auto refresh interval';

  @override
  String secondsInterval(int seconds) {
    return '${seconds}s';
  }

  @override
  String get editServer => 'Edit server';

  @override
  String get edit => 'Edit';

  @override
  String get delete => 'Delete';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get add => 'Add';

  @override
  String get confirm => 'Confirm';

  @override
  String get verify => 'Verify';

  @override
  String get enable => 'Enable';

  @override
  String get disable => 'Disable';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get retry => 'Retry';

  @override
  String get progressLoading => 'Loading';

  @override
  String get progressSaving => 'Saving';

  @override
  String get cloneStarting => 'Starting clone...';

  @override
  String get refresh => 'Refresh';

  @override
  String get back => 'Back';

  @override
  String get close => 'Close';

  @override
  String get power => 'Power';

  @override
  String get hardwareConfig => 'Hardware config';

  @override
  String get configValue => 'Config value';

  @override
  String get configSaved => 'Config saved';

  @override
  String get notEditable => 'Not editable';

  @override
  String get features => 'Features';

  @override
  String get editFeatures => 'Edit features';

  @override
  String get featureKeyctl => 'Keyctl';

  @override
  String get featureNesting => 'Nesting';

  @override
  String get featureMknod => 'Create device nodes';

  @override
  String get experimental => 'Experimental';

  @override
  String get requiresUnprivilegedContainer =>
      'Requires an unprivileged container';

  @override
  String get bootOrder => 'Boot order';

  @override
  String get selectBootDevices => 'Select boot devices';

  @override
  String get noBootDevices => 'No bootable devices found';

  @override
  String get onBoot => 'Start at boot';

  @override
  String get editCpu => 'Edit CPU';

  @override
  String get cpuType => 'CPU type';

  @override
  String get cpuAffinity => 'CPU affinity';

  @override
  String get osType => 'OS type';

  @override
  String get tags => 'Tags';

  @override
  String get network => 'Network';

  @override
  String get architecture => 'Architecture';

  @override
  String get bridge => 'Bridge';

  @override
  String get model => 'Model';

  @override
  String get vlanTag => 'VLAN tag';

  @override
  String get firewall => 'Firewall';

  @override
  String get disconnected => 'Disconnected';

  @override
  String get rateLimit => 'Rate limit (MB/s)';

  @override
  String get mtu => 'MTU';

  @override
  String get multiqueue => 'Multiqueue';

  @override
  String get ipAddress => 'IP address';

  @override
  String get gateway => 'Gateway';

  @override
  String get macAddress => 'MAC address';

  @override
  String get networkName => 'Name';

  @override
  String get networkType => 'Type';

  @override
  String get cpuUnits => 'CPU weight';

  @override
  String get editMemory => 'Edit memory';

  @override
  String get memoryMib => 'Memory (MiB)';

  @override
  String get minimumMemoryMib => 'Minimum memory (MiB)';

  @override
  String get memoryShares => 'Shares';

  @override
  String get defaultMemoryShares => 'Default (1000)';

  @override
  String get ballooningDevice => 'Ballooning device';

  @override
  String get allowKsm => 'Allow KSM';

  @override
  String get machine => 'Machine';

  @override
  String get display => 'Display';

  @override
  String get scsiController => 'SCSI controller';

  @override
  String get cpuSockets => 'CPU sockets';

  @override
  String get defaultValue => 'Default';

  @override
  String get terminal => 'Terminal';

  @override
  String get terminalConnecting => 'Connecting...';

  @override
  String get terminalReconnecting => 'Reconnecting...';

  @override
  String get terminalDisconnected => 'Connection closed';

  @override
  String get terminalAuthenticationFailed => 'Terminal authentication failed';

  @override
  String get terminalCopied => 'Copied';

  @override
  String get terminalPasted => 'Pasted';

  @override
  String get reconnect => 'Reconnect';

  @override
  String get tasksAndLogs => 'Tasks and logs';

  @override
  String get tasks => 'Tasks';

  @override
  String get logs => 'Logs';

  @override
  String get loadTasks => 'Load tasks';

  @override
  String get loadLogs => 'Load logs';

  @override
  String get loadMore => 'Load more';

  @override
  String get noTasks => 'No tasks';

  @override
  String get failedOnly => 'Failed only';

  @override
  String get noLogs => 'No logs';

  @override
  String get noData => 'No data';

  @override
  String get noServers => 'No servers yet';

  @override
  String get emptyServersHint =>
      'Tap the add button in the bottom right to add a Proxmox server.';

  @override
  String get serverName => 'Name';

  @override
  String get serverNameHint => 'PVE Home';

  @override
  String get proxmoxAddress => 'Proxmox address';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get realm => 'Realm';

  @override
  String get authMethod => 'Authentication';

  @override
  String get passwordLogin => 'Password';

  @override
  String get apiTokenLogin => 'API token';

  @override
  String get apiTokenId => 'Token ID';

  @override
  String get apiTokenSecret => 'Token secret';

  @override
  String get allowSelfSignedCertificate => 'Ignore TLS certificate errors';

  @override
  String get selfSignedCertificateWarning =>
      'The first certificate you accept is pinned and any other one is refused until you confirm it. Enable it only for a PVE host you control.';

  @override
  String get twoFactorTitle => 'Two-factor authentication required';

  @override
  String get twoFactorCode => 'Verification code';

  @override
  String get twoFactorCodeHint => 'TOTP; use recovery:xxxx for a recovery code';

  @override
  String get enterTwoFactorCode => 'Enter the verification code';

  @override
  String get enterProxmoxAddress => 'Enter the Proxmox address';

  @override
  String get invalidAddress => 'Invalid address';

  @override
  String get unsupportedScheme => 'Only http or https is supported';

  @override
  String get enterUsername => 'Enter username';

  @override
  String get enterPassword => 'Enter password';

  @override
  String get enterApiTokenId => 'Enter the token ID';

  @override
  String get enterApiTokenSecret => 'Enter the token secret';

  @override
  String get apiTokenWebConsoleUnsupported =>
      'API tokens cannot authenticate the web VNC console. Use password login instead.';

  @override
  String get neverConnected => 'Never connected';

  @override
  String lastLogin(Object time) {
    return 'Last login: $time';
  }

  @override
  String get nodes => 'Nodes';

  @override
  String get guests => 'VMs and containers';

  @override
  String get storage => 'Storage';

  @override
  String get storageOverview => 'Overview';

  @override
  String get storageBackups => 'Backups';

  @override
  String get storageVmDisks => 'VM disks';

  @override
  String get storageCtVolumes => 'CT volumes';

  @override
  String get storageIsoImages => 'ISO images';

  @override
  String get storageCtTemplates => 'CT templates';

  @override
  String get storageSnippets => 'Snippets';

  @override
  String get storageImport => 'Import';

  @override
  String get storagePermissions => 'Permissions';

  @override
  String get storageStatus => 'Status';

  @override
  String get storagePath => 'Path';

  @override
  String get storageBackendType => 'Type';

  @override
  String get storageCapacity => 'Capacity';

  @override
  String get storageAvailable => 'Available';

  @override
  String get storageEnabled => 'Enabled';

  @override
  String get storageShared => 'Shared';

  @override
  String get storageContent => 'Content';

  @override
  String get storageVmid => 'VM/CT ID';

  @override
  String get storageNoContent => 'No matching content in this storage.';

  @override
  String get storageSectionUnsupported => 'This section is not supported yet.';

  @override
  String nodesCount(int count) {
    return '$count nodes';
  }

  @override
  String itemsCount(int count) {
    return '$count items';
  }

  @override
  String get noNodes => 'No nodes found.';

  @override
  String get noGuests => 'No VMs or containers found.';

  @override
  String get noStorage => 'No storage resources found.';

  @override
  String get noPermission => 'No permission';

  @override
  String get nodeDetails => 'Node details';

  @override
  String get systemInfo => 'System information';

  @override
  String get resourceUsage => 'Resource usage';

  @override
  String get cpuUsage => 'CPU usage';

  @override
  String get memoryHistory => 'Memory usage rate';

  @override
  String totalMemory(Object value) {
    return '(Total $value)';
  }

  @override
  String get networkIo => 'Network I/O';

  @override
  String get diskIo => 'Disk I/O';

  @override
  String get processor => 'Processor';

  @override
  String get cpuCores => 'CPU cores';

  @override
  String cpuCoresValue(int cores, int threads, int sockets) {
    return '$cores cores $threads threads $sockets sockets';
  }

  @override
  String get pveVersion => 'PVE version';

  @override
  String get kernelVersion => 'Kernel version';

  @override
  String get uptime => 'Uptime';

  @override
  String get loadAverage => 'Load average';

  @override
  String get temperature => 'Temperature';

  @override
  String get cpuFrequencyGhz => 'CPU frequency (GHz)';

  @override
  String get cpuTemperature => 'CPU temperature';

  @override
  String cpuFrequencyValue(int cores, Object ghz) {
    return '$cores cores | Avg: $ghz GHz';
  }

  @override
  String cpuFrequencyCurrentValue(Object ghz) {
    return 'Avg: $ghz GHz';
  }

  @override
  String cpuPackageTemperature(Object temperature) {
    return 'Package: $temperature';
  }

  @override
  String cpuCoreTemperature(Object average, Object range) {
    return 'Cores: Avg $average ($range)';
  }

  @override
  String temperatureValue(Object temperature) {
    return 'Temperature: $temperature';
  }

  @override
  String nvmeDiskLabel(int index) {
    return 'NVME$index';
  }

  @override
  String sataDiskLabel(int index) {
    return 'SATA$index';
  }

  @override
  String solidStateDiskLabel(int index) {
    return 'SSD$index';
  }

  @override
  String get memory => 'Memory';

  @override
  String get disk => 'Disk';

  @override
  String get swap => 'Swap';

  @override
  String get rootPartition => 'Root partition';

  @override
  String get capacity => 'Capacity';

  @override
  String get powerActions => 'Power actions';

  @override
  String get openTerminal => 'Terminal';

  @override
  String get openRemoteTerminal => 'Open remote terminal';

  @override
  String get consoleTextSerial => 'Text console (serial)';

  @override
  String get consoleScreenVnc => 'Screen (display/VNC)';

  @override
  String vncTitle(Object name) {
    return '$name VNC';
  }

  @override
  String terminalTitle(Object name) {
    return '$name terminal';
  }

  @override
  String get openDisplayVnc => 'Display (VNC)';

  @override
  String get hasDesktopPreference => 'Has desktop';

  @override
  String get hasDesktopPreferenceHint =>
      'Make Display (VNC) the main button for this VM';

  @override
  String serialTerminalTitle(Object name, Object port) {
    return '$name ($port)';
  }

  @override
  String get fitSize => 'Fit size';

  @override
  String get noSerialConsoleIntro => 'No serial console. To use the terminal:';

  @override
  String get noSerialConsoleStepHost => 'On the Proxmox host run';

  @override
  String get noSerialConsoleStepGuest =>
      'Fully power-cycle the VM, then inside the VM run';

  @override
  String get copyCommand => 'Copy command';

  @override
  String get commandCopied => 'Command copied';

  @override
  String get temperaturesTitle => 'Temperatures';

  @override
  String get fansTitle => 'Fans';

  @override
  String get networkTitle => 'Network';

  @override
  String get hwCpu => 'CPU';

  @override
  String get hwHottestCore => 'Hottest core';

  @override
  String get hwAllCores => 'All cores';

  @override
  String get hwBoard => 'Board';

  @override
  String get hwNvme => 'NVMe';

  @override
  String get hwOther => 'Other';

  @override
  String get hwNoLink => 'no link';

  @override
  String get hwFullDuplex => 'full duplex';

  @override
  String get hwHalfDuplex => 'half duplex';

  @override
  String get hardwareUnavailable =>
      'CPU temperatures, fans and link speed need shell access (root@pam). Disk temperatures are from SMART.';

  @override
  String hardwareFailed(String reason) {
    return 'Sensor read failed: $reason';
  }

  @override
  String fanFault(String name) {
    return '$name: not spinning (fault)';
  }

  @override
  String get hardwareProbeSetting => 'Read hardware sensors via node shell';

  @override
  String get hardwareProbeSettingSubtitle =>
      'Opens one read-only shell session per node visit (appears in the Proxmox task log)';

  @override
  String nodePowerConfirm(Object node, Object action) {
    return 'Run $action on node $node?';
  }

  @override
  String powerRequestSent(Object action) {
    return '$action request sent';
  }

  @override
  String get start => 'Start';

  @override
  String get shutdown => 'Shutdown';

  @override
  String get reboot => 'Reboot';

  @override
  String get stop => 'Stop';

  @override
  String get rebootNode => 'Reboot node';

  @override
  String get shutdownNode => 'Shutdown node';

  @override
  String get online => 'Online';

  @override
  String get running => 'Running';

  @override
  String get stopped => 'Stopped';

  @override
  String get node => 'Node';

  @override
  String get storageType => 'Storage';

  @override
  String get timeframeHour => '1 hour';

  @override
  String get timeframeDay => '1 day';

  @override
  String get timeframeWeek => '1 week';

  @override
  String get timeframeMonth => '1 month';

  @override
  String get timeframeYear => '1 year';

  @override
  String get runningGuests => 'Running guests';

  @override
  String get nativeConsoleMissing =>
      'The native remote console module is not loaded. Stop the app and run it again, or install the latest APK; hot restart cannot load new Android native code.';

  @override
  String get consoleOpenFailed => 'Failed to open remote console.';

  @override
  String get consoleFallbackTitle => 'Console';

  @override
  String get consoleInvalidArguments => 'Console arguments are incomplete.';

  @override
  String consoleLoadFailed(Object description) {
    return 'Console failed to load: $description';
  }

  @override
  String get unknownError => 'Unknown error';

  @override
  String get consoleCertificateError =>
      'Console certificate verification failed. Trust the PVE certificate, or enable ignoring certificate errors in the server settings.';

  @override
  String get consoleErrorHint =>
      'Tap the title bar to return, or use the system back button.';

  @override
  String get platformConsoleUnsupported =>
      'The built-in remote console is not supported on this platform yet.';

  @override
  String get socketError =>
      'Cannot connect to the Proxmox host. Check the address and network.';

  @override
  String get handshakeError =>
      'TLS certificate verification failed. Enable the self-signed certificate option and retry.';

  @override
  String get timeoutError =>
      'Request timed out. Check whether the Proxmox API is reachable.';

  @override
  String get formatError =>
      'The response is not valid JSON. Check that the address points to the Proxmox API.';

  @override
  String get httpError =>
      'The server sent a malformed HTTP response. Check that the address points to the Proxmox API.';

  @override
  String get webSocketError =>
      'The console connection was interrupted. Close the console and open it again.';

  @override
  String get tlsError =>
      'A secure connection could not be established. Check the certificate settings and retry.';

  @override
  String get responseTooLarge =>
      'The server response is too large to load (over 32 MiB).';

  @override
  String get sessionExpired => 'Session expired. Log in again.';

  @override
  String get guestConsoleOnly => 'Console can only be opened for VMs or CTs.';

  @override
  String get unsupportedResourceType => 'Unsupported resource type.';

  @override
  String get loginResponseInvalid =>
      'Unexpected login response. Check that the address points to the Proxmox API.';

  @override
  String get loginTicketMissing =>
      'Login response is missing a ticket. Check the account or permissions.';

  @override
  String get twoFactorRequired =>
      'This account requires two-factor authentication.';

  @override
  String get nodeStatusInvalid => 'Unexpected node status response.';

  @override
  String get terminalSessionInvalid => 'Unexpected terminal session response.';

  @override
  String get guestActionOnly => 'This action can only be run on a VM or CT.';

  @override
  String apiFormatInvalid(int statusCode) {
    return 'Unexpected API response format: HTTP $statusCode';
  }

  @override
  String requestFailed(int statusCode) {
    return 'Request failed: HTTP $statusCode';
  }

  @override
  String redirectResponse(int statusCode, Object location) {
    return 'The Proxmox API returned a redirect: HTTP $statusCode$location.\nUse an address like https://host:8006 instead of a web page or redirecting reverse proxy.';
  }

  @override
  String nonJsonResponse(
    Object uri,
    int statusCode,
    Object contentType,
    Object preview,
    Object hints,
  ) {
    return 'The response is not valid JSON.\nRequest: $uri\nStatus: HTTP $statusCode\nType: $contentType\nPreview: $preview\n$hints';
  }

  @override
  String get nonJsonHintApiAddress =>
      'Use the Proxmox API address, for example https://192.168.1.10:8006';

  @override
  String get nonJsonHintHtml =>
      'If the response preview starts with <!doctype html> or <html, the address points to a web page or reverse proxy page';

  @override
  String get nonJsonHintWeb =>
      'If you are running Flutter Web, switch to Android or Windows';

  @override
  String get emptyResponsePreview => '<empty>';

  @override
  String durationDaysHoursMinutes(int days, int hours, int minutes) {
    return '${days}d ${hours}h ${minutes}m';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '${hours}h ${minutes}m';
  }

  @override
  String durationMinutes(int minutes) {
    return '${minutes}m';
  }

  @override
  String get alertsSection => 'Alerts';

  @override
  String get settingsGeneral => 'General';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsSecurity => 'Security';

  @override
  String get settingsData => 'Data';

  @override
  String get settingsAbout => 'About';

  @override
  String get alertCpuWarn => 'CPU warning temperature';

  @override
  String get alertBoardWarn => 'Board / other sensor warning';

  @override
  String alertTempValue(int value) {
    return '$value °C';
  }

  @override
  String get alertThresholdDialogTitle => 'Warning temperature (°C)';

  @override
  String alertThresholdRange(int min, int max) {
    return 'Enter a value from $min to $max';
  }

  @override
  String get alertFanStall => 'Fan stall alert';

  @override
  String get alertFanStallSubtitle =>
      'Warn when a fan reads 0 RPM while the CPU is warm, or after it was spinning';

  @override
  String get backgroundChecks => 'Background checks';

  @override
  String get backgroundChecksSubtitle =>
      'Checks node hardware periodically while the app is closed. Each check opens one shell session per node, which shows in the Proxmox task log.';

  @override
  String get backgroundCheckInterval => 'Check every';

  @override
  String minutesInterval(int minutes) {
    return '$minutes min';
  }

  @override
  String get notificationsDenied =>
      'Notification permission was denied, so background checks stay off.';

  @override
  String alertCpuHot(String value, int limit) {
    return 'CPU at $value °C (warning at $limit °C)';
  }

  @override
  String alertBoardHot(Object sensor, String value, int limit) {
    return '$sensor at $value °C (warning at $limit °C)';
  }

  @override
  String alertFanStalled(Object fan) {
    return 'Fan stalled: $fan reads 0 RPM';
  }

  @override
  String get alertBadgeTooltip => 'Hardware warning';

  @override
  String alertNotificationTitle(Object node) {
    return 'Hardware alert: $node';
  }

  @override
  String get alertChannelName => 'Hardware alerts';

  @override
  String get alertChannelDescription =>
      'Overheating and fan stall warnings from background checks';

  @override
  String get snapshots => 'Snapshots';

  @override
  String get snapshotsEmpty => 'No snapshots yet';

  @override
  String get snapshotYouAreHere => 'You are here';

  @override
  String snapshotParent(Object parent) {
    return 'Parent: $parent';
  }

  @override
  String get snapshotIncludesRam => 'Includes RAM';

  @override
  String get createSnapshot => 'Create snapshot';

  @override
  String get snapshotName => 'Name';

  @override
  String get snapshotNameInvalid =>
      'Start with a letter, then 1 to 39 letters, digits, _ or -';

  @override
  String get snapshotDescription => 'Description (optional)';

  @override
  String get snapshotIncludeRam => 'Include RAM';

  @override
  String get snapshotRollback => 'Roll back';

  @override
  String snapshotRollbackTitle(Object name) {
    return 'Roll back to $name?';
  }

  @override
  String get snapshotRollbackWarning =>
      'The current state of this guest will be lost and replaced by the snapshot. This cannot be undone.';

  @override
  String snapshotTypeToConfirm(Object name) {
    return 'Type $name to confirm';
  }

  @override
  String snapshotDeleteTitle(Object name) {
    return 'Delete snapshot $name?';
  }

  @override
  String get snapshotDeleteWarning =>
      'The snapshot will be removed permanently.';

  @override
  String get snapshotTaskRunning => 'Working on the server...';

  @override
  String get snapshotTaskDone => 'Done';

  @override
  String snapshotTaskFailed(Object reason) {
    return 'The task failed: $reason';
  }

  @override
  String get snapshotTaskTimeout =>
      'Still running on the server. Refresh to check the result.';

  @override
  String get snapshotNoPermission =>
      'You do not have permission for snapshots on this guest.';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockSubtitle =>
      'Ask for the device PIN, pattern, password or biometrics when opening the app. Stays on this device.';

  @override
  String get appLockTimeout => 'Lock after';

  @override
  String get appLockImmediately => 'Immediately';

  @override
  String get appLockOneMinute => '1 minute in background';

  @override
  String get appLockFiveMinutes => '5 minutes in background';

  @override
  String get appLockUnavailable =>
      'Set up a screen lock (PIN, pattern, password or biometrics) in Android settings to use app lock.';

  @override
  String get appLockReason => 'Unlock PVE Manager';

  @override
  String get appLockedTitle => 'PVE Manager is locked';

  @override
  String get appLockFailed => 'Authentication did not succeed.';

  @override
  String get unlock => 'Unlock';

  @override
  String get hideInRecents => 'Hide content in recent apps';

  @override
  String get hideInRecentsSubtitle =>
      'Blanks the app preview in the recent apps list and blocks screenshots.';

  @override
  String get terminalThemeSetting => 'Terminal theme';

  @override
  String get terminalThemeBlack => 'Terminal (black)';

  @override
  String get terminalThemeUbuntu => 'Ubuntu (aubergine)';

  @override
  String get terminalThemeDark => 'Dark';

  @override
  String get terminalThemeApp => 'App theme';

  @override
  String get brightBoldSetting => 'Bright bold colours';

  @override
  String get brightBoldSettingSubtitle =>
      'Draw bold text in the bright variant of the 8 basic colours, like xterm and most SSH clients.';

  @override
  String get bellVibrateSetting => 'Vibrate on bell';

  @override
  String get bellVibrateSettingSubtitle =>
      'Vibrate when a program rings the terminal bell. The screen always flashes briefly.';

  @override
  String get extraKeysBarSetting => 'Extra keys bar';

  @override
  String get extraKeysBarSubtitle =>
      'Always shows the Esc/Ctrl/arrow rows like Termux. Auto shows them only while the on-screen keyboard is up.';

  @override
  String get extraKeysBarAuto => 'Auto';

  @override
  String get extraKeysBarAlways => 'Always';

  @override
  String get extraKeysBarNever => 'Never';

  @override
  String get ubuntuPromptSetting => 'Ubuntu-style prompt';

  @override
  String get ubuntuPromptSettingSubtitle =>
      'Green user@host prompt and coloured ls/grep in node, container and VM serial shells, set when the first shell prompt appears. For the session only; nothing is changed on the server. Serial consoles also get the window size.';

  @override
  String get terminalFontSetting => 'Font';

  @override
  String get terminalFontSystem => 'System monospace';

  @override
  String get terminalFontSizeSetting => 'Font size';

  @override
  String terminalFontSizeValue(String size) {
    return '$size pt';
  }

  @override
  String get terminalFontSizeSubtitle =>
      '8 to 28. You can also pinch the terminal to zoom.';

  @override
  String get terminalFontPreview => 'user@host:~\$ ls -la';

  @override
  String get displaySizeSetting => 'Display size';

  @override
  String displaySizeValue(String percent) {
    return '$percent%';
  }

  @override
  String get displaySizeSubtitle =>
      'Scales the whole app. The terminal font has its own size.';

  @override
  String get accentSetting => 'Accent colour';

  @override
  String get accentCrimson => 'Orange';

  @override
  String get accentCyan => 'Cyan';

  @override
  String get accentPurple => 'Purple';

  @override
  String get accentGreen => 'Green';

  @override
  String get accentDynamic => 'Dynamic (Material You)';

  @override
  String get terminalScrollbackSetting => 'Scrollback';

  @override
  String get terminalScrollbackSubtitle =>
      'Lines kept for scrolling back. Less uses less memory. Applies to the next terminal you open.';

  @override
  String get backupNow => 'Backup now';

  @override
  String get backupStorage => 'Backup storage';

  @override
  String get backupMode => 'Mode';

  @override
  String get backupModeSnapshot => 'Snapshot';

  @override
  String get backupModeSuspend => 'Suspend';

  @override
  String get backupModeStop => 'Stop';

  @override
  String get backupCompression => 'Compression';

  @override
  String get backupCompressNone => 'None';

  @override
  String get backupStart => 'Start backup';

  @override
  String get backupNoStorage => 'No storage on this node accepts backups.';

  @override
  String get restoreBackup => 'Restore from backup';

  @override
  String get restoreSelectBackup => 'Backup';

  @override
  String get restoreNoBackups => 'No backups of this guest on this storage.';

  @override
  String restoreWarning(Object vmid) {
    return 'Restoring overwrites guest $vmid with the backup. Current data is lost.';
  }

  @override
  String get restoreAction => 'Restore';

  @override
  String typeVmidToConfirm(Object vmid) {
    return 'Type $vmid to confirm';
  }

  @override
  String get guestSuspend => 'Suspend';

  @override
  String get guestResume => 'Resume';

  @override
  String get guestReset => 'Reset';

  @override
  String guestActionConfirmTitle(Object action, Object name) {
    return '$action $name?';
  }

  @override
  String get guestActionConfirmBody =>
      'The guest is affected immediately and unsaved data may be lost.';

  @override
  String get moreActions => 'More actions';

  @override
  String get deleteGuest => 'Delete guest';

  @override
  String deleteGuestTitle(Object name) {
    return 'Delete $name?';
  }

  @override
  String get deleteGuestWarning =>
      'The guest and all its disks are removed permanently. This cannot be undone.';

  @override
  String get deleteGuestPurge => 'Purge from job configurations';

  @override
  String get deleteGuestDestroyUnreferenced =>
      'Destroy unreferenced disks owned by guest';

  @override
  String get taskLog => 'Task log';

  @override
  String get taskStop => 'Stop task';

  @override
  String get taskStopConfirm => 'Stop this task?';

  @override
  String get taskStopRequested => 'Stop requested';

  @override
  String get taskLogEmpty => 'The log is empty.';

  @override
  String get search => 'Search';

  @override
  String get filterAll => 'All';

  @override
  String get filter => 'Filter';

  @override
  String get filtered => 'Filtered';

  @override
  String get clearFilters => 'Clear';

  @override
  String get sortVmid => 'VMID';

  @override
  String get statusLabel => 'Status';

  @override
  String get poolLabel => 'Pool';

  @override
  String get noMatches => 'Nothing matches the filter.';

  @override
  String get snapshotEditDescription => 'Edit description';

  @override
  String get snapshotDescriptionSaved => 'Description saved';

  @override
  String get diskActions => 'Disk actions';

  @override
  String get diskResize => 'Resize disk';

  @override
  String get diskResizeSize => 'Size, for example +10G or 32G';

  @override
  String get diskResizeInvalid => 'Enter a size such as +10G.';

  @override
  String get diskMove => 'Move disk';

  @override
  String get diskMoveTarget => 'Target storage';

  @override
  String get diskMoveDeleteSource => 'Delete the source after moving';

  @override
  String get diskMoveNoStorage => 'No storage available for this disk.';

  @override
  String get isoMount => 'Mount ISO';

  @override
  String get isoEject => 'Eject ISO';

  @override
  String get isoSelect => 'ISO image';

  @override
  String get isoNone => 'No ISO images found.';

  @override
  String isoEjectConfirm(Object slot) {
    return 'Eject the medium from $slot?';
  }

  @override
  String get undo => 'Undo';

  @override
  String serverDeleted(Object name) {
    return 'Deleted $name';
  }

  @override
  String get duplicate => 'Duplicate';

  @override
  String duplicateServerName(Object name) {
    return '$name (copy)';
  }

  @override
  String get guestStarting => 'Starting...';

  @override
  String get guestShuttingDown => 'Shutting down...';

  @override
  String get guestRebooting => 'Rebooting...';

  @override
  String get guestStopping => 'Stopping...';

  @override
  String get guestSuspending => 'Suspending...';

  @override
  String get guestResuming => 'Resuming...';

  @override
  String get guestResetting => 'Resetting...';

  @override
  String guestStatusSettled(Object name, Object status) {
    return '$name is now $status';
  }

  @override
  String guestActionTimedOut(Object name) {
    return '$name is taking longer than expected. Pull to refresh later.';
  }

  @override
  String staleDataBanner(Object ago) {
    return 'Last updated $ago - offline. Tap to retry.';
  }

  @override
  String get staleDataBannerUnknown =>
      'Offline - showing saved data. Tap to retry.';

  @override
  String get agoJustNow => 'just now';

  @override
  String agoMinutes(Object count) {
    return '$count min ago';
  }

  @override
  String agoHours(Object count) {
    return '$count h ago';
  }

  @override
  String agoDays(Object count) {
    return '$count d ago';
  }

  @override
  String get alertActionOpen => 'Open';

  @override
  String get alertActionMute => 'Mute 1 h';

  @override
  String holdToConfirm(Object action) {
    return 'Hold to $action';
  }

  @override
  String get holdToConfirmHint => 'Press and hold the button to confirm.';

  @override
  String get taskFollow => 'Follow';

  @override
  String get taskFollowPause => 'Pause following';

  @override
  String get taskMoreActions => 'More actions';

  @override
  String get taskCopyLog => 'Copy log';

  @override
  String get taskShareLog => 'Share log';

  @override
  String get taskLogCopied => 'Log copied';

  @override
  String get valueCopied => 'Copied';

  @override
  String get sortBy => 'Sort by';

  @override
  String get sortName => 'Name';

  @override
  String get sortCpu => 'CPU';

  @override
  String get sortMemory => 'Memory';

  @override
  String get sortUptime => 'Uptime';

  @override
  String get notes => 'Notes';

  @override
  String get recoveryCode => 'Recovery code';

  @override
  String get useRecoveryCode => 'Use recovery code';

  @override
  String get useAuthenticatorCode => 'Use authenticator code';

  @override
  String get duplicateServerTitle => 'Server already added';

  @override
  String duplicateServerBody(String name) {
    return '\"$name\" uses the same address and user. Edit it instead?';
  }

  @override
  String get addAnyway => 'Add anyway';

  @override
  String get editExisting => 'Edit existing';

  @override
  String get trustCertificateTitle => 'Trust this certificate?';

  @override
  String trustCertificateBody(String host) {
    return '$host presented a certificate that is not signed by a trusted authority. Compare the fingerprint with your server before you continue.';
  }

  @override
  String get certificateChangedTitle => 'Certificate changed';

  @override
  String certificateChangedBody(String host) {
    return 'The certificate of $host is not the one you trusted before. The server may have renewed it, or someone may be intercepting the connection.';
  }

  @override
  String get certificateFingerprint => 'SHA-256 fingerprint';

  @override
  String get certificatePinned => 'Trusted before';

  @override
  String get certificatePresented => 'Presented now';

  @override
  String get trustCertificate => 'Trust';

  @override
  String get plainHttpPasswordWarning =>
      'This server uses http://, so its password is sent unencrypted. Use https:// if you can.';

  @override
  String get showSecret => 'Show';

  @override
  String get hideSecret => 'Hide';

  @override
  String chartSummary(
    String title,
    String latest,
    String peak,
    String average,
  ) {
    return '$title: now $latest, peak $peak, average $average over the period shown';
  }

  @override
  String get offlineCache => 'Offline cache';

  @override
  String get clearCache => 'Clear';

  @override
  String get cacheCleared => 'Offline cache cleared';

  @override
  String get copyDiagnostics => 'Copy diagnostics';

  @override
  String get copyDiagnosticsHint =>
      'App and PVE version, OS and last error. No passwords or tokens.';

  @override
  String get quickCommands => 'Quick commands';

  @override
  String get clone => 'Clone';

  @override
  String cloneTitle(String name) {
    return 'Clone $name';
  }

  @override
  String get cloneNewId => 'New VMID';

  @override
  String get cloneNewIdInvalid => 'Enter a free VMID of 100 or more';

  @override
  String get cloneName => 'Name';

  @override
  String get cloneNameInvalid => 'Letters, digits, hyphens and dots only';

  @override
  String get cloneModeLinked => 'Linked clone';

  @override
  String get cloneModeFull => 'Full clone';

  @override
  String get cloneTargetStorage => 'Target storage';

  @override
  String get cloneSameStorage => 'Same as source';

  @override
  String get cloneTargetNode => 'Target node';

  @override
  String get clonePool => 'Pool (optional)';

  @override
  String get templateBadge => 'Template';

  @override
  String get convertToTemplate => 'Convert to template';

  @override
  String get convertTemplateTitle => 'Convert to template?';

  @override
  String convertTemplateBody(String name) {
    return '$name will become a template and can no longer be started. This cannot be undone from this app.';
  }

  @override
  String get convertAction => 'Convert';

  @override
  String get licensesTitle => 'Open source licences';

  @override
  String get licensesSubtitle =>
      'Includes Termux terminal-emulator and terminal-view (Apache-2.0)';

  @override
  String get terminalKeySlash => 'Slash';

  @override
  String get terminalKeyPipe => 'Vertical bar';

  @override
  String get terminalKeyUp => 'Up arrow';

  @override
  String get terminalKeyDown => 'Down arrow';

  @override
  String get terminalKeyLeft => 'Left arrow';

  @override
  String get terminalKeyRight => 'Right arrow';

  @override
  String get terminalKeyPageUp => 'Page up';

  @override
  String get terminalKeyPageDown => 'Page down';

  @override
  String get terminalKeyHome => 'Home';

  @override
  String get terminalKeyEnd => 'End';

  @override
  String get terminalKeyFocusKeyboard => 'Show keyboard';

  @override
  String get terminalKeyToggleKeyboard => 'Show or hide keyboard';

  @override
  String get terminalMoreActions => 'More actions';
}
