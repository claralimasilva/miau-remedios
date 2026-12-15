import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_account_panel.dart';

class _SignedOutAccount extends MiauAccount {
  @override
  Future<void> load() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('health transport stays disabled', () {
    expect(MiauAccount.healthCloudEnabled, isFalse);
  });
  testWidgets('account is optional without a saved session', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: MiauAccountPanel(account: _SignedOutAccount())),
    ));
    await tester.pump();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conta e backup'));
    await tester.pumpAndSettle();
    expect(find.text('Entrar'), findsOneWidget);
    expect(find.text('Criar conta'), findsOneWidget);
    expect(find.textContaining('indisponíveis'), findsOneWidget);
  });
}
