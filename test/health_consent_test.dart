import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_consent.dart';

void main() {
  test('consent cannot transfer between accounts or survive revocation', () {
    final now = DateTime.utc(2026, 12, 14);
    final consent = HealthConsent(
        accountId: 'a',
        policyVersion: HealthConsent.currentPolicyVersion,
        acceptedAt: now);
    expect(consent.appliesTo('a'), isTrue);
    expect(consent.appliesTo('b'), isFalse);
    expect(consent.revoke(now).appliesTo('a'), isFalse);
  });

  test('even explicit consent cannot enable unapproved release', () {
    final consent = HealthConsent(
        accountId: 'a',
        policyVersion: HealthConsent.currentPolicyVersion,
        acceptedAt: DateTime.utc(2026, 12, 14));
    expect(
        healthTransferAllowed(
            protectionsValidated: true,
            keyUnlocked: true,
            accountId: 'a',
            consent: consent),
        isFalse);
  });
}
