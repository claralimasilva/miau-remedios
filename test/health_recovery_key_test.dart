import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_recovery_key.dart';

void main() {
  test('recovery key decrypts backup on a second device', () async {
    final key = await HealthEnvelope.newKey();
    final code = await HealthRecoveryKey.encode(key);
    final recovered = HealthRecoveryKey.decode(code);
    final data = <String, dynamic>{'history': []};
    final encrypted = await HealthEnvelope.seal(data, key, 'synthetic-account');
    expect(await HealthEnvelope.open(encrypted, recovered, 'synthetic-account'),
        data);
  });

  test('invalid recovery key is rejected', () {
    expect(() => HealthRecoveryKey.decode('invalid'), throwsFormatException);
  });
}
