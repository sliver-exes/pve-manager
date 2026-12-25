import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'PVE Manager'**
  String get appTitle;

  /// No description provided for @addServer.
  ///
  /// In en, this message translates to:
  /// **'Add server'**
  String get addServer;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @autoRefreshInterval.
  ///
  /// In en, this message translates to:
  /// **'Auto refresh interval'**
  String get autoRefreshInterval;

  /// No description provided for @selectAutoRefreshInterval.
  ///
  /// In en, this message translates to:
  /// **'Select auto refresh interval'**
  String get selectAutoRefreshInterval;

  /// No description provided for @secondsInterval.
  ///
  /// In en, this message translates to:
  /// **'{seconds}s'**
  String secondsInterval(int seconds);

  /// No description provided for @editServer.
  ///
  /// In en, this message translates to:
  /// **'Edit server'**
  String get editServer;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @verify.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get verify;

  /// No description provided for @enable.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get enable;

  /// No description provided for @disable.
  ///
  /// In en, this message translates to:
  /// **'Disable'**
  String get disable;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @progressLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get progressLoading;

  /// No description provided for @progressSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get progressSaving;

  /// No description provided for @cloneStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting clone...'**
  String get cloneStarting;

  /// No description provided for @refresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get refresh;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @power.
  ///
  /// In en, this message translates to:
  /// **'Power'**
  String get power;

  /// No description provided for @hardwareConfig.
  ///
  /// In en, this message translates to:
  /// **'Hardware config'**
  String get hardwareConfig;

  /// No description provided for @configValue.
  ///
  /// In en, this message translates to:
  /// **'Config value'**
  String get configValue;

  /// No description provided for @configSaved.
  ///
  /// In en, this message translates to:
  /// **'Config saved'**
  String get configSaved;

  /// No description provided for @notEditable.
  ///
  /// In en, this message translates to:
  /// **'Not editable'**
  String get notEditable;

  /// No description provided for @features.
  ///
  /// In en, this message translates to:
  /// **'Features'**
  String get features;

  /// No description provided for @editFeatures.
  ///
  /// In en, this message translates to:
  /// **'Edit features'**
  String get editFeatures;

  /// No description provided for @featureKeyctl.
  ///
  /// In en, this message translates to:
  /// **'Keyctl'**
  String get featureKeyctl;

  /// No description provided for @featureNesting.
  ///
  /// In en, this message translates to:
  /// **'Nesting'**
  String get featureNesting;

  /// No description provided for @featureMknod.
  ///
  /// In en, this message translates to:
  /// **'Create device nodes'**
  String get featureMknod;

  /// No description provided for @experimental.
  ///
  /// In en, this message translates to:
  /// **'Experimental'**
  String get experimental;

  /// No description provided for @requiresUnprivilegedContainer.
  ///
  /// In en, this message translates to:
  /// **'Requires an unprivileged container'**
  String get requiresUnprivilegedContainer;

  /// No description provided for @bootOrder.
  ///
  /// In en, this message translates to:
  /// **'Boot order'**
  String get bootOrder;

  /// No description provided for @selectBootDevices.
  ///
  /// In en, this message translates to:
  /// **'Select boot devices'**
  String get selectBootDevices;

  /// No description provided for @noBootDevices.
  ///
  /// In en, this message translates to:
  /// **'No bootable devices found'**
  String get noBootDevices;

  /// No description provided for @onBoot.
  ///
  /// In en, this message translates to:
  /// **'Start at boot'**
  String get onBoot;

  /// No description provided for @editCpu.
  ///
  /// In en, this message translates to:
  /// **'Edit CPU'**
  String get editCpu;

  /// No description provided for @cpuType.
  ///
  /// In en, this message translates to:
  /// **'CPU type'**
  String get cpuType;

  /// No description provided for @cpuAffinity.
  ///
  /// In en, this message translates to:
  /// **'CPU affinity'**
  String get cpuAffinity;

  /// No description provided for @osType.
  ///
  /// In en, this message translates to:
  /// **'OS type'**
  String get osType;

  /// No description provided for @tags.
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get tags;

  /// No description provided for @network.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get network;

  /// No description provided for @architecture.
  ///
  /// In en, this message translates to:
  /// **'Architecture'**
  String get architecture;

  /// No description provided for @bridge.
  ///
  /// In en, this message translates to:
  /// **'Bridge'**
  String get bridge;

  /// No description provided for @model.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// No description provided for @vlanTag.
  ///
  /// In en, this message translates to:
  /// **'VLAN tag'**
  String get vlanTag;

  /// No description provided for @firewall.
  ///
  /// In en, this message translates to:
  /// **'Firewall'**
  String get firewall;

  /// No description provided for @disconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get disconnected;

  /// No description provided for @rateLimit.
  ///
  /// In en, this message translates to:
  /// **'Rate limit (MB/s)'**
  String get rateLimit;

  /// No description provided for @mtu.
  ///
  /// In en, this message translates to:
  /// **'MTU'**
  String get mtu;

  /// No description provided for @multiqueue.
  ///
  /// In en, this message translates to:
  /// **'Multiqueue'**
  String get multiqueue;

  /// No description provided for @ipAddress.
  ///
  /// In en, this message translates to:
  /// **'IP address'**
  String get ipAddress;

  /// No description provided for @gateway.
  ///
  /// In en, this message translates to:
  /// **'Gateway'**
  String get gateway;

  /// No description provided for @macAddress.
  ///
  /// In en, this message translates to:
  /// **'MAC address'**
  String get macAddress;

  /// No description provided for @networkName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get networkName;

  /// No description provided for @networkType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get networkType;

  /// No description provided for @cpuUnits.
  ///
  /// In en, this message translates to:
  /// **'CPU weight'**
  String get cpuUnits;

  /// No description provided for @editMemory.
  ///
  /// In en, this message translates to:
  /// **'Edit memory'**
  String get editMemory;

  /// No description provided for @memoryMib.
  ///
  /// In en, this message translates to:
  /// **'Memory (MiB)'**
  String get memoryMib;

  /// No description provided for @minimumMemoryMib.
  ///
  /// In en, this message translates to:
  /// **'Minimum memory (MiB)'**
  String get minimumMemoryMib;

  /// No description provided for @memoryShares.
  ///
  /// In en, this message translates to:
  /// **'Shares'**
  String get memoryShares;

  /// No description provided for @defaultMemoryShares.
  ///
  /// In en, this message translates to:
  /// **'Default (1000)'**
  String get defaultMemoryShares;

  /// No description provided for @ballooningDevice.
  ///
  /// In en, this message translates to:
  /// **'Ballooning device'**
  String get ballooningDevice;

  /// No description provided for @allowKsm.
  ///
  /// In en, this message translates to:
  /// **'Allow KSM'**
  String get allowKsm;

  /// No description provided for @machine.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get machine;

  /// No description provided for @display.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get display;

  /// No description provided for @scsiController.
  ///
  /// In en, this message translates to:
  /// **'SCSI controller'**
  String get scsiController;

  /// No description provided for @cpuSockets.
  ///
  /// In en, this message translates to:
  /// **'CPU sockets'**
  String get cpuSockets;

  /// No description provided for @defaultValue.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get defaultValue;

  /// No description provided for @terminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get terminal;

  /// No description provided for @terminalConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get terminalConnecting;

  /// No description provided for @terminalReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting...'**
  String get terminalReconnecting;

  /// No description provided for @terminalDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Connection closed'**
  String get terminalDisconnected;

  /// No description provided for @terminalAuthenticationFailed.
  ///
  /// In en, this message translates to:
  /// **'Terminal authentication failed'**
  String get terminalAuthenticationFailed;

  /// No description provided for @terminalCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get terminalCopied;

  /// No description provided for @terminalPasted.
  ///
  /// In en, this message translates to:
  /// **'Pasted'**
  String get terminalPasted;

  /// No description provided for @reconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get reconnect;

  /// No description provided for @tasksAndLogs.
  ///
  /// In en, this message translates to:
  /// **'Tasks and logs'**
  String get tasksAndLogs;

  /// No description provided for @tasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tasks;

  /// No description provided for @logs.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logs;

  /// No description provided for @loadTasks.
  ///
  /// In en, this message translates to:
  /// **'Load tasks'**
  String get loadTasks;

  /// No description provided for @loadLogs.
  ///
  /// In en, this message translates to:
  /// **'Load logs'**
  String get loadLogs;

  /// No description provided for @loadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get loadMore;

  /// No description provided for @noTasks.
  ///
  /// In en, this message translates to:
  /// **'No tasks'**
  String get noTasks;

  /// No description provided for @failedOnly.
  ///
  /// In en, this message translates to:
  /// **'Failed only'**
  String get failedOnly;

  /// No description provided for @noLogs.
  ///
  /// In en, this message translates to:
  /// **'No logs'**
  String get noLogs;

  /// No description provided for @noData.
  ///
  /// In en, this message translates to:
  /// **'No data'**
  String get noData;

  /// No description provided for @noServers.
  ///
  /// In en, this message translates to:
  /// **'No servers yet'**
  String get noServers;

  /// No description provided for @emptyServersHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the add button in the bottom right to add a Proxmox server.'**
  String get emptyServersHint;

  /// No description provided for @serverName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get serverName;

  /// No description provided for @serverNameHint.
  ///
  /// In en, this message translates to:
  /// **'PVE Home'**
  String get serverNameHint;

  /// No description provided for @proxmoxAddress.
  ///
  /// In en, this message translates to:
  /// **'Proxmox address'**
  String get proxmoxAddress;

  /// No description provided for @username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @realm.
  ///
  /// In en, this message translates to:
  /// **'Realm'**
  String get realm;

  /// No description provided for @authMethod.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get authMethod;

  /// No description provided for @passwordLogin.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLogin;

  /// No description provided for @apiTokenLogin.
  ///
  /// In en, this message translates to:
  /// **'API token'**
  String get apiTokenLogin;

  /// No description provided for @apiTokenId.
  ///
  /// In en, this message translates to:
  /// **'Token ID'**
  String get apiTokenId;

  /// No description provided for @apiTokenSecret.
  ///
  /// In en, this message translates to:
  /// **'Token secret'**
  String get apiTokenSecret;

  /// No description provided for @allowSelfSignedCertificate.
  ///
  /// In en, this message translates to:
  /// **'Ignore TLS certificate errors'**
  String get allowSelfSignedCertificate;

  /// No description provided for @selfSignedCertificateWarning.
  ///
  /// In en, this message translates to:
  /// **'The first certificate you accept is pinned and any other one is refused until you confirm it. Enable it only for a PVE host you control.'**
  String get selfSignedCertificateWarning;

  /// No description provided for @twoFactorTitle.
  ///
  /// In en, this message translates to:
  /// **'Two-factor authentication required'**
  String get twoFactorTitle;

  /// No description provided for @twoFactorCode.
  ///
  /// In en, this message translates to:
  /// **'Verification code'**
  String get twoFactorCode;

  /// No description provided for @twoFactorCodeHint.
  ///
  /// In en, this message translates to:
  /// **'TOTP; use recovery:xxxx for a recovery code'**
  String get twoFactorCodeHint;

  /// No description provided for @enterTwoFactorCode.
  ///
  /// In en, this message translates to:
  /// **'Enter the verification code'**
  String get enterTwoFactorCode;

  /// No description provided for @enterProxmoxAddress.
  ///
  /// In en, this message translates to:
  /// **'Enter the Proxmox address'**
  String get enterProxmoxAddress;

  /// No description provided for @invalidAddress.
  ///
  /// In en, this message translates to:
  /// **'Invalid address'**
  String get invalidAddress;

  /// No description provided for @unsupportedScheme.
  ///
  /// In en, this message translates to:
  /// **'Only http or https is supported'**
  String get unsupportedScheme;

  /// No description provided for @enterUsername.
  ///
  /// In en, this message translates to:
  /// **'Enter username'**
  String get enterUsername;

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter password'**
  String get enterPassword;

  /// No description provided for @enterApiTokenId.
  ///
  /// In en, this message translates to:
  /// **'Enter the token ID'**
  String get enterApiTokenId;

  /// No description provided for @enterApiTokenSecret.
  ///
  /// In en, this message translates to:
  /// **'Enter the token secret'**
  String get enterApiTokenSecret;

  /// No description provided for @apiTokenWebConsoleUnsupported.
  ///
  /// In en, this message translates to:
  /// **'API tokens cannot authenticate the web VNC console. Use password login instead.'**
  String get apiTokenWebConsoleUnsupported;

  /// No description provided for @neverConnected.
  ///
  /// In en, this message translates to:
  /// **'Never connected'**
  String get neverConnected;

  /// No description provided for @lastLogin.
  ///
  /// In en, this message translates to:
  /// **'Last login: {time}'**
  String lastLogin(Object time);

  /// No description provided for @nodes.
  ///
  /// In en, this message translates to:
  /// **'Nodes'**
  String get nodes;

  /// No description provided for @guests.
  ///
  /// In en, this message translates to:
  /// **'VMs and containers'**
  String get guests;

  /// No description provided for @storage.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storage;

  /// No description provided for @storageOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get storageOverview;

  /// No description provided for @storageBackups.
  ///
  /// In en, this message translates to:
  /// **'Backups'**
  String get storageBackups;

  /// No description provided for @storageVmDisks.
  ///
  /// In en, this message translates to:
  /// **'VM disks'**
  String get storageVmDisks;

  /// No description provided for @storageCtVolumes.
  ///
  /// In en, this message translates to:
  /// **'CT volumes'**
  String get storageCtVolumes;

  /// No description provided for @storageIsoImages.
  ///
  /// In en, this message translates to:
  /// **'ISO images'**
  String get storageIsoImages;

  /// No description provided for @storageCtTemplates.
  ///
  /// In en, this message translates to:
  /// **'CT templates'**
  String get storageCtTemplates;

  /// No description provided for @storageSnippets.
  ///
  /// In en, this message translates to:
  /// **'Snippets'**
  String get storageSnippets;

  /// No description provided for @storageImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get storageImport;

  /// No description provided for @storagePermissions.
  ///
  /// In en, this message translates to:
  /// **'Permissions'**
  String get storagePermissions;

  /// No description provided for @storageStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get storageStatus;

  /// No description provided for @storagePath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get storagePath;

  /// No description provided for @storageBackendType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get storageBackendType;

  /// No description provided for @storageCapacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get storageCapacity;

  /// No description provided for @storageAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get storageAvailable;

  /// No description provided for @storageEnabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get storageEnabled;

  /// No description provided for @storageShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get storageShared;

  /// No description provided for @storageContent.
  ///
  /// In en, this message translates to:
  /// **'Content'**
  String get storageContent;

  /// No description provided for @storageVmid.
  ///
  /// In en, this message translates to:
  /// **'VM/CT ID'**
  String get storageVmid;

  /// No description provided for @storageNoContent.
  ///
  /// In en, this message translates to:
  /// **'No matching content in this storage.'**
  String get storageNoContent;

  /// No description provided for @storageSectionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This section is not supported yet.'**
  String get storageSectionUnsupported;

  /// No description provided for @nodesCount.
  ///
  /// In en, this message translates to:
  /// **'{count} nodes'**
  String nodesCount(int count);

  /// No description provided for @itemsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} items'**
  String itemsCount(int count);

  /// No description provided for @noNodes.
  ///
  /// In en, this message translates to:
  /// **'No nodes found.'**
  String get noNodes;

  /// No description provided for @noGuests.
  ///
  /// In en, this message translates to:
  /// **'No VMs or containers found.'**
  String get noGuests;

  /// No description provided for @noStorage.
  ///
  /// In en, this message translates to:
  /// **'No storage resources found.'**
  String get noStorage;

  /// No description provided for @noPermission.
  ///
  /// In en, this message translates to:
  /// **'No permission'**
  String get noPermission;

  /// No description provided for @nodeDetails.
  ///
  /// In en, this message translates to:
  /// **'Node details'**
  String get nodeDetails;

  /// No description provided for @systemInfo.
  ///
  /// In en, this message translates to:
  /// **'System information'**
  String get systemInfo;

  /// No description provided for @resourceUsage.
  ///
  /// In en, this message translates to:
  /// **'Resource usage'**
  String get resourceUsage;

  /// No description provided for @cpuUsage.
  ///
  /// In en, this message translates to:
  /// **'CPU usage'**
  String get cpuUsage;

  /// No description provided for @memoryHistory.
  ///
  /// In en, this message translates to:
  /// **'Memory usage rate'**
  String get memoryHistory;

  /// No description provided for @totalMemory.
  ///
  /// In en, this message translates to:
  /// **'(Total {value})'**
  String totalMemory(Object value);

  /// No description provided for @networkIo.
  ///
  /// In en, this message translates to:
  /// **'Network I/O'**
  String get networkIo;

  /// No description provided for @diskIo.
  ///
  /// In en, this message translates to:
  /// **'Disk I/O'**
  String get diskIo;

  /// No description provided for @processor.
  ///
  /// In en, this message translates to:
  /// **'Processor'**
  String get processor;

  /// No description provided for @cpuCores.
  ///
  /// In en, this message translates to:
  /// **'CPU cores'**
  String get cpuCores;

  /// No description provided for @cpuCoresValue.
  ///
  /// In en, this message translates to:
  /// **'{cores} cores {threads} threads {sockets} sockets'**
  String cpuCoresValue(int cores, int threads, int sockets);

  /// No description provided for @pveVersion.
  ///
  /// In en, this message translates to:
  /// **'PVE version'**
  String get pveVersion;

  /// No description provided for @kernelVersion.
  ///
  /// In en, this message translates to:
  /// **'Kernel version'**
  String get kernelVersion;

  /// No description provided for @uptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get uptime;

  /// No description provided for @loadAverage.
  ///
  /// In en, this message translates to:
  /// **'Load average'**
  String get loadAverage;

  /// No description provided for @temperature.
  ///
  /// In en, this message translates to:
  /// **'Temperature'**
  String get temperature;

  /// No description provided for @cpuFrequencyGhz.
  ///
  /// In en, this message translates to:
  /// **'CPU frequency (GHz)'**
  String get cpuFrequencyGhz;

  /// No description provided for @cpuTemperature.
  ///
  /// In en, this message translates to:
  /// **'CPU temperature'**
  String get cpuTemperature;

  /// No description provided for @cpuFrequencyValue.
  ///
  /// In en, this message translates to:
  /// **'{cores} cores | Avg: {ghz} GHz'**
  String cpuFrequencyValue(int cores, Object ghz);

  /// No description provided for @cpuFrequencyCurrentValue.
  ///
  /// In en, this message translates to:
  /// **'Avg: {ghz} GHz'**
  String cpuFrequencyCurrentValue(Object ghz);

  /// No description provided for @cpuPackageTemperature.
  ///
  /// In en, this message translates to:
  /// **'Package: {temperature}'**
  String cpuPackageTemperature(Object temperature);

  /// No description provided for @cpuCoreTemperature.
  ///
  /// In en, this message translates to:
  /// **'Cores: Avg {average} ({range})'**
  String cpuCoreTemperature(Object average, Object range);

  /// No description provided for @temperatureValue.
  ///
  /// In en, this message translates to:
  /// **'Temperature: {temperature}'**
  String temperatureValue(Object temperature);

  /// No description provided for @nvmeDiskLabel.
  ///
  /// In en, this message translates to:
  /// **'NVME{index}'**
  String nvmeDiskLabel(int index);

  /// No description provided for @sataDiskLabel.
  ///
  /// In en, this message translates to:
  /// **'SATA{index}'**
  String sataDiskLabel(int index);

  /// No description provided for @solidStateDiskLabel.
  ///
  /// In en, this message translates to:
  /// **'SSD{index}'**
  String solidStateDiskLabel(int index);

  /// No description provided for @memory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get memory;

  /// No description provided for @disk.
  ///
  /// In en, this message translates to:
  /// **'Disk'**
  String get disk;

  /// No description provided for @swap.
  ///
  /// In en, this message translates to:
  /// **'Swap'**
  String get swap;

  /// No description provided for @rootPartition.
  ///
  /// In en, this message translates to:
  /// **'Root partition'**
  String get rootPartition;

  /// No description provided for @capacity.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get capacity;

  /// No description provided for @powerActions.
  ///
  /// In en, this message translates to:
  /// **'Power actions'**
  String get powerActions;

  /// No description provided for @openTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get openTerminal;

  /// No description provided for @openRemoteTerminal.
  ///
  /// In en, this message translates to:
  /// **'Open remote terminal'**
  String get openRemoteTerminal;

  /// No description provided for @consoleTextSerial.
  ///
  /// In en, this message translates to:
  /// **'Text console (serial)'**
  String get consoleTextSerial;

  /// No description provided for @consoleScreenVnc.
  ///
  /// In en, this message translates to:
  /// **'Screen (display/VNC)'**
  String get consoleScreenVnc;

  /// No description provided for @vncTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} VNC'**
  String vncTitle(Object name);

  /// No description provided for @terminalTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} terminal'**
  String terminalTitle(Object name);

  /// No description provided for @openDisplayVnc.
  ///
  /// In en, this message translates to:
  /// **'Display (VNC)'**
  String get openDisplayVnc;

  /// No description provided for @hasDesktopPreference.
  ///
  /// In en, this message translates to:
  /// **'Has desktop'**
  String get hasDesktopPreference;

  /// No description provided for @hasDesktopPreferenceHint.
  ///
  /// In en, this message translates to:
  /// **'Make Display (VNC) the main button for this VM'**
  String get hasDesktopPreferenceHint;

  /// No description provided for @serialTerminalTitle.
  ///
  /// In en, this message translates to:
  /// **'{name} ({port})'**
  String serialTerminalTitle(Object name, Object port);

  /// No description provided for @fitSize.
  ///
  /// In en, this message translates to:
  /// **'Fit size'**
  String get fitSize;

  /// No description provided for @noSerialConsoleIntro.
  ///
  /// In en, this message translates to:
  /// **'No serial console. To use the terminal:'**
  String get noSerialConsoleIntro;

  /// No description provided for @noSerialConsoleStepHost.
  ///
  /// In en, this message translates to:
  /// **'On the Proxmox host run'**
  String get noSerialConsoleStepHost;

  /// No description provided for @noSerialConsoleStepGuest.
  ///
  /// In en, this message translates to:
  /// **'Fully power-cycle the VM, then inside the VM run'**
  String get noSerialConsoleStepGuest;

  /// No description provided for @copyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get copyCommand;

  /// No description provided for @commandCopied.
  ///
  /// In en, this message translates to:
  /// **'Command copied'**
  String get commandCopied;

  /// No description provided for @temperaturesTitle.
  ///
  /// In en, this message translates to:
  /// **'Temperatures'**
  String get temperaturesTitle;

  /// No description provided for @fansTitle.
  ///
  /// In en, this message translates to:
  /// **'Fans'**
  String get fansTitle;

  /// No description provided for @networkTitle.
  ///
  /// In en, this message translates to:
  /// **'Network'**
  String get networkTitle;

  /// No description provided for @hwCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get hwCpu;

  /// No description provided for @hwHottestCore.
  ///
  /// In en, this message translates to:
  /// **'Hottest core'**
  String get hwHottestCore;

  /// No description provided for @hwAllCores.
  ///
  /// In en, this message translates to:
  /// **'All cores'**
  String get hwAllCores;

  /// No description provided for @hwBoard.
  ///
  /// In en, this message translates to:
  /// **'Board'**
  String get hwBoard;

  /// No description provided for @hwNvme.
  ///
  /// In en, this message translates to:
  /// **'NVMe'**
  String get hwNvme;

  /// No description provided for @hwOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get hwOther;

  /// No description provided for @hwNoLink.
  ///
  /// In en, this message translates to:
  /// **'no link'**
  String get hwNoLink;

  /// No description provided for @hwFullDuplex.
  ///
  /// In en, this message translates to:
  /// **'full duplex'**
  String get hwFullDuplex;

  /// No description provided for @hwHalfDuplex.
  ///
  /// In en, this message translates to:
  /// **'half duplex'**
  String get hwHalfDuplex;

  /// No description provided for @hardwareUnavailable.
  ///
  /// In en, this message translates to:
  /// **'CPU temperatures, fans and link speed need shell access (root@pam). Disk temperatures are from SMART.'**
  String get hardwareUnavailable;

  /// No description provided for @hardwareFailed.
  ///
  /// In en, this message translates to:
  /// **'Sensor read failed: {reason}'**
  String hardwareFailed(String reason);

  /// No description provided for @fanFault.
  ///
  /// In en, this message translates to:
  /// **'{name}: not spinning (fault)'**
  String fanFault(String name);

  /// No description provided for @hardwareProbeSetting.
  ///
  /// In en, this message translates to:
  /// **'Read hardware sensors via node shell'**
  String get hardwareProbeSetting;

  /// No description provided for @hardwareProbeSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Opens one read-only shell session per node visit (appears in the Proxmox task log)'**
  String get hardwareProbeSettingSubtitle;

  /// No description provided for @nodePowerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Run {action} on node {node}?'**
  String nodePowerConfirm(Object node, Object action);

  /// No description provided for @powerRequestSent.
  ///
  /// In en, this message translates to:
  /// **'{action} request sent'**
  String powerRequestSent(Object action);

  /// No description provided for @start.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// No description provided for @shutdown.
  ///
  /// In en, this message translates to:
  /// **'Shutdown'**
  String get shutdown;

  /// No description provided for @reboot.
  ///
  /// In en, this message translates to:
  /// **'Reboot'**
  String get reboot;

  /// No description provided for @stop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get stop;

  /// No description provided for @rebootNode.
  ///
  /// In en, this message translates to:
  /// **'Reboot node'**
  String get rebootNode;

  /// No description provided for @shutdownNode.
  ///
  /// In en, this message translates to:
  /// **'Shutdown node'**
  String get shutdownNode;

  /// No description provided for @online.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get online;

  /// No description provided for @running.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get running;

  /// No description provided for @stopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get stopped;

  /// No description provided for @node.
  ///
  /// In en, this message translates to:
  /// **'Node'**
  String get node;

  /// No description provided for @storageType.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get storageType;

  /// No description provided for @timeframeHour.
  ///
  /// In en, this message translates to:
  /// **'1 hour'**
  String get timeframeHour;

  /// No description provided for @timeframeDay.
  ///
  /// In en, this message translates to:
  /// **'1 day'**
  String get timeframeDay;

  /// No description provided for @timeframeWeek.
  ///
  /// In en, this message translates to:
  /// **'1 week'**
  String get timeframeWeek;

  /// No description provided for @timeframeMonth.
  ///
  /// In en, this message translates to:
  /// **'1 month'**
  String get timeframeMonth;

  /// No description provided for @timeframeYear.
  ///
  /// In en, this message translates to:
  /// **'1 year'**
  String get timeframeYear;

  /// No description provided for @runningGuests.
  ///
  /// In en, this message translates to:
  /// **'Running guests'**
  String get runningGuests;

  /// No description provided for @nativeConsoleMissing.
  ///
  /// In en, this message translates to:
  /// **'The native remote console module is not loaded. Stop the app and run it again, or install the latest APK; hot restart cannot load new Android native code.'**
  String get nativeConsoleMissing;

  /// No description provided for @consoleOpenFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to open remote console.'**
  String get consoleOpenFailed;

  /// No description provided for @consoleFallbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Console'**
  String get consoleFallbackTitle;

  /// No description provided for @consoleInvalidArguments.
  ///
  /// In en, this message translates to:
  /// **'Console arguments are incomplete.'**
  String get consoleInvalidArguments;

  /// No description provided for @consoleLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Console failed to load: {description}'**
  String consoleLoadFailed(Object description);

  /// No description provided for @unknownError.
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get unknownError;

  /// No description provided for @consoleCertificateError.
  ///
  /// In en, this message translates to:
  /// **'Console certificate verification failed. Trust the PVE certificate, or enable ignoring certificate errors in the server settings.'**
  String get consoleCertificateError;

  /// No description provided for @consoleErrorHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the title bar to return, or use the system back button.'**
  String get consoleErrorHint;

  /// No description provided for @platformConsoleUnsupported.
  ///
  /// In en, this message translates to:
  /// **'The built-in remote console is not supported on this platform yet.'**
  String get platformConsoleUnsupported;

  /// No description provided for @socketError.
  ///
  /// In en, this message translates to:
  /// **'Cannot connect to the Proxmox host. Check the address and network.'**
  String get socketError;

  /// No description provided for @handshakeError.
  ///
  /// In en, this message translates to:
  /// **'TLS certificate verification failed. Enable the self-signed certificate option and retry.'**
  String get handshakeError;

  /// No description provided for @timeoutError.
  ///
  /// In en, this message translates to:
  /// **'Request timed out. Check whether the Proxmox API is reachable.'**
  String get timeoutError;

  /// No description provided for @formatError.
  ///
  /// In en, this message translates to:
  /// **'The response is not valid JSON. Check that the address points to the Proxmox API.'**
  String get formatError;

  /// No description provided for @httpError.
  ///
  /// In en, this message translates to:
  /// **'The server sent a malformed HTTP response. Check that the address points to the Proxmox API.'**
  String get httpError;

  /// No description provided for @webSocketError.
  ///
  /// In en, this message translates to:
  /// **'The console connection was interrupted. Close the console and open it again.'**
  String get webSocketError;

  /// No description provided for @tlsError.
  ///
  /// In en, this message translates to:
  /// **'A secure connection could not be established. Check the certificate settings and retry.'**
  String get tlsError;

  /// No description provided for @responseTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The server response is too large to load (over 32 MiB).'**
  String get responseTooLarge;

  /// No description provided for @sessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Session expired. Log in again.'**
  String get sessionExpired;

  /// No description provided for @guestConsoleOnly.
  ///
  /// In en, this message translates to:
  /// **'Console can only be opened for VMs or CTs.'**
  String get guestConsoleOnly;

  /// No description provided for @unsupportedResourceType.
  ///
  /// In en, this message translates to:
  /// **'Unsupported resource type.'**
  String get unsupportedResourceType;

  /// No description provided for @loginResponseInvalid.
  ///
  /// In en, this message translates to:
  /// **'Unexpected login response. Check that the address points to the Proxmox API.'**
  String get loginResponseInvalid;

  /// No description provided for @loginTicketMissing.
  ///
  /// In en, this message translates to:
  /// **'Login response is missing a ticket. Check the account or permissions.'**
  String get loginTicketMissing;

  /// No description provided for @twoFactorRequired.
  ///
  /// In en, this message translates to:
  /// **'This account requires two-factor authentication.'**
  String get twoFactorRequired;

  /// No description provided for @nodeStatusInvalid.
  ///
  /// In en, this message translates to:
  /// **'Unexpected node status response.'**
  String get nodeStatusInvalid;

  /// No description provided for @terminalSessionInvalid.
  ///
  /// In en, this message translates to:
  /// **'Unexpected terminal session response.'**
  String get terminalSessionInvalid;

  /// No description provided for @guestActionOnly.
  ///
  /// In en, this message translates to:
  /// **'This action can only be run on a VM or CT.'**
  String get guestActionOnly;

  /// No description provided for @apiFormatInvalid.
  ///
  /// In en, this message translates to:
  /// **'Unexpected API response format: HTTP {statusCode}'**
  String apiFormatInvalid(int statusCode);

  /// No description provided for @requestFailed.
  ///
  /// In en, this message translates to:
  /// **'Request failed: HTTP {statusCode}'**
  String requestFailed(int statusCode);

  /// No description provided for @redirectResponse.
  ///
  /// In en, this message translates to:
  /// **'The Proxmox API returned a redirect: HTTP {statusCode}{location}.\nUse an address like https://host:8006 instead of a web page or redirecting reverse proxy.'**
  String redirectResponse(int statusCode, Object location);

  /// No description provided for @nonJsonResponse.
  ///
  /// In en, this message translates to:
  /// **'The response is not valid JSON.\nRequest: {uri}\nStatus: HTTP {statusCode}\nType: {contentType}\nPreview: {preview}\n{hints}'**
  String nonJsonResponse(
    Object uri,
    int statusCode,
    Object contentType,
    Object preview,
    Object hints,
  );

  /// No description provided for @nonJsonHintApiAddress.
  ///
  /// In en, this message translates to:
  /// **'Use the Proxmox API address, for example https://192.168.1.10:8006'**
  String get nonJsonHintApiAddress;

  /// No description provided for @nonJsonHintHtml.
  ///
  /// In en, this message translates to:
  /// **'If the response preview starts with <!doctype html> or <html, the address points to a web page or reverse proxy page'**
  String get nonJsonHintHtml;

  /// No description provided for @nonJsonHintWeb.
  ///
  /// In en, this message translates to:
  /// **'If you are running Flutter Web, switch to Android or Windows'**
  String get nonJsonHintWeb;

  /// No description provided for @emptyResponsePreview.
  ///
  /// In en, this message translates to:
  /// **'<empty>'**
  String get emptyResponsePreview;

  /// No description provided for @durationDaysHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{days}d {hours}h {minutes}m'**
  String durationDaysHoursMinutes(int days, int hours, int minutes);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In en, this message translates to:
  /// **'{hours}h {minutes}m'**
  String durationHoursMinutes(int hours, int minutes);

  /// No description provided for @durationMinutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m'**
  String durationMinutes(int minutes);

  /// No description provided for @alertsSection.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsSection;

  /// No description provided for @settingsGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get settingsGeneral;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsSecurity.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get settingsSecurity;

  /// No description provided for @settingsData.
  ///
  /// In en, this message translates to:
  /// **'Data'**
  String get settingsData;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @alertCpuWarn.
  ///
  /// In en, this message translates to:
  /// **'CPU warning temperature'**
  String get alertCpuWarn;

  /// No description provided for @alertBoardWarn.
  ///
  /// In en, this message translates to:
  /// **'Board / other sensor warning'**
  String get alertBoardWarn;

  /// No description provided for @alertTempValue.
  ///
  /// In en, this message translates to:
  /// **'{value} °C'**
  String alertTempValue(int value);

  /// No description provided for @alertThresholdDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Warning temperature (°C)'**
  String get alertThresholdDialogTitle;

  /// No description provided for @alertThresholdRange.
  ///
  /// In en, this message translates to:
  /// **'Enter a value from {min} to {max}'**
  String alertThresholdRange(int min, int max);

  /// No description provided for @alertFanStall.
  ///
  /// In en, this message translates to:
  /// **'Fan stall alert'**
  String get alertFanStall;

  /// No description provided for @alertFanStallSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Warn when a fan reads 0 RPM while the CPU is warm, or after it was spinning'**
  String get alertFanStallSubtitle;

  /// No description provided for @backgroundChecks.
  ///
  /// In en, this message translates to:
  /// **'Background checks'**
  String get backgroundChecks;

  /// No description provided for @backgroundChecksSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Checks node hardware periodically while the app is closed. Each check opens one shell session per node, which shows in the Proxmox task log.'**
  String get backgroundChecksSubtitle;

  /// No description provided for @backgroundCheckInterval.
  ///
  /// In en, this message translates to:
  /// **'Check every'**
  String get backgroundCheckInterval;

  /// No description provided for @minutesInterval.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesInterval(int minutes);

  /// No description provided for @notificationsDenied.
  ///
  /// In en, this message translates to:
  /// **'Notification permission was denied, so background checks stay off.'**
  String get notificationsDenied;

  /// No description provided for @alertCpuHot.
  ///
  /// In en, this message translates to:
  /// **'CPU at {value} °C (warning at {limit} °C)'**
  String alertCpuHot(String value, int limit);

  /// No description provided for @alertBoardHot.
  ///
  /// In en, this message translates to:
  /// **'{sensor} at {value} °C (warning at {limit} °C)'**
  String alertBoardHot(Object sensor, String value, int limit);

  /// No description provided for @alertFanStalled.
  ///
  /// In en, this message translates to:
  /// **'Fan stalled: {fan} reads 0 RPM'**
  String alertFanStalled(Object fan);

  /// No description provided for @alertBadgeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Hardware warning'**
  String get alertBadgeTooltip;

  /// No description provided for @alertNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Hardware alert: {node}'**
  String alertNotificationTitle(Object node);

  /// No description provided for @alertChannelName.
  ///
  /// In en, this message translates to:
  /// **'Hardware alerts'**
  String get alertChannelName;

  /// No description provided for @alertChannelDescription.
  ///
  /// In en, this message translates to:
  /// **'Overheating and fan stall warnings from background checks'**
  String get alertChannelDescription;

  /// No description provided for @snapshots.
  ///
  /// In en, this message translates to:
  /// **'Snapshots'**
  String get snapshots;

  /// No description provided for @snapshotsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No snapshots yet'**
  String get snapshotsEmpty;

  /// No description provided for @snapshotYouAreHere.
  ///
  /// In en, this message translates to:
  /// **'You are here'**
  String get snapshotYouAreHere;

  /// No description provided for @snapshotParent.
  ///
  /// In en, this message translates to:
  /// **'Parent: {parent}'**
  String snapshotParent(Object parent);

  /// No description provided for @snapshotIncludesRam.
  ///
  /// In en, this message translates to:
  /// **'Includes RAM'**
  String get snapshotIncludesRam;

  /// No description provided for @createSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Create snapshot'**
  String get createSnapshot;

  /// No description provided for @snapshotName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get snapshotName;

  /// No description provided for @snapshotNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Start with a letter, then 1 to 39 letters, digits, _ or -'**
  String get snapshotNameInvalid;

  /// No description provided for @snapshotDescription.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get snapshotDescription;

  /// No description provided for @snapshotIncludeRam.
  ///
  /// In en, this message translates to:
  /// **'Include RAM'**
  String get snapshotIncludeRam;

  /// No description provided for @snapshotRollback.
  ///
  /// In en, this message translates to:
  /// **'Roll back'**
  String get snapshotRollback;

  /// No description provided for @snapshotRollbackTitle.
  ///
  /// In en, this message translates to:
  /// **'Roll back to {name}?'**
  String snapshotRollbackTitle(Object name);

  /// No description provided for @snapshotRollbackWarning.
  ///
  /// In en, this message translates to:
  /// **'The current state of this guest will be lost and replaced by the snapshot. This cannot be undone.'**
  String get snapshotRollbackWarning;

  /// No description provided for @snapshotTypeToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type {name} to confirm'**
  String snapshotTypeToConfirm(Object name);

  /// No description provided for @snapshotDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete snapshot {name}?'**
  String snapshotDeleteTitle(Object name);

  /// No description provided for @snapshotDeleteWarning.
  ///
  /// In en, this message translates to:
  /// **'The snapshot will be removed permanently.'**
  String get snapshotDeleteWarning;

  /// No description provided for @snapshotTaskRunning.
  ///
  /// In en, this message translates to:
  /// **'Working on the server...'**
  String get snapshotTaskRunning;

  /// No description provided for @snapshotTaskDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get snapshotTaskDone;

  /// No description provided for @snapshotTaskFailed.
  ///
  /// In en, this message translates to:
  /// **'The task failed: {reason}'**
  String snapshotTaskFailed(Object reason);

  /// No description provided for @snapshotTaskTimeout.
  ///
  /// In en, this message translates to:
  /// **'Still running on the server. Refresh to check the result.'**
  String get snapshotTaskTimeout;

  /// No description provided for @snapshotNoPermission.
  ///
  /// In en, this message translates to:
  /// **'You do not have permission for snapshots on this guest.'**
  String get snapshotNoPermission;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask for the device PIN, pattern, password or biometrics when opening the app. Stays on this device.'**
  String get appLockSubtitle;

  /// No description provided for @appLockTimeout.
  ///
  /// In en, this message translates to:
  /// **'Lock after'**
  String get appLockTimeout;

  /// No description provided for @appLockImmediately.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get appLockImmediately;

  /// No description provided for @appLockOneMinute.
  ///
  /// In en, this message translates to:
  /// **'1 minute in background'**
  String get appLockOneMinute;

  /// No description provided for @appLockFiveMinutes.
  ///
  /// In en, this message translates to:
  /// **'5 minutes in background'**
  String get appLockFiveMinutes;

  /// No description provided for @appLockUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Set up a screen lock (PIN, pattern, password or biometrics) in Android settings to use app lock.'**
  String get appLockUnavailable;

  /// No description provided for @appLockReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock PVE Manager'**
  String get appLockReason;

  /// No description provided for @appLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'PVE Manager is locked'**
  String get appLockedTitle;

  /// No description provided for @appLockFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication did not succeed.'**
  String get appLockFailed;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @hideInRecents.
  ///
  /// In en, this message translates to:
  /// **'Hide content in recent apps'**
  String get hideInRecents;

  /// No description provided for @hideInRecentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blanks the app preview in the recent apps list and blocks screenshots.'**
  String get hideInRecentsSubtitle;

  /// No description provided for @terminalThemeSetting.
  ///
  /// In en, this message translates to:
  /// **'Terminal theme'**
  String get terminalThemeSetting;

  /// No description provided for @terminalThemeBlack.
  ///
  /// In en, this message translates to:
  /// **'Terminal (black)'**
  String get terminalThemeBlack;

  /// No description provided for @terminalThemeUbuntu.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu (aubergine)'**
  String get terminalThemeUbuntu;

  /// No description provided for @terminalThemeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get terminalThemeDark;

  /// No description provided for @terminalThemeApp.
  ///
  /// In en, this message translates to:
  /// **'App theme'**
  String get terminalThemeApp;

  /// No description provided for @brightBoldSetting.
  ///
  /// In en, this message translates to:
  /// **'Bright bold colours'**
  String get brightBoldSetting;

  /// No description provided for @brightBoldSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Draw bold text in the bright variant of the 8 basic colours, like xterm and most SSH clients.'**
  String get brightBoldSettingSubtitle;

  /// No description provided for @bellVibrateSetting.
  ///
  /// In en, this message translates to:
  /// **'Vibrate on bell'**
  String get bellVibrateSetting;

  /// No description provided for @bellVibrateSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Vibrate when a program rings the terminal bell. The screen always flashes briefly.'**
  String get bellVibrateSettingSubtitle;

  /// No description provided for @extraKeysBarSetting.
  ///
  /// In en, this message translates to:
  /// **'Extra keys bar'**
  String get extraKeysBarSetting;

  /// No description provided for @extraKeysBarSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Always shows the Esc/Ctrl/arrow rows like Termux. Auto shows them only while the on-screen keyboard is up.'**
  String get extraKeysBarSubtitle;

  /// No description provided for @extraKeysBarAuto.
  ///
  /// In en, this message translates to:
  /// **'Auto'**
  String get extraKeysBarAuto;

  /// No description provided for @extraKeysBarAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get extraKeysBarAlways;

  /// No description provided for @extraKeysBarNever.
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get extraKeysBarNever;

  /// No description provided for @ubuntuPromptSetting.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu-style prompt'**
  String get ubuntuPromptSetting;

  /// No description provided for @ubuntuPromptSettingSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Green user@host prompt and coloured ls/grep in node, container and VM serial shells, set when the first shell prompt appears. For the session only; nothing is changed on the server. Serial consoles also get the window size.'**
  String get ubuntuPromptSettingSubtitle;

  /// No description provided for @terminalFontSetting.
  ///
  /// In en, this message translates to:
  /// **'Font'**
  String get terminalFontSetting;

  /// No description provided for @terminalFontSystem.
  ///
  /// In en, this message translates to:
  /// **'System monospace'**
  String get terminalFontSystem;

  /// No description provided for @terminalFontSizeSetting.
  ///
  /// In en, this message translates to:
  /// **'Font size'**
  String get terminalFontSizeSetting;

  /// No description provided for @terminalFontSizeValue.
  ///
  /// In en, this message translates to:
  /// **'{size} pt'**
  String terminalFontSizeValue(String size);

  /// No description provided for @terminalFontSizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'8 to 28. You can also pinch the terminal to zoom.'**
  String get terminalFontSizeSubtitle;

  /// No description provided for @terminalFontPreview.
  ///
  /// In en, this message translates to:
  /// **'user@host:~\$ ls -la'**
  String get terminalFontPreview;

  /// No description provided for @displaySizeSetting.
  ///
  /// In en, this message translates to:
  /// **'Display size'**
  String get displaySizeSetting;

  /// No description provided for @displaySizeValue.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String displaySizeValue(String percent);

  /// No description provided for @displaySizeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Scales the whole app. The terminal font has its own size.'**
  String get displaySizeSubtitle;

  /// No description provided for @accentSetting.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get accentSetting;

  /// No description provided for @accentCrimson.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get accentCrimson;

  /// No description provided for @accentCyan.
  ///
  /// In en, this message translates to:
  /// **'Cyan'**
  String get accentCyan;

  /// No description provided for @accentPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get accentPurple;

  /// No description provided for @accentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// No description provided for @accentDynamic.
  ///
  /// In en, this message translates to:
  /// **'Dynamic (Material You)'**
  String get accentDynamic;

  /// No description provided for @terminalScrollbackSetting.
  ///
  /// In en, this message translates to:
  /// **'Scrollback'**
  String get terminalScrollbackSetting;

  /// No description provided for @terminalScrollbackSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Lines kept for scrolling back. Less uses less memory. Applies to the next terminal you open.'**
  String get terminalScrollbackSubtitle;

  /// No description provided for @backupNow.
  ///
  /// In en, this message translates to:
  /// **'Backup now'**
  String get backupNow;

  /// No description provided for @backupStorage.
  ///
  /// In en, this message translates to:
  /// **'Backup storage'**
  String get backupStorage;

  /// No description provided for @backupMode.
  ///
  /// In en, this message translates to:
  /// **'Mode'**
  String get backupMode;

  /// No description provided for @backupModeSnapshot.
  ///
  /// In en, this message translates to:
  /// **'Snapshot'**
  String get backupModeSnapshot;

  /// No description provided for @backupModeSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get backupModeSuspend;

  /// No description provided for @backupModeStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get backupModeStop;

  /// No description provided for @backupCompression.
  ///
  /// In en, this message translates to:
  /// **'Compression'**
  String get backupCompression;

  /// No description provided for @backupCompressNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get backupCompressNone;

  /// No description provided for @backupStart.
  ///
  /// In en, this message translates to:
  /// **'Start backup'**
  String get backupStart;

  /// No description provided for @backupNoStorage.
  ///
  /// In en, this message translates to:
  /// **'No storage on this node accepts backups.'**
  String get backupNoStorage;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreBackup;

  /// No description provided for @restoreSelectBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get restoreSelectBackup;

  /// No description provided for @restoreNoBackups.
  ///
  /// In en, this message translates to:
  /// **'No backups of this guest on this storage.'**
  String get restoreNoBackups;

  /// No description provided for @restoreWarning.
  ///
  /// In en, this message translates to:
  /// **'Restoring overwrites guest {vmid} with the backup. Current data is lost.'**
  String restoreWarning(Object vmid);

  /// No description provided for @restoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreAction;

  /// No description provided for @typeVmidToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Type {vmid} to confirm'**
  String typeVmidToConfirm(Object vmid);

  /// No description provided for @guestSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get guestSuspend;

  /// No description provided for @guestResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get guestResume;

  /// No description provided for @guestReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get guestReset;

  /// No description provided for @guestActionConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'{action} {name}?'**
  String guestActionConfirmTitle(Object action, Object name);

  /// No description provided for @guestActionConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The guest is affected immediately and unsaved data may be lost.'**
  String get guestActionConfirmBody;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get moreActions;

  /// No description provided for @deleteGuest.
  ///
  /// In en, this message translates to:
  /// **'Delete guest'**
  String get deleteGuest;

  /// No description provided for @deleteGuestTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String deleteGuestTitle(Object name);

  /// No description provided for @deleteGuestWarning.
  ///
  /// In en, this message translates to:
  /// **'The guest and all its disks are removed permanently. This cannot be undone.'**
  String get deleteGuestWarning;

  /// No description provided for @deleteGuestPurge.
  ///
  /// In en, this message translates to:
  /// **'Purge from job configurations'**
  String get deleteGuestPurge;

  /// No description provided for @deleteGuestDestroyUnreferenced.
  ///
  /// In en, this message translates to:
  /// **'Destroy unreferenced disks owned by guest'**
  String get deleteGuestDestroyUnreferenced;

  /// No description provided for @taskLog.
  ///
  /// In en, this message translates to:
  /// **'Task log'**
  String get taskLog;

  /// No description provided for @taskStop.
  ///
  /// In en, this message translates to:
  /// **'Stop task'**
  String get taskStop;

  /// No description provided for @taskStopConfirm.
  ///
  /// In en, this message translates to:
  /// **'Stop this task?'**
  String get taskStopConfirm;

  /// No description provided for @taskStopRequested.
  ///
  /// In en, this message translates to:
  /// **'Stop requested'**
  String get taskStopRequested;

  /// No description provided for @taskLogEmpty.
  ///
  /// In en, this message translates to:
  /// **'The log is empty.'**
  String get taskLogEmpty;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @filterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get filterAll;

  /// No description provided for @filter.
  ///
  /// In en, this message translates to:
  /// **'Filter'**
  String get filter;

  /// No description provided for @filtered.
  ///
  /// In en, this message translates to:
  /// **'Filtered'**
  String get filtered;

  /// No description provided for @clearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearFilters;

  /// No description provided for @sortVmid.
  ///
  /// In en, this message translates to:
  /// **'VMID'**
  String get sortVmid;

  /// No description provided for @statusLabel.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusLabel;

  /// No description provided for @poolLabel.
  ///
  /// In en, this message translates to:
  /// **'Pool'**
  String get poolLabel;

  /// No description provided for @noMatches.
  ///
  /// In en, this message translates to:
  /// **'Nothing matches the filter.'**
  String get noMatches;

  /// No description provided for @snapshotEditDescription.
  ///
  /// In en, this message translates to:
  /// **'Edit description'**
  String get snapshotEditDescription;

  /// No description provided for @snapshotDescriptionSaved.
  ///
  /// In en, this message translates to:
  /// **'Description saved'**
  String get snapshotDescriptionSaved;

  /// No description provided for @diskActions.
  ///
  /// In en, this message translates to:
  /// **'Disk actions'**
  String get diskActions;

  /// No description provided for @diskResize.
  ///
  /// In en, this message translates to:
  /// **'Resize disk'**
  String get diskResize;

  /// No description provided for @diskResizeSize.
  ///
  /// In en, this message translates to:
  /// **'Size, for example +10G or 32G'**
  String get diskResizeSize;

  /// No description provided for @diskResizeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a size such as +10G.'**
  String get diskResizeInvalid;

  /// No description provided for @diskMove.
  ///
  /// In en, this message translates to:
  /// **'Move disk'**
  String get diskMove;

  /// No description provided for @diskMoveTarget.
  ///
  /// In en, this message translates to:
  /// **'Target storage'**
  String get diskMoveTarget;

  /// No description provided for @diskMoveDeleteSource.
  ///
  /// In en, this message translates to:
  /// **'Delete the source after moving'**
  String get diskMoveDeleteSource;

  /// No description provided for @diskMoveNoStorage.
  ///
  /// In en, this message translates to:
  /// **'No storage available for this disk.'**
  String get diskMoveNoStorage;

  /// No description provided for @isoMount.
  ///
  /// In en, this message translates to:
  /// **'Mount ISO'**
  String get isoMount;

  /// No description provided for @isoEject.
  ///
  /// In en, this message translates to:
  /// **'Eject ISO'**
  String get isoEject;

  /// No description provided for @isoSelect.
  ///
  /// In en, this message translates to:
  /// **'ISO image'**
  String get isoSelect;

  /// No description provided for @isoNone.
  ///
  /// In en, this message translates to:
  /// **'No ISO images found.'**
  String get isoNone;

  /// No description provided for @isoEjectConfirm.
  ///
  /// In en, this message translates to:
  /// **'Eject the medium from {slot}?'**
  String isoEjectConfirm(Object slot);

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @serverDeleted.
  ///
  /// In en, this message translates to:
  /// **'Deleted {name}'**
  String serverDeleted(Object name);

  /// No description provided for @duplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get duplicate;

  /// No description provided for @duplicateServerName.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String duplicateServerName(Object name);

  /// No description provided for @guestStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting...'**
  String get guestStarting;

  /// No description provided for @guestShuttingDown.
  ///
  /// In en, this message translates to:
  /// **'Shutting down...'**
  String get guestShuttingDown;

  /// No description provided for @guestRebooting.
  ///
  /// In en, this message translates to:
  /// **'Rebooting...'**
  String get guestRebooting;

  /// No description provided for @guestStopping.
  ///
  /// In en, this message translates to:
  /// **'Stopping...'**
  String get guestStopping;

  /// No description provided for @guestSuspending.
  ///
  /// In en, this message translates to:
  /// **'Suspending...'**
  String get guestSuspending;

  /// No description provided for @guestResuming.
  ///
  /// In en, this message translates to:
  /// **'Resuming...'**
  String get guestResuming;

  /// No description provided for @guestResetting.
  ///
  /// In en, this message translates to:
  /// **'Resetting...'**
  String get guestResetting;

  /// No description provided for @guestStatusSettled.
  ///
  /// In en, this message translates to:
  /// **'{name} is now {status}'**
  String guestStatusSettled(Object name, Object status);

  /// No description provided for @guestActionTimedOut.
  ///
  /// In en, this message translates to:
  /// **'{name} is taking longer than expected. Pull to refresh later.'**
  String guestActionTimedOut(Object name);

  /// No description provided for @staleDataBanner.
  ///
  /// In en, this message translates to:
  /// **'Last updated {ago} - offline. Tap to retry.'**
  String staleDataBanner(Object ago);

  /// No description provided for @staleDataBannerUnknown.
  ///
  /// In en, this message translates to:
  /// **'Offline - showing saved data. Tap to retry.'**
  String get staleDataBannerUnknown;

  /// No description provided for @agoJustNow.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get agoJustNow;

  /// No description provided for @agoMinutes.
  ///
  /// In en, this message translates to:
  /// **'{count} min ago'**
  String agoMinutes(Object count);

  /// No description provided for @agoHours.
  ///
  /// In en, this message translates to:
  /// **'{count} h ago'**
  String agoHours(Object count);

  /// No description provided for @agoDays.
  ///
  /// In en, this message translates to:
  /// **'{count} d ago'**
  String agoDays(Object count);

  /// No description provided for @alertActionOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get alertActionOpen;

  /// No description provided for @alertActionMute.
  ///
  /// In en, this message translates to:
  /// **'Mute 1 h'**
  String get alertActionMute;

  /// No description provided for @holdToConfirm.
  ///
  /// In en, this message translates to:
  /// **'Hold to {action}'**
  String holdToConfirm(Object action);

  /// No description provided for @holdToConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Press and hold the button to confirm.'**
  String get holdToConfirmHint;

  /// No description provided for @taskFollow.
  ///
  /// In en, this message translates to:
  /// **'Follow'**
  String get taskFollow;

  /// No description provided for @taskFollowPause.
  ///
  /// In en, this message translates to:
  /// **'Pause following'**
  String get taskFollowPause;

  /// No description provided for @taskMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get taskMoreActions;

  /// No description provided for @taskCopyLog.
  ///
  /// In en, this message translates to:
  /// **'Copy log'**
  String get taskCopyLog;

  /// No description provided for @taskShareLog.
  ///
  /// In en, this message translates to:
  /// **'Share log'**
  String get taskShareLog;

  /// No description provided for @taskLogCopied.
  ///
  /// In en, this message translates to:
  /// **'Log copied'**
  String get taskLogCopied;

  /// No description provided for @valueCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get valueCopied;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// No description provided for @sortCpu.
  ///
  /// In en, this message translates to:
  /// **'CPU'**
  String get sortCpu;

  /// No description provided for @sortMemory.
  ///
  /// In en, this message translates to:
  /// **'Memory'**
  String get sortMemory;

  /// No description provided for @sortUptime.
  ///
  /// In en, this message translates to:
  /// **'Uptime'**
  String get sortUptime;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @recoveryCode.
  ///
  /// In en, this message translates to:
  /// **'Recovery code'**
  String get recoveryCode;

  /// No description provided for @useRecoveryCode.
  ///
  /// In en, this message translates to:
  /// **'Use recovery code'**
  String get useRecoveryCode;

  /// No description provided for @useAuthenticatorCode.
  ///
  /// In en, this message translates to:
  /// **'Use authenticator code'**
  String get useAuthenticatorCode;

  /// No description provided for @duplicateServerTitle.
  ///
  /// In en, this message translates to:
  /// **'Server already added'**
  String get duplicateServerTitle;

  /// No description provided for @duplicateServerBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" uses the same address and user. Edit it instead?'**
  String duplicateServerBody(String name);

  /// No description provided for @addAnyway.
  ///
  /// In en, this message translates to:
  /// **'Add anyway'**
  String get addAnyway;

  /// No description provided for @editExisting.
  ///
  /// In en, this message translates to:
  /// **'Edit existing'**
  String get editExisting;

  /// No description provided for @trustCertificateTitle.
  ///
  /// In en, this message translates to:
  /// **'Trust this certificate?'**
  String get trustCertificateTitle;

  /// No description provided for @trustCertificateBody.
  ///
  /// In en, this message translates to:
  /// **'{host} presented a certificate that is not signed by a trusted authority. Compare the fingerprint with your server before you continue.'**
  String trustCertificateBody(String host);

  /// No description provided for @certificateChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Certificate changed'**
  String get certificateChangedTitle;

  /// No description provided for @certificateChangedBody.
  ///
  /// In en, this message translates to:
  /// **'The certificate of {host} is not the one you trusted before. The server may have renewed it, or someone may be intercepting the connection.'**
  String certificateChangedBody(String host);

  /// No description provided for @certificateFingerprint.
  ///
  /// In en, this message translates to:
  /// **'SHA-256 fingerprint'**
  String get certificateFingerprint;

  /// No description provided for @certificatePinned.
  ///
  /// In en, this message translates to:
  /// **'Trusted before'**
  String get certificatePinned;

  /// No description provided for @certificatePresented.
  ///
  /// In en, this message translates to:
  /// **'Presented now'**
  String get certificatePresented;

  /// No description provided for @trustCertificate.
  ///
  /// In en, this message translates to:
  /// **'Trust'**
  String get trustCertificate;

  /// No description provided for @plainHttpPasswordWarning.
  ///
  /// In en, this message translates to:
  /// **'This server uses http://, so its password is sent unencrypted. Use https:// if you can.'**
  String get plainHttpPasswordWarning;

  /// No description provided for @showSecret.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get showSecret;

  /// No description provided for @hideSecret.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hideSecret;

  /// No description provided for @chartSummary.
  ///
  /// In en, this message translates to:
  /// **'{title}: now {latest}, peak {peak}, average {average} over the period shown'**
  String chartSummary(String title, String latest, String peak, String average);

  /// No description provided for @offlineCache.
  ///
  /// In en, this message translates to:
  /// **'Offline cache'**
  String get offlineCache;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearCache;

  /// No description provided for @cacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Offline cache cleared'**
  String get cacheCleared;

  /// No description provided for @copyDiagnostics.
  ///
  /// In en, this message translates to:
  /// **'Copy diagnostics'**
  String get copyDiagnostics;

  /// No description provided for @copyDiagnosticsHint.
  ///
  /// In en, this message translates to:
  /// **'App and PVE version, OS and last error. No passwords or tokens.'**
  String get copyDiagnosticsHint;

  /// No description provided for @quickCommands.
  ///
  /// In en, this message translates to:
  /// **'Quick commands'**
  String get quickCommands;

  /// No description provided for @clone.
  ///
  /// In en, this message translates to:
  /// **'Clone'**
  String get clone;

  /// No description provided for @cloneTitle.
  ///
  /// In en, this message translates to:
  /// **'Clone {name}'**
  String cloneTitle(String name);

  /// No description provided for @cloneNewId.
  ///
  /// In en, this message translates to:
  /// **'New VMID'**
  String get cloneNewId;

  /// No description provided for @cloneNewIdInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a free VMID of 100 or more'**
  String get cloneNewIdInvalid;

  /// No description provided for @cloneName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get cloneName;

  /// No description provided for @cloneNameInvalid.
  ///
  /// In en, this message translates to:
  /// **'Letters, digits, hyphens and dots only'**
  String get cloneNameInvalid;

  /// No description provided for @cloneModeLinked.
  ///
  /// In en, this message translates to:
  /// **'Linked clone'**
  String get cloneModeLinked;

  /// No description provided for @cloneModeFull.
  ///
  /// In en, this message translates to:
  /// **'Full clone'**
  String get cloneModeFull;

  /// No description provided for @cloneTargetStorage.
  ///
  /// In en, this message translates to:
  /// **'Target storage'**
  String get cloneTargetStorage;

  /// No description provided for @cloneSameStorage.
  ///
  /// In en, this message translates to:
  /// **'Same as source'**
  String get cloneSameStorage;

  /// No description provided for @cloneTargetNode.
  ///
  /// In en, this message translates to:
  /// **'Target node'**
  String get cloneTargetNode;

  /// No description provided for @clonePool.
  ///
  /// In en, this message translates to:
  /// **'Pool (optional)'**
  String get clonePool;

  /// No description provided for @templateBadge.
  ///
  /// In en, this message translates to:
  /// **'Template'**
  String get templateBadge;

  /// No description provided for @convertToTemplate.
  ///
  /// In en, this message translates to:
  /// **'Convert to template'**
  String get convertToTemplate;

  /// No description provided for @convertTemplateTitle.
  ///
  /// In en, this message translates to:
  /// **'Convert to template?'**
  String get convertTemplateTitle;

  /// No description provided for @convertTemplateBody.
  ///
  /// In en, this message translates to:
  /// **'{name} will become a template and can no longer be started. This cannot be undone from this app.'**
  String convertTemplateBody(String name);

  /// No description provided for @convertAction.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get convertAction;

  /// No description provided for @licensesTitle.
  ///
  /// In en, this message translates to:
  /// **'Open source licences'**
  String get licensesTitle;

  /// No description provided for @licensesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Includes Termux terminal-emulator and terminal-view (Apache-2.0)'**
  String get licensesSubtitle;

  /// No description provided for @terminalKeySlash.
  ///
  /// In en, this message translates to:
  /// **'Slash'**
  String get terminalKeySlash;

  /// No description provided for @terminalKeyPipe.
  ///
  /// In en, this message translates to:
  /// **'Vertical bar'**
  String get terminalKeyPipe;

  /// No description provided for @terminalKeyUp.
  ///
  /// In en, this message translates to:
  /// **'Up arrow'**
  String get terminalKeyUp;

  /// No description provided for @terminalKeyDown.
  ///
  /// In en, this message translates to:
  /// **'Down arrow'**
  String get terminalKeyDown;

  /// No description provided for @terminalKeyLeft.
  ///
  /// In en, this message translates to:
  /// **'Left arrow'**
  String get terminalKeyLeft;

  /// No description provided for @terminalKeyRight.
  ///
  /// In en, this message translates to:
  /// **'Right arrow'**
  String get terminalKeyRight;

  /// No description provided for @terminalKeyPageUp.
  ///
  /// In en, this message translates to:
  /// **'Page up'**
  String get terminalKeyPageUp;

  /// No description provided for @terminalKeyPageDown.
  ///
  /// In en, this message translates to:
  /// **'Page down'**
  String get terminalKeyPageDown;

  /// No description provided for @terminalKeyHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get terminalKeyHome;

  /// No description provided for @terminalKeyEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get terminalKeyEnd;

  /// No description provided for @terminalKeyFocusKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show keyboard'**
  String get terminalKeyFocusKeyboard;

  /// No description provided for @terminalKeyToggleKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Show or hide keyboard'**
  String get terminalKeyToggleKeyboard;

  /// No description provided for @terminalMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get terminalMoreActions;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
