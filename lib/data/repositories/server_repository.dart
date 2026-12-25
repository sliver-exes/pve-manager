import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:pve_manager/data/models/pve_server_config.dart';
import 'package:pve_manager/data/repositories/app_settings_repository.dart';
import 'package:pve_manager/data/repositories/snapshot_cache.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

class ServerRepository {
  ServerRepository._({
    FlutterSecureStorage secureStorage = const FlutterSecureStorage(),
    String? databasePath,
    this.onServerDeleted,
  }) : _secureStorage = secureStorage,
       _databasePath = databasePath;

  @visibleForTesting
  ServerRepository.forTesting({
    required String databasePath,
    FlutterSecureStorage secureStorage = const FlutterSecureStorage(),
    ServerDeletedCallback? onServerDeleted,
  }) : this._(
         secureStorage: secureStorage,
         databasePath: databasePath,
         onServerDeleted: onServerDeleted,
       );

  static final ServerRepository instance = ServerRepository._(
    onServerDeleted: forgetServerState,
  );

  /// Runs after a server row is gone, to drop its local caches and prefs.
  /// [remaining] are the servers still saved. Failures are ignored.
  final ServerDeletedCallback? onServerDeleted;

  final FlutterSecureStorage _secureStorage;
  final String? _databasePath;
  sqflite.Database? _database;
  Future<sqflite.Database>? _openingDatabase;
  Future<void> _pendingOperation = Future<void>.value();

