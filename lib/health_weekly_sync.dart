import 'package:flutter/foundation.dart';

import 'health_sync_service.dart';
import 'miau_account.dart';

/// Weekly sync when the app opens. Silent: never shows dialogs, never applies
/// remote data, never throws. Conflicts and deletions are flagged for review
/// in the account panel. Local data and reminders never depend on it.
Future<bool> runWeeklyHealthSyncOnOpen({
  required Map<String, dynamic> Function() readLocal,
  required Future<void> Function(Map<String, dynamic>) restoreLocal,
  MiauAccount? account,
  DateTime? now,
  bool? protectionsValidated,
}) async {
  if (!(protectionsValidated ?? MiauAccount.manualHealthBackupAvailable)) {
    return false;
  }
  try {
    final miau = account ?? MiauAccount();
    await miau.load();
    if (!miau.signedIn) return false;
    final vault = miau.vault();
    if (!await vault.weeklyEnabled()) return false;
    final service = HealthSyncService(
      repository: await miau.healthRepository(),
      vault: vault,
      readLocal: readLocal,
      restoreLocal: restoreLocal,
    );
    return await service.synchronizeIfDue(now ?? DateTime.now());
  } catch (_) {
    // Never log the exception: it may describe accounts or payloads.
    debugPrint('Sincronização semanal não concluída.');
    return false;
  }
}
