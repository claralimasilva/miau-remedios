import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_consent.dart';
import 'package:remedios_da_clara/miau_account.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14);
  HealthConsent consentFor(String id, {int? version}) => HealthConsent(
      accountId: id,
      policyVersion: version ?? HealthConsent.currentPolicyVersion,
      acceptedAt: now);

  test('consent cannot transfer between accounts or survive revocation', () {
    final consent = consentFor('a');
    expect(consent.appliesTo('a'), isTrue);
    expect(consent.appliesTo('b'), isFalse);
    expect(consent.appliesTo(''), isFalse);
    expect(consent.revoke(now).appliesTo('a'), isFalse);
    expect(consentFor('a', version: 0).appliesTo('a'), isFalse);
  });

  test('protections: every combination of build flags', () {
    for (var mask = 0; mask < 32; mask++) {
      final approved = mask & 1 != 0;
      final define = mask & 2 != 0;
      final debug = mask & 4 != 0;
      final release = mask & 8 != 0;
      final profile = mask & 16 != 0;
      final expected = approved || (define && debug && !release && !profile);
      expect(
        healthProtectionsValidatedFor(
          releaseApproved: approved,
          debugDefine: define,
          debugMode: debug,
          releaseMode: release,
          profileMode: profile,
        ),
        expected,
        reason: 'approved=$approved define=$define debug=$debug '
            'release=$release profile=$profile',
      );
    }
  });

  test('release and profile builds stay blocked even with the debug define',
      () {
    expect(MiauAccount.healthCloudEnabled, isFalse);
    for (final (releaseMode, profileMode) in [(true, false), (false, true)]) {
      expect(
        healthProtectionsValidatedFor(
          releaseApproved: MiauAccount.healthCloudEnabled,
          debugDefine: true,
          debugMode: false,
          releaseMode: releaseMode,
          profileMode: profileMode,
        ),
        isFalse,
      );
    }
    // The test runner is a debug build without the define.
    expect(kReleaseMode, isFalse);
    expect(healthCloudDebugDefine, isFalse);
    expect(MiauAccount.healthProtectionsValidated, isFalse);
  });

  test('transfer requires protections, unlocked key and current consent', () {
    final valid = consentFor('a');
    final candidates = <HealthConsent?>[
      null,
      valid,
      valid.revoke(now),
      consentFor('b'),
      consentFor('a', version: HealthConsent.currentPolicyVersion + 1),
    ];
    for (final protections in [false, true]) {
      for (final key in [false, true]) {
        for (final account in ['', 'a']) {
          for (final consent in candidates) {
            final expected = protections &&
                key &&
                account == 'a' &&
                identical(consent, valid);
            expect(
              healthTransferAllowed(
                protectionsValidated: protections,
                keyUnlocked: key,
                accountId: account,
                consent: consent,
              ),
              expected,
              reason: 'protections=$protections key=$key account=$account '
                  'consent=${candidates.indexOf(consent)}',
            );
          }
        }
      }
    }
  });
}
