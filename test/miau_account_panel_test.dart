import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_envelope.dart';
import 'package:remedios_da_clara/health_recovery_key.dart';
import 'package:remedios_da_clara/health_sync_review.dart';
import 'package:remedios_da_clara/health_sync_review_page.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_account_panel.dart';
import 'package:remedios_da_clara/miau_http.dart';
import 'package:remedios_da_clara/miau_oauth_client.dart';

import 'support/fake_cloud.dart';

const userA = '00000000-0000-4000-8000-0000000000aa';
const emailA = 'pessoa.ficticia@example.invalid';

String sessionJson(String token) => jsonEncode({
      'access_token': token,
      'refresh_token': 'r-$token',
      'expires_at': 4102444800,
      'user': {'id': userA, 'email': emailA},
    });

class Replies {
  final requests = <MiauHttpRequest>[];
  final queue = <MiauHttpResponse>[];
  void add(int status, Object body) =>
      queue.add(MiauHttpResponse(status, jsonEncode(body)));
  Future<MiauHttpResponse> call(MiauHttpRequest request) async {
    requests.add(request);
    return queue.removeAt(0);
  }
}

Future<void> pumpPanel(WidgetTester tester, MiauAccountPanel panel) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: panel)),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Conta e backup'));
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  final target = find.text(text).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  for (final welcome in [false, true]) {
    testWidgets('Google is visible when configured (welcome: $welcome)',
        (tester) async {
      final http = Replies();
      final account = MiauAccount(
        http: http.call,
        storage: MemoryStorage(),
        oauth: MiauOAuthClient(
          http.call,
          clientId: 'test-client',
          redirectUri: Uri.parse('https://example.invalid/callback'),
          projectUrl: Uri.parse('https://example.invalid'),
          publishableKey: 'test-key',
        ),
      );
      final panel = MiauAccountPanel(
        account: account,
        welcome: welcome,
        passwordRecoveryEnabled: true,
      );
      if (welcome) {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: panel)),
        ));
        await tester.pumpAndSettle();
      } else {
        await pumpPanel(tester, panel);
      }
      expect(find.text('Continuar com Google'), findsOneWidget);
      expect(find.text('Criar conta'), findsOneWidget);
      expect(find.text('Entrar'), findsOneWidget);
      expect(find.text('Esqueci minha senha'), findsOneWidget);
      expect(find.textContaining('não está habilitado'), findsNothing);
      expect(http.requests, isEmpty);
    });
  }

  testWidgets('pending e-mail confirmation: resend and confirm by code',
      (tester) async {
    final http = Replies();
    final storage = MemoryStorage()
      ..values['miau_remedios_pending_email_v1'] = emailA;
    await pumpPanel(
        tester,
        MiauAccountPanel(
            account: MiauAccount(http: http.call, storage: storage)));
    expect(find.text('Confirme seu e-mail'), findsOneWidget);
    expect(find.textContaining(emailA), findsOneWidget);

    http.add(200, {});
    await tapText(tester, 'Reenviar e-mail');
    expect(http.requests.last.uri.path, '/auth/v1/resend');
    expect(find.text('Novo e-mail de confirmação enviado.'), findsOneWidget);

    await tapText(tester, 'Digitar código');
    await tester.enterText(find.byKey(const Key('campo-code')), '123456');
    http.queue.add(MiauHttpResponse(200, sessionJson('t1')));
    await tapText(tester, 'Confirmar');
    expect(http.requests.last.uri.path, '/auth/v1/verify');
    expect(find.text('Conta Miau conectada como $emailA'), findsOneWidget);
    expect(find.text('Confirme seu e-mail'), findsNothing);
  });

  testWidgets('sign-up without session shows the confirmation state',
      (tester) async {
    final http = Replies();
    await pumpPanel(
        tester,
        MiauAccountPanel(
            account: MiauAccount(http: http.call, storage: MemoryStorage())));
    await tapText(tester, 'Criar conta');
    await tester.enterText(find.byKey(const Key('campo-email')), emailA);
    await tester.enterText(find.byKey(const Key('campo-password')), 'x1y2z3');
    http.add(200, {'id': userA, 'email': emailA});
    await tapText(tester, 'Confirmar');
    expect(find.text('Confirme seu e-mail'), findsOneWidget);
    expect(find.text('Confirme seu e-mail para concluir o cadastro.'),
        findsOneWidget);
  });

  testWidgets('password recovery is hidden by default', (tester) async {
    await pumpPanel(tester,
        MiauAccountPanel(account: MiauAccount(storage: MemoryStorage())));
    expect(find.text('Esqueci minha senha'), findsNothing);
    expect(find.text('Continuar com Google'), findsNothing);
    expect(find.textContaining('não está habilitado'), findsOneWidget);
    expect(find.textContaining('indisponíveis'), findsOneWidget);
  });

  testWidgets('password recovery by code when enabled', (tester) async {
    final http = Replies();
    final storage = MemoryStorage();
    await pumpPanel(
        tester,
        MiauAccountPanel(
            account: MiauAccount(http: http.call, storage: storage),
            passwordRecoveryEnabled: true));
    await tapText(tester, 'Esqueci minha senha');
    await tester.enterText(find.byKey(const Key('campo-email')), emailA);
    http.add(200, {});
    await tapText(tester, 'Enviar código');
    expect(http.requests.last.uri.path, '/auth/v1/recover');
    await tester.enterText(find.byKey(const Key('campo-code')), '654321');
    await tester.enterText(
        find.byKey(const Key('campo-password')), 'nova-senha-ficticia');
    http.queue.add(MiauHttpResponse(200, sessionJson('rec')));
    http.add(200, {'id': userA});
    http.queue.add(MiauHttpResponse(200, sessionJson('fresh')));
    await tapText(tester, 'Alterar senha');
    expect(http.requests.map((r) => r.uri.path).toList(), [
      '/auth/v1/recover',
      '/auth/v1/verify',
      '/auth/v1/user',
      '/auth/v1/token',
    ]);
    expect(http.requests[2].headers['Authorization'], 'Bearer rec');
    expect(http.requests.last.uri.queryParameters['grant_type'], 'password');
    expect(jsonDecode(http.requests.last.body!),
        {'email': emailA, 'password': 'nova-senha-ficticia'});
    final stored =
        jsonDecode(storage.values['miau_remedios_account_v1']!) as Map;
    expect(stored['access_token'], 'fresh');
    expect(http.queue, isEmpty);
    expect(find.text('Senha alterada. Conta Miau conectada.'), findsOneWidget);
    expect(find.text('Conta Miau conectada como $emailA'), findsOneWidget);
  });

  group('sync controls', () {
    late FakeBackupServer server;
    late FakeDevice phone;
    late FakeDevice other;

    setUp(() async {
      server = FakeBackupServer();
      final key = await HealthEnvelope.newKey();
      final code = await HealthRecoveryKey.encode(key);
      final start = legacyBackup(medications: {
        1: {'name': 'Remédio Fictício', 'stockRemaining': 10}
      });
      phone = FakeDevice(server, userA, key, start);
      other = FakeDevice(server, userA, key, start);
      await phone.unlock(code);
      await other.unlock(code);
      phone.storage.values['miau_remedios_account_v1'] = sessionJson('t1');
    });

    MiauAccountPanel panel() => MiauAccountPanel(
          account: MiauAccount(
              storage: phone.storage,
              http: (_) async => fail('sem rede nos testes')),
          readLocal: () => phone.local,
          restoreLocal: (data) async => phone.local = data,
          cloudEnabled: true,
          syncServiceFactory: () async => phone.service,
        );

    /// Lets real async work (encryption) finish, then waits for [finder].
    Future<void> waitFor(WidgetTester tester, Finder finder) async {
      for (var i = 0; i < 200 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(finder, findsWidgets);
      await tester.pump(const Duration(milliseconds: 500));
    }

    Future<void> tapAndWait(
        WidgetTester tester, String text, Finder expected) async {
      final target = find.text(text).last;
      await tester.ensureVisible(target);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(target);
      await waitFor(tester, expected);
    }

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: panel())),
      ));
      await waitFor(tester, find.text('Conta e backup'));
      await tester.tap(find.text('Conta e backup'));
      await waitFor(tester, find.text('Fazer backup agora'));
    }

    testWidgets('first backup asks for confirmation and shows last sync',
        (tester) async {
      await open(tester);
      expect(
          find.text('Ainda não sincronizado neste aparelho.'), findsOneWidget);
      expect(find.text('Conta Miau conectada como $emailA'), findsOneWidget);
      await tapAndWait(
          tester, 'Fazer backup agora', find.text('Criar backup?'));
      await tapAndWait(tester, 'Criar backup', find.text('Backup enviado.'));
      expect(
          find.textContaining(
              'Última sincronização neste aparelho: 14/12/2026'),
          findsOneWidget);
      expect(server.row(userA)['revision'], 1);
    });

    testWidgets('conflicts are resolved item by item before applying',
        (tester) async {
      await tester.runAsync(() async {
        await phone.service.synchronize(allowFirstUpload: true);
        await other.vault.saveCheckpoint(
            (await other.repository.read())!, DateTime.utc(2026, 12, 14));
        other.local = legacyBackup(medications: {
          1: {'name': 'Remédio Fictício', 'stockRemaining': 2}
        });
        await other.service.synchronize();
      });
      phone.local = legacyBackup(medications: {
        1: {'name': 'Remédio Fictício', 'stockRemaining': 8}
      });
      await open(tester);
      await tapAndWait(
          tester, 'Sincronizar e revisar', find.text('Revisar sincronização'));
      expect(find.text('Conflitos (1)'), findsOneWidget);
      final apply = find.widgetWithText(FilledButton, 'Escolha 1 item(ns)');
      expect(tester.widget<FilledButton>(apply).onPressed, isNull);
      await tester.tap(find.byKey(const Key('medications/1:keepRemote')));
      await tester.pump();
      expect(find.textContaining('Estoque alterado em 1 medicamento'),
          findsOneWidget);
      await tapAndWait(tester, 'Aplicar alterações e sincronizar',
          find.textContaining('Sincronização aplicada'));
      expect((phone.local['medications'] as List).single['stockRemaining'], 2);
      expect(find.text('Finalizar'), findsOneWidget);
      expect(find.text('Recuperar cópia anterior'), findsOneWidget);
    });

    testWidgets('restore shows a preview of what will change', (tester) async {
      await tester.runAsync(() async {
        await other.service.synchronize(allowFirstUpload: true);
      });
      phone.local = legacyBackup();
      await open(tester);
      await tapAndWait(tester, 'Restaurar backup',
          find.textContaining('Medicamentos: 1 adicionado.'));
      await tapAndWait(tester, 'Cancelar', find.text('Restaurar backup'));
      expect(phone.local, legacyBackup());
    });
  });

  testWidgets('review page with no conflicts can be applied directly',
      (tester) async {
    final key = await HealthEnvelope.newKey();
    final device = FakeDevice(FakeBackupServer(), userA, key, legacyBackup());
    await tester.runAsync(() async {
      await device.unlock(await HealthRecoveryKey.encode(key));
    });
    late HealthSyncReview review;
    await tester.runAsync(() async {
      review = await device.service.prepareReview(allowFirstUpload: true);
    });
    Map<String, HealthConflictChoice>? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => HealthSyncReviewPage(review: review))),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ainda não há backup'), findsOneWidget);
    await tester.tap(find.text('Aplicar alterações e sincronizar'));
    await tester.pumpAndSettle();
    expect(result, isEmpty);
  });
}
