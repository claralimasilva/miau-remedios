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
      userId.isNotEmpty &&
      accountId == userId &&
      policyVersion == currentPolicyVersion &&
      revokedAt == null;

  HealthConsent revoke(DateTime at) => HealthConsent(
        accountId: accountId,
        policyVersion: policyVersion,
        acceptedAt: acceptedAt,
        revokedAt: at,
      );
}

/// Compile-time switch for testing the integration in debug builds only:
/// `flutter run --debug --dart-define=MIAU_HEALTH_CLOUD_DEBUG=true`.
/// Ignored in release and profile builds (see [healthProtectionsValidatedFor]).
const healthCloudDebugDefine = bool.fromEnvironment('MIAU_HEALTH_CLOUD_DEBUG');

/// Pure decision used by [MiauAccount.healthProtectionsValidated]. The debug
/// define only counts in a debug build that is neither release nor profile,
/// so a release APK stays blocked until [releaseApproved] is set in code.
bool healthProtectionsValidatedFor({
  required bool releaseApproved,
  required bool debugDefine,
  required bool debugMode,
  required bool releaseMode,
  required bool profileMode,
}) =>
    releaseApproved ||
    (debugDefine && debugMode && !releaseMode && !profileMode);

/// Health data may leave the device only when every condition holds:
/// protections validated for this build, the encryption key unlocked on this
/// device, and a current, unrevoked consent recorded for this same account.
bool healthTransferAllowed({
  required bool protectionsValidated,
  required bool keyUnlocked,
  required String accountId,
  required HealthConsent? consent,
}) =>
    protectionsValidated &&
    keyUnlocked &&
    accountId.isNotEmpty &&
    consent != null &&
    consent.appliesTo(accountId);
