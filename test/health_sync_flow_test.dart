import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_recovery_key.dart';
import 'package:remedios_da_clara/health_snapshot.dart';
import 'package:remedios_da_clara/health_sync_review.dart';
import 'package:remedios_da_clara/health_sync_service.dart';
import 'package:remedios_da_clara/health_vault.dart';
import 'package:remedios_da_clara/health_weekly_sync.dart';
import 'package:remedios_da_clara/miau_account.dart';

import 'support/fake_cloud.dart';

const account = '00000000-0000-4000-8000-0000000000aa';

void main() {
  late FakeBackupServer server;
  late FakeDevice phoneA;
  late FakeDevice phoneB;

  setUp(() async {
    server = FakeBackupServer();
    final key = await HealthEnvelope.newKey();
    final code = await HealthRecoveryKey.encode(key);
    phoneA = FakeDevice(
        server,
        account,
        key,
        legacyBackup(medications: {
          1: {'name': 'Remédio A', 'stockRemaining': 10}
        }));
    phoneB = FakeDevice(server, account, key, legacyBackup());
    await phoneA.unlock(code);
    await phoneB.unlock(code);
  });

  Future<void> firstBackupFromA() async {
    await phoneA.service.synchronize(allowFirstUpload: true);
  }

  Future<void> restoreOnB() async {
    final preview = (await phoneB.service.restorePreview())!;
    await phoneB.service.restore(preview.backup);
    await phoneB.vault.clearRestoreJournal();
  }

  test('first backup needs explicit confirmation and records last sync',
      () async {
    await expectLater(phoneA.service.synchronize(),
        throwsA(isA<HealthCloudFirstUploadRequired>()));
    expect(server.rows, isEmpty);
    expect(await phoneA.service.lastSynchronizedAt(), isNull);
    expect(await phoneA.service.synchronize(allowFirstUpload: true), 1);
    expect(await phoneA.service.lastSynchronizedAt(),
        DateTime.utc(2026, 12, 14, 9));
    final payload = jsonEncode(server.row(account));
    expect(payload, isNot(contains('Remédio A')));
    // A second explicit "first upload" cannot overwrite the existing backup.
    await expectLater(phoneB.service.synchronize(allowFirstUpload: true),
        throwsA(isA<HealthCloudRestoreRequired>()));
  });

  test('a new device uses the restore preview, with counts, and a journal',
      () async {
    await firstBackupFromA();
    await expectLater(phoneB.service.prepareReview(),
        throwsA(isA<HealthCloudRestoreRequired>()));
    final preview = (await phoneB.service.restorePreview())!;
    expect(preview.changes.medicationsAdded, 1);
    expect(preview.changes.medicationsRemoved, 0);
    expect(preview.changes.describe(), contains('Medicamentos: 1 adicionado.'));
    await phoneB.service.restore(preview.backup);
    expect((phoneB.local['medications'] as List).single['name'], 'Remédio A');
    expect(await phoneB.vault.readRestoreJournal(), isNotNull);
    // A pending journal blocks further operations until resolved.
    await expectLater(phoneB.service.prepareReview(), throwsStateError);
    await phoneB.vault.clearRestoreJournal();
    final review = await phoneB.service.prepareReview();
    expect(review.conflicts, isEmpty);
    expect(review.localChanges(const {}).isEmpty, isTrue);
  });

  test('non-conflicting changes merge both ways after review', () async {
    await firstBackupFromA();
    await restoreOnB();
    phoneA.local = legacyBackup(medications: {
      1: {'name': 'Remédio A (renomeado)', 'stockRemaining': 10}
    });
    await phoneA.service.synchronize();
    phoneB.local = legacyBackup(medications: {
      1: {'name': 'Remédio A', 'stockRemaining': 10},
      2: {'name': 'Remédio B'},
    }, history: [
      dose(2, '2026-12-14', '08:00'),
    ]);
    // A plain backup never applies remote changes.
    await expectLater(
        phoneB.service.synchronize(), throwsA(isA<HealthCloudConflict>()));
    expect(server.row(account)['revision'], 2);

    final review = await phoneB.service.prepareReview();
    expect(review.conflicts, isEmpty);
    expect(review.localChanges(const {}).medicationsChanged, 1);
    final cloud = review.cloudChanges(const {});
    expect(cloud.medicationsAdded, 1);
    expect(cloud.dosesAdded, 1);
    final outcome = await phoneB.service.commitReview(review, const {});
    expect(outcome.revision, 3);
    expect(outcome.localChanged, isTrue);
    expect(await phoneB.vault.readRestoreJournal(), isNotNull);
    final names =
        (phoneB.local['medications'] as List).map((row) => row['name']).toSet();
    expect(names, {'Remédio A (renomeado)', 'Remédio B'});

    final reviewA = await phoneA.service.prepareReview();
    expect(reviewA.localChanges(const {}).medicationsAdded, 1);
    expect(reviewA.localChanges(const {}).dosesAdded, 1);
  });

  group('per-item conflicts', () {
    setUp(() async {
      await firstBackupFromA();
      await restoreOnB();
    });

    test('medication edited on both devices: user picks a side', () async {
      phoneA.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 4}
      });
      await phoneA.service.synchronize();
      phoneB.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 7}
      });
      final review = await phoneB.service.prepareReview();
      expect(review.conflicts.single.kind, HealthConflictKind.medication);
      expect(review.conflicts.single.key, 'medications/1');
      expect(review.conflicts.single.describe(HealthConflictChoice.keepLocal),
          contains('estoque 7'));
      expect(review.conflicts.single.describe(HealthConflictChoice.keepRemote),
          contains('estoque 4'));
      await expectLater(
          phoneB.service.commitReview(review, const {}), throwsStateError);
      expect(server.row(account)['revision'], 2);

      final keepRemote = {'medications/1': HealthConflictChoice.keepRemote};
      expect(review.localChanges(keepRemote).stockChanged, 1);
      final outcome = await phoneB.service.commitReview(review, keepRemote);
      expect(outcome.localChanged, isTrue);
      expect((phoneB.local['medications'] as List).single['stockRemaining'], 4);
    });

    test('keeping the local version leaves this device untouched', () async {
      phoneA.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 4}
      });
      await phoneA.service.synchronize();
      final mine = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 7}
      });
      phoneB.local = mine;
      final review = await phoneB.service.prepareReview();
      final outcome = await phoneB.service.commitReview(
          review, {'medications/1': HealthConflictChoice.keepLocal});
      expect(outcome.localChanged, isFalse);
      expect(phoneB.restores, 1); // only the initial restore
      expect(await phoneB.vault.readRestoreJournal(), isNull);
      expect(phoneB.local, mine);
      final cloud = (await phoneA.service.restorePreview())!;
      expect(cloud.changes.stockChanged, 1);
    });

    test('taken dose conflicts are explicit and never combined', () async {
      phoneA.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 10}
      }, history: [
        dose(1, '2026-12-14', '08:00')
      ], coins: 5);
      await phoneA.service.synchronize();
      phoneB.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 10}
      }, history: [
        dose(1, '2026-12-14', '08:00', status: 'skipped')
      ], coins: 2);
      final review = await phoneB.service.prepareReview();
      final kinds = review.conflicts.map((c) => c.kind).toSet();
      expect(kinds, {HealthConflictKind.dose, HealthConflictKind.preferences});
      final doseItem =
          review.conflicts.firstWhere((c) => c.kind == HealthConflictKind.dose);
      expect(doseItem.title, contains('14/12/2026 às 08:00'));
      expect(doseItem.describe(HealthConflictChoice.keepRemote), 'tomada');
      expect(doseItem.describe(HealthConflictChoice.keepLocal), 'pulada');
      final prefs = review.conflicts
          .firstWhere((c) => c.kind == HealthConflictKind.preferences);
      expect(prefs.describe(HealthConflictChoice.keepRemote),
          contains('moedas 5'));
      final choices = {
        doseItem.key: HealthConflictChoice.keepLocal,
        prefs.key: HealthConflictChoice.keepRemote,
      };
      final local = review.localChanges(choices);
      expect(local.coinsBefore, 2);
      expect(local.coinsAfter, 5);
      expect(local.describe(), contains('Moedas: 2 → 5.'));
      await phoneB.service.commitReview(review, choices);
      final history = phoneB.local['history'] as List;
      expect(history.length, 1);
      expect(history.single['status'], 'skipped');
      expect(phoneB.local['coins'], 5);
    });

    test('a dose recorded during the review aborts without uploading',
        () async {
      phoneA.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 4}
      });
      await phoneA.service.synchronize();
      final review = await phoneB.service.prepareReview();
      phoneB.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 10}
      }, history: [
        dose(1, '2026-12-14', '08:00')
      ]);
      final before = jsonEncode(phoneB.local);
      await expectLater(phoneB.service.commitReview(review, const {}),
          throwsA(isA<HealthCloudConflict>()));
      expect(server.row(account)['revision'], 2);
      expect(jsonEncode(phoneB.local), before);
    });
  });

  test('failures keep local data, journal and checkpoint consistent', () async {
    await firstBackupFromA();
    await restoreOnB();
    phoneA.local = legacyBackup(medications: {
      1: {'name': 'Remédio A', 'stockRemaining': 3}
    });
    await phoneA.service.synchronize();
    final original = jsonEncode(phoneB.local);
    final checkpoint = (await phoneB.vault.readCheckpoint())!.backup.revision;

    // Network failure before the cloud commit: nothing changes.
    var review = await phoneB.service.prepareReview();
    server.failNextWrite = StateError('rede');
    await expectLater(
        phoneB.service.commitReview(review, const {}), throwsStateError);
    expect(jsonEncode(phoneB.local), original);
    expect(await phoneB.vault.readRestoreJournal(), isNull);
    expect((await phoneB.vault.readCheckpoint())!.backup.revision, checkpoint);

    // Local apply failure after the cloud commit: journal kept, checkpoint
    // not advanced, local data untouched.
    review = await phoneB.service.prepareReview();
    phoneB.failRestore = StateError('alarme');
    await expectLater(
        phoneB.service.commitReview(review, const {}), throwsStateError);
    expect(jsonEncode(phoneB.local), original);
    expect(await phoneB.vault.readRestoreJournal(), isNotNull);
    expect((await phoneB.vault.readCheckpoint())!.backup.revision, checkpoint);
    await expectLater(phoneB.service.prepareReview(), throwsStateError);

    // The user recovers the previous copy, finalizes, and syncs again.
    phoneB.failRestore = null;
    phoneB.local = (await phoneB.vault.readRestoreJournal())!;
    await phoneB.vault.clearRestoreJournal();
    review = await phoneB.service.prepareReview();
    expect(review.conflicts, isEmpty);
    await phoneB.service.commitReview(review, const {});
    expect((phoneB.local['medications'] as List).single['stockRemaining'], 3);
  });

  test('concurrent operations are refused (single flight)', () async {
    await firstBackupFromA();
    final hold = Completer<void>();
    server.holdNextRequest = hold;
    final first = phoneA.service.synchronize();
    await Future<void>.delayed(Duration.zero);
    expect(HealthSyncService.isRunning(account), isTrue);
    await expectLater(
        phoneA.service.synchronize(), throwsA(isA<HealthSyncBusy>()));
    await expectLater(
        phoneA.service.prepareReview(), throwsA(isA<HealthSyncBusy>()));
    hold.complete();
    expect(await first, 2);
    expect(HealthSyncService.isRunning(account), isFalse);
    expect(server.log.where((m) => m == 'PATCH').length, 1);
  });

  group('deleting only this app backup', () {
    test('writes a deletion marker scoped by user, app and revision', () async {
      await firstBackupFromA();
      server.rows['$account|miau-treino'] = {
        'user_id': account,
        'app_id': 'miau-treino',
        'revision': 9,
        'payload': {'outro': 'app'},
      };
      final preview = (await phoneA.service.restorePreview())!;
      final revision = await phoneA.service.deleteBackup(preview.backup);
      expect(revision, 2);
      expect(server.row(account, 'miau-treino')['revision'], 9);
      final marker = server.row(account);
      expect(marker['revision'], 2);
      final opened = await HealthEnvelope.open(
          Map<String, dynamic>.from(marker['payload'] as Map),
          phoneA.key,
          account);
      expect(opened.keys.toSet(), {'revision', 'deleted', 'deletedAt'});
      expect(opened.containsKey('snapshot'), isFalse);
      expect(await phoneA.vault.weeklyEnabled(), isFalse);
      // Local data stays.
      expect((phoneA.local['medications'] as List), isNotEmpty);
      final state = await phoneA.repository.read();
      expect(state!.deleted, isTrue);
      await expectLater(phoneA.service.restorePreview(),
          throwsA(isA<HealthCloudBackupDeleted>()));
    });

    test('an old device cannot recreate it silently', () async {
      await firstBackupFromA();
      await restoreOnB();
      await phoneB.vault.setWeeklyEnabled(true);
      final preview = (await phoneA.service.restorePreview())!;
      await phoneA.service.deleteBackup(preview.backup);

      phoneB.local = legacyBackup(medications: {
        1: {'name': 'Remédio A', 'stockRemaining': 1}
      });
      final due = DateTime.utc(2026, 12, 30);
      await expectLater(phoneB.service.synchronizeIfDue(due),
          throwsA(isA<HealthCloudBackupDeleted>()));
      expect(await phoneB.vault.readReviewNeeded(), HealthVault.reviewDeleted);
      await expectLater(phoneB.service.synchronize(allowFirstUpload: true),
          throwsA(isA<HealthCloudBackupDeleted>()));
      await expectLater(phoneB.service.prepareReview(allowFirstUpload: true),
          throwsA(isA<HealthCloudBackupDeleted>()));
      expect(server.row(account)['revision'], 2);
      expect(server.log.where((m) => m == 'POST').length, 1);

      // Explicit recreation continues the revision sequence.
      final review = await phoneB.service.prepareReview(allowRecreate: true);
      expect(review.createsBackup, isTrue);
      expect(review.recreatesDeletedBackup, isTrue);
      final outcome = await phoneB.service.commitReview(review, const {});
      expect(outcome.revision, 3);
      expect(outcome.localChanged, isFalse);
      expect(await phoneB.vault.readReviewNeeded(), isNull);
      expect((await phoneB.repository.read())!.deleted, isFalse);
    });

    test('a row removed outside the app is not recreated by a synced device',
        () async {
      await firstBackupFromA();
      server.rows.clear();
      await expectLater(phoneA.service.synchronize(allowFirstUpload: true),
          throwsA(isA<HealthCloudBackupMissing>()));
      expect(server.rows, isEmpty);
    });

    test('a stale revision cannot delete a newer backup', () async {
      await firstBackupFromA();
      final stale = (await phoneA.service.restorePreview())!.backup;
      phoneA.local = legacyBackup();
      await phoneA.service.synchronize();
      await expectLater(phoneA.service.deleteBackup(stale),
          throwsA(isA<HealthCloudConflict>()));
      expect((await phoneA.repository.read())!.deleted, isFalse);
    });
  });

  test('weekly sync flags conflicts for review instead of applying them',
      () async {
    await firstBackupFromA();
    await restoreOnB();
    await phoneB.vault.setWeeklyEnabled(true);
    phoneA.local = legacyBackup(medications: {
      1: {'name': 'Remédio A', 'stockRemaining': 2}
    });
    await phoneA.service.synchronize();
    final before = jsonEncode(phoneB.local);
    expect(await phoneB.service.synchronizeIfDue(DateTime.utc(2026, 12, 1)),
        isFalse);
    await expectLater(
        phoneB.service.synchronizeIfDue(DateTime.utc(2026, 12, 30)),
        throwsA(isA<HealthCloudConflict>()));
    expect(await phoneB.vault.readReviewNeeded(), HealthVault.reviewConflict);
    expect(jsonEncode(phoneB.local), before);
  });

  test('weekly helper is silent and blocked without validated protections',
      () async {
    var reads = 0;
    expect(
        await runWeeklyHealthSyncOnOpen(
          readLocal: () {
            reads++;
            return legacyBackup();
          },
          restoreLocal: (_) async => fail('nunca restaurar'),
          account: MiauAccount(storage: MemoryStorage()),
          protectionsValidated: false,
        ),
        isFalse);
    // Even if enabled, missing consent/key prevents any network request.
    final storage = MemoryStorage()
      ..values['miau_remedios_account_v1'] = jsonEncode({
        'access_token': 't',
        'refresh_token': 'r',
        'expires_at': 4102444800,
        'user': {'id': account, 'email': 'ficticia@example.invalid'},
      })
      ..values['miau_health_weekly_v1_$account'] = 'true';
    expect(
        await runWeeklyHealthSyncOnOpen(
          readLocal: () => legacyBackup(),
          restoreLocal: (_) async => fail('nunca restaurar'),
          account: MiauAccount(
              storage: storage, http: (_) async => fail('nenhuma requisição')),
          protectionsValidated: true,
        ),
        isFalse);
    expect(reads, 0);
  });

  test('weekly backup is opt-in even with cloud available', () async {
    final storage = MemoryStorage()
      ..values['miau_remedios_account_v1'] = jsonEncode({
        'access_token': 't',
        'refresh_token': 'r',
        'expires_at': 4102444800,
        'user': {'id': account, 'email': 'ficticia@example.invalid'},
      });
    expect(
        await runWeeklyHealthSyncOnOpen(
          readLocal: () => fail('no backup without opt-in'),
          restoreLocal: (_) async => fail('never restore automatically'),
          account: MiauAccount(
              storage: storage, http: (_) async => fail('no network')),
        ),
        isFalse);
  });

  test('change summary warns when taken doses would disappear', () {
    final from = HealthSnapshot.stageLegacy(legacyBackup(medications: {
      1: {'name': 'A'}
    }, history: [
      dose(1, '2026-12-13', '08:00'),
      dose(1, '2026-12-14', '08:00', status: 'skipped'),
    ]));
    final to = HealthSnapshot.stageLegacy(legacyBackup());
    final summary = HealthChangeSummary.between(from, to);
    expect(summary.medicationsRemoved, 1);
    expect(summary.dosesRemoved, 2);
    expect(summary.takenDosesRemoved, 1);
    expect(summary.describe(),
        contains('Atenção: 1 dose tomada deixa de constar no histórico.'));
    expect(HealthChangeSummary.between(from, from).describe(),
        ['Nenhuma alteração.']);
  });
}