  /// Runs [action] after every earlier operation finished, so credential
  /// read-modify-write sequences and their rollbacks never interleave.
  Future<T> _runExclusive<T>(Future<T> Function() action) {
    final result = _pendingOperation.then((_) => action());
    _pendingOperation = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<List<PveServerConfig>> getServers() =>
      _runExclusive(() => _getServers());

  Future<List<PveServerConfig>> _getServers() async {
    final db = await _openDatabase();
    final rows = await db.query('servers', orderBy: 'updated_at DESC, id DESC');
    final parsed = [for (final row in rows) PveServerConfig.fromMap(row)];
    // One round trip for all secrets instead of two per server.
    final secrets = parsed.any((s) => s.id != null)
        ? await _secureStorage.readAll()
        : const <String, String>{};
    return [
      for (final server in parsed)
        if (server.id == null)
          server
        else
          server.copyWith(
            password: secrets[_passwordKey(server.id!)] ?? server.password,
            apiTokenSecret:
                secrets[_apiTokenSecretKey(server.id!)] ??
                server.apiTokenSecret,
          ),
    ];
  }

  /// Saves [server]. An update writes only the columns the edit form owns:
  /// `last_connected_at` is never written here (see [markConnected]) and
  /// `cert_sha256` only when [writeCertPin] is set, so a form opened before a
  /// connect or a pin adoption cannot put older values back. Use
  /// [updateCertPin] to change just the pin.
  Future<PveServerConfig> saveServer(
    PveServerConfig server, {
    bool writeCertPin = false,
  }) => _runExclusive(() => _saveServer(server, writeCertPin));

  Future<PveServerConfig> _saveServer(
    PveServerConfig server,
    bool writeCertPin,
  ) async {
    final db = await _openDatabase();
    final now = DateTime.now().millisecondsSinceEpoch;
    final values = <String, Object?>{
      ...server.toDatabaseMap()..remove('id'),
      'updated_at': now,
    };

    if (server.id == null) {
      // The id only exists once the row does, so the insert runs in a
      // transaction: the secrets are written before it commits, and a
      // failure (or a process death) before the commit leaves no row.
      int? attemptedId;
      int insertedId;
      try {
        insertedId = await db.transaction((txn) async {
          final id = await txn.insert('servers', {
            ...values,
            'created_at': now,
          }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
          attemptedId = id;
          await _writeCredentials(id, server);
          return id;
        });
      } on Object catch (error, stackTrace) {
        // The row was rolled back; clear any secret that was already stored.
        final id = attemptedId;
        if (id != null) {
          await _restoreCredentialsBestEffort(id, const _StoredCredentials());
        }
        Error.throwWithStackTrace(error, stackTrace);
      }
      return server.copyWith(id: insertedId);
    }

    final id = server.id!;
    values.remove('last_connected_at');
    if (!writeCertPin) {
      values.remove('cert_sha256');
    }
    final previousCredentials = await _readCredentials(id);
    try {
      await _writeCredentials(id, server);
      final updated = await db.update(
        'servers',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated != 1) {
        throw StateError('Server $id no longer exists.');
      }
    } on Object catch (error, stackTrace) {
      await _restoreCredentialsBestEffort(id, previousCredentials);
      Error.throwWithStackTrace(error, stackTrace);
    }
    // Hand back what is stored for the columns this call did not write.
    final rows = await db.query(
      'servers',
      columns: ['last_connected_at', 'cert_sha256'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) {
      return server;
    }
    return server.copyWith(
      lastConnectedAt: rows.first['last_connected_at'] as int?,
      certSha256: writeCertPin
          ? server.certSha256
          : rows.first['cert_sha256'] as String?,
    );
  }

  /// Stores a trusted certificate fingerprint without touching any other
  /// column.
  Future<void> updateCertPin(int id, String pin) =>
      _runExclusive(() => _updateCertPin(id, pin));

  Future<void> _updateCertPin(int id, String pin) async {
    final db = await _openDatabase();
    final updated = await db.update(
      'servers',
      {'cert_sha256': pin},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated != 1) {
      throw StateError('Server $id no longer exists.');
    }
  }

  Future<PveServerConfig> markConnected(PveServerConfig server) =>
      _runExclusive(() => _markConnected(server));

  Future<PveServerConfig> _markConnected(PveServerConfig server) async {
    final db = await _openDatabase();
    final now = DateTime.now().millisecondsSinceEpoch;

    if (server.id != null) {
      await db.update(
        'servers',
        {'last_connected_at': now},
        where: 'id = ?',
        whereArgs: [server.id],
      );
    }

    return server.copyWith(lastConnectedAt: now);
  }

  Future<void> deleteServer(int id) => _runExclusive(() => _deleteServer(id));

  Future<void> _deleteServer(int id) async {
    final db = await _openDatabase();
    final previousCredentials = await _readCredentials(id);
    final rows = await db.query('servers', where: 'id = ?', whereArgs: [id]);
    final removed = rows.isEmpty ? null : PveServerConfig.fromMap(rows.first);
    try {
      await _clearCredentials(id);
      final deleted = await db.delete(
        'servers',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (deleted != 1) {
        throw StateError('Server $id no longer exists.');
      }
    } on Object catch (error, stackTrace) {
      await _restoreCredentialsBestEffort(id, previousCredentials);
      Error.throwWithStackTrace(error, stackTrace);
    }
    final callback = onServerDeleted;
    if (callback != null && removed != null) {
      try {
        final remaining = [
          for (final row in await db.query('servers'))
            PveServerConfig.fromMap(row),
        ];
        await callback(removed, remaining);
      } on Object {
        // Leftover local state is harmless; the delete itself succeeded.
      }
    }
  }

  @visibleForTesting
  Future<void> close() => _runExclusive(() => _close());

  Future<void> _close() async {
    final database = _database;
    _database = null;
    _openingDatabase = null;
    await database?.close();
  }

  Future<sqflite.Database> _openDatabase() async {
    final existing = _database;
    if (existing != null) {
      return existing;
    }

    final opening = _openingDatabase;
    if (opening != null) {
      return opening;
    }

    final future = _createDatabase();
    _openingDatabase = future;
    try {
      final database = await future;
      _database = database;
      return database;
    } finally {
      if (identical(_openingDatabase, future)) {
        _openingDatabase = null;
      }
    }
  }

  Future<sqflite.Database> _createDatabase() async {
    final path =
        _databasePath ??
        p.join(await sqflite.getDatabasesPath(), 'pve_manager.db');
    final database = await sqflite.openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE servers (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            origin TEXT NOT NULL,
            username TEXT NOT NULL,
            password TEXT NOT NULL DEFAULT '',
            realm TEXT NOT NULL,
            ignore_certificate_errors INTEGER NOT NULL DEFAULT 0,
            auth_type TEXT NOT NULL DEFAULT 'password',
            api_token_id TEXT NOT NULL DEFAULT '',
            api_token_secret TEXT NOT NULL DEFAULT '',
            last_connected_at INTEGER,
            cert_sha256 TEXT,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            'ALTER TABLE servers ADD COLUMN last_connected_at INTEGER',
          );
        }
        if (oldVersion < 3) {
          await db.execute(
            "ALTER TABLE servers ADD COLUMN auth_type TEXT NOT NULL DEFAULT 'password'",
          );
          await db.execute(
            "ALTER TABLE servers ADD COLUMN api_token_id TEXT NOT NULL DEFAULT ''",
          );
          await db.execute(
            "ALTER TABLE servers ADD COLUMN api_token_secret TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE servers ADD COLUMN cert_sha256 TEXT');
          // Servers that already ignore certificate errors pin whatever
          // certificate they present on the next successful connect.
          await db.execute(
            "UPDATE servers SET cert_sha256 = '' "
            'WHERE ignore_certificate_errors = 1',
          );
        }
      },
    );
    try {
      await _migrateLegacyCredentials(database);
      return database;
    } on Object {
      await database.close();
      rethrow;
    }
  }

  Future<void> _migrateLegacyCredentials(sqflite.Database database) async {
    final rows = await database.query(
      'servers',
      columns: ['id', 'password', 'api_token_secret'],
      where: "password <> '' OR api_token_secret <> ''",
    );

    for (final row in rows) {
      final id = row['id'] as int?;
      if (id == null) {
        continue;
      }

      final password = row['password']?.toString() ?? '';
      final apiTokenSecret = row['api_token_secret']?.toString() ?? '';
      if (password.isNotEmpty) {
        await _migrateCredential(_passwordKey(id), password);
      }
      if (apiTokenSecret.isNotEmpty) {
        await _migrateCredential(_apiTokenSecretKey(id), apiTokenSecret);
      }

      await database.update(
        'servers',
        {'password': '', 'api_token_secret': ''},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
  }

  Future<void> _migrateCredential(String key, String legacyValue) async {
    final existing = await _secureStorage.read(key: key);
    if (existing == null || existing.isEmpty) {
      await _secureStorage.write(key: key, value: legacyValue);
    }
  }

  Future<_StoredCredentials> _readCredentials(int id) async {
    final values = await Future.wait([
      _secureStorage.read(key: _passwordKey(id)),
      _secureStorage.read(key: _apiTokenSecretKey(id)),
    ]);
    return _StoredCredentials(password: values[0], apiTokenSecret: values[1]);
  }

  Future<void> _writeCredentials(int id, PveServerConfig server) async {
    await _secureStorage.write(
      key: _passwordKey(id),
      value: server.password.isEmpty ? null : server.password,
    );
    await _secureStorage.write(
      key: _apiTokenSecretKey(id),
      value: server.apiTokenSecret.isEmpty ? null : server.apiTokenSecret,
    );
  }

  Future<void> _clearCredentials(int id) async {
    await _secureStorage.write(key: _passwordKey(id), value: null);
    await _secureStorage.write(key: _apiTokenSecretKey(id), value: null);
  }

  Future<void> _restoreCredentialsBestEffort(
    int id,
    _StoredCredentials credentials,
  ) async {
    try {
      await _secureStorage.write(
        key: _passwordKey(id),
        value: credentials.password,
      );
    } on Object {
      // The original operation error is more useful to the caller.
    }
    try {
      await _secureStorage.write(
        key: _apiTokenSecretKey(id),
        value: credentials.apiTokenSecret,
      );
    } on Object {
      // The original operation error is more useful to the caller.
    }
  }
}

/// Called after a server is deleted with the removed server and those that
/// remain.
typedef ServerDeletedCallback =
    Future<void> Function(
      PveServerConfig removed,
      List<PveServerConfig> remaining,
    );

/// Clears the snapshot cache, dashboard prefs, display preferences and alert
/// state of a deleted server.
Future<void> forgetServerState(
  PveServerConfig removed,
  List<PveServerConfig> remaining,
) async {
  final id = removed.id;
  if (id == null) {
    return;
  }
  final key = 'id$id';
  await SnapshotCache.instance.clear(key);
  // Alert keys are origin|node, so they go only when no other saved server
  // shares the origin.
  final shared = remaining.any((s) => s.origin == removed.origin);
  await AppSettingsRepository.instance.forgetServer(
    key,
    alertOrigin: shared ? null : removed.origin,
  );
}

String _passwordKey(int serverId) => 'pve_server_${serverId}_password';

String _apiTokenSecretKey(int serverId) =>
    'pve_server_${serverId}_api_token_secret';

class _StoredCredentials {
  const _StoredCredentials({this.password, this.apiTokenSecret});

  final String? password;
  final String? apiTokenSecret;
}
