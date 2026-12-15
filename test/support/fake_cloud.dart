import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/health_sync_service.dart';
import 'package:remedios_da_clara/health_vault.dart';

/// Per-device secure storage held in memory (fictitious data only).
class MemoryStorage extends Fake implements FlutterSecureStorage {
  final values = <String, String>{};

  @override
  Future<String?> read({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      values[key];

  @override
  Future<void> write({
    required String key,
    required String? value,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    values.remove(key);
  }
}

/// In-memory stand-in for `public.miau_backups` with the PostgREST
/// semantics the client relies on: rows scoped by the authenticated user
/// (as RLS would), composite key user_id/app_id (409 on duplicate insert),
/// and conditional PATCH/DELETE by revision.
class FakeBackupServer {
  final rows = <String, Map<String, dynamic>>{};
  final log = <String>[];
  Object? failNextWrite;
  Completer<void>? holdNextRequest;

  static String _key(Object? user, Object? app) => '$user|$app';

  bool _matches(Map<String, dynamic> row, Map<String, String> filters) {
    for (final column in ['user_id', 'app_id', 'revision']) {
      final filter = filters[column];
      if (filter != null && filter != 'eq.${row[column]}') return false;
    }
    return true;
  }

  HealthCloudRequest asUser(String user) => (method, filters, body) async {
        log.add(method);
        final hold = holdNextRequest;
        if (hold != null) {
          holdNextRequest = null;
          await hold.future;
        }
        if (method != 'GET' && failNextWrite != null) {
          final failure = failNextWrite!;
          failNextWrite = null;
          throw failure;
        }
        // RLS: only the authenticated user's rows are visible.
        final visible = rows.values.where((row) => row['user_id'] == user);
        switch (method) {
          case 'GET':
            return [
              for (final row in visible)
                if (_matches(row, filters)) _copy(row)
            ];
          case 'POST':
            if (body!['user_id'] != user) throw StateError('RLS');
            final key = _key(body['user_id'], body['app_id']);
            if (rows.containsKey(key)) throw const HealthCloudConflict();
            rows[key] = _copy(body);
            return [_copy(rows[key]!)];
          case 'PATCH':
            final hits =
                visible.where((row) => _matches(row, filters)).toList();
            for (final row in hits) {
              row.addAll(_copy(body!));
            }
            return hits.map(_copy).toList();
          case 'DELETE':
            final hits =
                visible.where((row) => _matches(row, filters)).toList();
            for (final row in hits) {
              rows.remove(_key(row['user_id'], row['app_id']));
            }
            return hits.map(_copy).toList();
        }
        throw StateError('método');
      };

  Map<String, dynamic> row(String user, [String app = 'miau-remedios']) =>
      rows[_key(user, app)]!;

  static Map<String, dynamic> _copy(Map<String, dynamic> row) =>
      jsonDecode(jsonEncode(row)) as Map<String, dynamic>;
}

Map<String, dynamic> legacyBackup({
  Map<int, Map<String, dynamic>> medications = const {},
  List<Map<String, dynamic>> history = const [],
  int coins = 0,
}) =>
    jsonDecode(jsonEncode({
      'format': 'miau-remedios-backup',
      'schemaVersion': 1,
      'medications': [
        for (final entry in medications.entries)
          {'id': entry.key, ...entry.value}
      ],
      'history': history,
      'profileName': 'Pessoa Fictícia',
      'themePreference': 'system',
      'coins': coins,
      'ownedItems': ['default'],
      'equippedItem': 'default',
      'ownedSkins': ['default'],
      'equippedSkin': 'default',
    })) as Map<String, dynamic>;

Map<String, dynamic> dose(int medicationId, String day, String time,
        {String status = 'taken'}) =>
    {
      'medicationId': medicationId,
      'medicationName': 'Remédio $medicationId',
      'amount': '1',
      'scheduledTime': time,
      'dateKey': day,
      'takenAt': null,
      'coinsAwarded': status == 'taken',
      'stockConsumed': 0.0,
      'status': status,
    };

/// One fictitious device: its own secure storage, local data and service.
class FakeDevice {
  FakeDevice(this.server, this.accountId, this.key, this.local,
      {DateTime Function()? clock})
      : clock = clock ?? (() => DateTime.utc(2026, 12, 14, 9));

  final FakeBackupServer server;
  final String accountId;
  final SecretKey key;
  final storage = MemoryStorage();
  Map<String, dynamic> local;
  DateTime Function() clock;
  Object? failRestore;
  int restores = 0;

  late final vault = HealthVault(accountId, storage: storage);

  Future<void> unlock(String recoveryCode) => vault.recover(recoveryCode);

  HealthCloudRepository get repository => HealthCloudRepository(
        accountId: accountId,
        key: key,
        request: server.asUser(accountId),
      );

  HealthSyncService get service => HealthSyncService(
        repository: repository,
        vault: vault,
        readLocal: () => jsonDecode(jsonEncode(local)) as Map<String, dynamic>,
        restoreLocal: (data) async {
          if (failRestore != null) throw failRestore!;
          restores++;
          local = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
        },
        clock: clock,
      );
}
