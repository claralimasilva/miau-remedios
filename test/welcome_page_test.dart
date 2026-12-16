import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/screens/welcome_page.dart';

void main() {
  testWidgets('welcome presents features, optional account and saves profile',
      (tester) async {
    String? name;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
          builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      Navigator.of(context).push<void>(MaterialPageRoute(
                    builder: (_) => MiauWelcomePage(
                      mascot: const Icon(Icons.pets),
                      accountPanel: const Text('Conta opcional'),
                      onFinished: (value) async {
                        name = value;
                      },
                    ),
                  )),
                  child: const Text('Abrir'),
                ),
              )),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Boas-vindas ao Miau Remédios!'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Configure seus lembretes'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Acompanhe seu histórico'), findsOneWidget);
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.text('Conta opcional'), findsOneWidget);
    final field = find.byKey(const Key('welcome-name'));
    await tester.ensureVisible(field);
    await tester.enterText(field, ' Pessoa ');
    await tester.tap(find.text('Começar a usar'));
    await tester.pumpAndSettle();
    expect(name, 'Pessoa');
    expect(find.text('Abrir'), findsOneWidget);
  });
}
