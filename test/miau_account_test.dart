import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_account_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('health transport stays disabled', () {
    expect(MiauAccount.healthCloudEnabled, isFalse);
  });
  testWidgets('account is optional without a saved session', (tester) async {
    const channel = MethodChannel('plugins.it_nomads.flutter_secure_storage');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MiauAccountPanel())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta e backup'));
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Criar conta'), findsOneWidget);
    expect(find.textContaining('indisponíveis'), findsOneWidget);
  });
}
