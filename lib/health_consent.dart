/// Consent is distinct from authentication and never overrides the release gate.
class HealthConsent {
  const HealthConsent({
    required this.accountId,
    required this.policyVersion,
    required this.acceptedAt,
    this.revokedAt,
  });

  static const currentPolicyVersion = 1;
  final String accountId;
  final int policyVersion;
  final DateTime acceptedAt;
  final DateTime? revokedAt;

  bool appliesTo(String userId) =>
      userId.isNotEmpty && accountId == userId &&
      policyVersion == currentPolicyVersion && revokedAt == null;

  HealthConsent revoke(DateTime at) => HealthConsent(
    accountId: accountId,
    policyVersion: policyVersion,
    acceptedAt: acceptedAt,
    revokedAt: at,
  );
}

bool healthTransferAllowed({
  required bool protectionsValidated,
  required bool keyUnlocked,
  required String accountId,
  required HealthConsent? consent,
}) {
  // No production or development health upload path in this stage.
  const releaseApproved = false;
  return releaseApproved && protectionsValidated && keyUnlocked &&
      (consent?.appliesTo(accountId) ?? false);
}
