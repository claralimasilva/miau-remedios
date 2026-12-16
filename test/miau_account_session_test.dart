import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/health_cloud_repository.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_http.dart';

/// Fictitious data only. No request leaves the test process.
const userA = '00000000-0000-4000-8000-00000000000a';
const userB = '00000000-0000-4000-8000-00000000000b';
const emailA = 'pessoa.ficticia@example.invalid';

class FakeHttp {
  final requests = <MiauHttpRequest>[];
  final List<FutureOr<MiauHttpResponse> Function(MiauHttpRequest)> _queue = [];

  void reply(int status, [Object? body]) => _queue.add(
      (_) => MiauHttpResponse(status, body == null ? '' : jsonEncode(body)));

  void replyWith(FutureOr<MiauHttpResponse> Function(MiauHttpRequest) h) =>
      _queue.add(h);

  void failNetwork() => _queue.add((_) => throw Exception('rede indisponível'));

  Future<MiauHttpResponse> call(MiauHttpRequest request) async {
    requests.add(request);
    if (_queue.isEmpty) fail('Requisição inesperada: ${request.uri.path}');
    return _queue.removeAt(0)(request);
  }

  Map<String, dynamic> bodyOf(int index) =>
      jsonDecode(requests[index].body!) as Map<String, dynamic>;
}

Map<String, dynamic> session(String token,
        {String user = userA, int? expiresAt, int expiresIn = 3600}) =>
    {
      'access_token': token,
      'refresh_token': 'refresh-$token',
      'expires_in': expiresIn,
      if (expiresAt != null) 'expires_at': expiresAt,
      'token_type': 'bearer',
      'user': {'id': user, 'email': emailA},
    };

void main() {
  late FakeHttp http;
  late DateTime now;
  late FlutterSecureStorage storage;
  MiauAccount account() =>
      MiauAccount(http: http.call, storage: storage, clock: () => now);
  int epoch(DateTime at) => at.millisecondsSinceEpoch ~/ 1000;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    storage = const FlutterSecureStorage();
    http = FakeHttp();
    now = DateTime.utc(2026, 12, 14, 12);
  });

  Future<MiauAccount> signedIn({int expiresInSeconds = 3600}) async {
    final miau = account();
    http.reply(200, session('t1', expiresAt: epoch(now) + expiresInSeconds));
    await miau.signIn(' $emailA ', 'senha-ficticia');
    return miau;
  }

  test('sign in stores the session and shows the connected account', () async {
    final miau = await signedIn();
    expect(http.requests.single.uri.path, '/auth/v1/token');
    expect(http.requests.single.uri.queryParameters['grant_type'], 'password');
    expect(http.bodyOf(0)['email'], emailA);
    expect(miau.email, emailA);
    expect(miau.userId, userA);
    final reloaded = account();
    await reloaded.load();
    expect(reloaded.userId, userA);
    expect(
        reloaded.expiresAt,
        DateTime.fromMillisecondsSinceEpoch((epoch(now) + 3600) * 1000,
            isUtc: true));
  });

  test('expires_at is derived from expires_in when absent', () async {
    final miau = account();
    http.reply(200, session('t1', expiresIn: 120));
    await miau.signIn(emailA, 'x');
    expect(miau.expiresAt, now.add(const Duration(seconds: 120)));
  });

  test('corrupt stored session is discarded without touching other data',
      () async {
    FlutterSecureStorage.setMockInitialValues({
      'miau_remedios_account_v1': '{not json',
      'miau_health_key_v1_$userA': 'chave',
    });
    final miau = account();
    await miau.load();
    expect(miau.signedIn, isFalse);
    expect(await storage.read(key: 'miau_remedios_account_v1'), isNull);
    expect(await storage.read(key: 'miau_health_key_v1_$userA'), 'chave');
  });

  group('session refresh', () {
    test('does not refresh a token far from expiry', () async {
      final miau = await signedIn();
      http.reply(200, []);
      await miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      expect(http.requests.length, 2);
      expect(http.requests.last.headers['Authorization'], 'Bearer t1');
    });

    test('refreshes proactively before expires_at', () async {
      final miau = await signedIn(expiresInSeconds: 30);
      http.reply(200, session('t2', expiresAt: epoch(now) + 3600));
      http.reply(200, []);
      await miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      final refresh = http.requests[1];
      expect(refresh.uri.path, '/auth/v1/token');
      expect(refresh.uri.queryParameters['grant_type'], 'refresh_token');
      expect(http.bodyOf(1), {'refresh_token': 'refresh-t1'});
      expect(refresh.headers.containsKey('Authorization'), isFalse);
      expect(http.requests[2].headers['Authorization'], 'Bearer t2');
      final reloaded = account();
      await reloaded.load();
      expect(reloaded.expiresAt!.isAfter(now.add(const Duration(minutes: 30))),
          isTrue);
    });

    test('retries once after 401 with a renewed token', () async {
      final miau = await signedIn();
      http.reply(401, {'message': 'JWT expired'});
      http.reply(200, session('t2', expiresAt: epoch(now) + 3600));
      http.reply(200, [
        {'ok': true}
      ]);
      final response =
          await miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      expect(response.statusCode, 200);
      expect(http.requests.map((r) => r.uri.path), [
        '/auth/v1/token',
        '/rest/v1/miau_backups',
        '/auth/v1/token',
        '/rest/v1/miau_backups',
      ]);
      expect(http.requests.last.headers['Authorization'], 'Bearer t2');
    });

    test('does not retry a request under a different account', () async {
      final miau = await signedIn();
      final gate = Completer<MiauHttpResponse>();
      http.replyWith((_) => gate.future);
      final request = miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      final assertion =
          expectLater(request, throwsA(isA<MiauSessionExpired>()));
      await Future<void>.delayed(Duration.zero);
      http.reply(200, session('other', user: userB));
      await miau.signIn('other@example.invalid', 'senha-ficticia');
      gate.complete(MiauHttpResponse(401, '{}'));
      await assertion;
      expect(http.requests, hasLength(3));
      expect(miau.userId, userB);
    });

    test('a second 401 is returned, not retried again', () async {
      final miau = await signedIn();
      http.reply(401);
      http.reply(200, session('t2', expiresAt: epoch(now) + 3600));
      http.reply(401);
      final response =
          await miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      expect(response.statusCode, 401);
      expect(http.requests.length, 4);
      expect(miau.signedIn, isTrue);
    });

    test('concurrent callers share one refresh (single-use tokens)', () async {
      final miau = await signedIn(expiresInSeconds: 10);
      final gate = Completer<MiauHttpResponse>();
      http.replyWith((_) => gate.future);
      http.reply(200, []);
      http.reply(200, []);
      final a = miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      final b = miau.authorizedRequest('GET', '/rest/v1/miau_backups');
      await Future<void>.delayed(Duration.zero);
      gate.complete(MiauHttpResponse(
          200, jsonEncode(session('t2', expiresAt: epoch(now) + 3600))));
      await Future.wait([a, b]);
      expect(http.requests.where((r) => r.uri.path == '/auth/v1/token').length,
          2); // sign in + one refresh
    });

    test('rejected refresh token signs out locally and keeps local secrets',
        () async {
      final miau = await signedIn(expiresInSeconds: 10);
      await storage.write(key: 'miau_health_key_v1_$userA', value: 'chave');
      http.reply(400, {'error_code': 'refresh_token_not_found'});
      await expectLater(miau.authorizedRequest('GET', '/rest/v1/miau_backups'),
          throwsA(isA<MiauSessionExpired>()));
      expect(miau.signedIn, isFalse);
      expect(await storage.read(key: 'miau_remedios_account_v1'), isNull);
      expect(await storage.read(key: 'miau_health_key_v1_$userA'), 'chave');
      expect(http.requests.length, 2);
    });

    test('rejected refresh after a 401 also signs out', () async {
      final miau = await signedIn();
      http.reply(401);
      http.reply(401, {'error': 'invalid_grant'});
      await expectLater(miau.authorizedRequest('GET', '/rest/v1/miau_backups'),
          throwsA(isA<MiauSessionExpired>()));
      expect(miau.signedIn, isFalse);
    });

    test('stale refresh failure does not remove a newly signed-in session',
        () async {
      final miau = await signedIn(expiresInSeconds: 10);
      final gate = Completer<MiauHttpResponse>();
      http.replyWith((_) => gate.future);
      final refresh = miau.refreshSession();
      await Future<void>.delayed(Duration.zero);
      http.reply(200, session('new', user: userB));
      await miau.signIn(emailA, 'senha-ficticia');
      gate.complete(MiauHttpResponse(401, '{}'));
      await refresh;
      expect(miau.userId, userB);
    });

    test('network failure during refresh keeps the session', () async {
      final miau = await signedIn(expiresInSeconds: 10);
      http.failNetwork();
      await expectLater(
          miau.refreshSession(),
          throwsA(isA<MiauAuthFailure>()
              .having((e) => e.code, 'code', 'network')
              .having((e) => e.toString(), 'message',
                  isNot(contains('rede indisponível')))));
      expect(miau.signedIn, isTrue);
      http.reply(503);
      await expectLater(miau.refreshSession(), throwsA(isA<MiauAuthFailure>()));
      expect(miau.signedIn, isTrue);
    });

    test('refresh that returns another user is rejected', () async {
      final miau = await signedIn(expiresInSeconds: 10);
      http.reply(200, session('t2', user: userB, expiresAt: epoch(now) + 3600));
      await expectLater(
          miau.refreshSession(), throwsA(isA<MiauSessionExpired>()));
      expect(miau.signedIn, isFalse);
    });
  });

  group('backup transport', () {
    test('retries after 401 and scopes requests to the account', () async {
      final miau = await signedIn();
      var checks = 0;
      final request = miau.backupTransport(
          accountId: userA, checkAccess: () async => checks++);
      http.reply(401);
      http.reply(200, session('t2', expiresAt: epoch(now) + 3600));
      http.reply(200, [
        {'revision': 1}
      ]);
      final rows = await request(
          'GET', {'user_id': 'eq.$userA', 'app_id': 'eq.miau-remedios'}, null);
      expect(rows.single['revision'], 1);
      expect(checks, 4);
      final last = http.requests.last;
      expect(last.uri.path, '/rest/v1/miau_backups');
      expect(last.uri.queryParameters['user_id'], 'eq.$userA');
      expect(last.headers['Prefer'], 'return=representation');
      expect(last.headers['Authorization'], 'Bearer t2');
    });

    test('revoked consent prevents retry after a token refresh', () async {
      final miau = await signedIn();
      var allowed = true;
      final request = miau.backupTransport(
          accountId: userA,
          checkAccess: () async {
            if (!allowed) throw StateError('bloqueado');
          });
      http.reply(401);
      http.replyWith((_) {
        allowed = false;
        return MiauHttpResponse(200, jsonEncode(session('t2')));
      });
      await expectLater(request('GET', {}, null), throwsStateError);
      expect(http.requests, hasLength(3));
    });

    test('revoked consent discards a response already in flight', () async {
      final miau = await signedIn();
      var allowed = true;
      final request = miau.backupTransport(
          accountId: userA,
          checkAccess: () async {
            if (!allowed) throw StateError('bloqueado');
          });
      http.replyWith((_) {
        allowed = false;
        return MiauHttpResponse(200, '[]');
      });
      await expectLater(request('GET', {}, null), throwsStateError);
      expect(http.requests, hasLength(2));
    });

    test('maps 409 to a conflict and refuses after an access check fails',
        () async {
      final miau = await signedIn();
      var allowed = true;
      final request = miau.backupTransport(
          accountId: userA,
          checkAccess: () async {
            if (!allowed) throw StateError('bloqueado');
          });
      http.reply(409);
      await expectLater(request('POST', {}, {'payload': {}}),
          throwsA(isA<HealthCloudConflict>()));
      allowed = false;
      await expectLater(request('GET', {}, null), throwsStateError);
      expect(http.requests.length, 2);
    });

    test('manual backup requires consent and a recovery key', () async {
      final miau = await signedIn();
      await expectLater(miau.healthRepository(), throwsStateError);
      expect(http.requests.length, 1);
      await miau.vault().createRecoveryCode();
      await expectLater(miau.healthRepository(), throwsStateError);
      await miau.vault().accept();
      final repository = await miau.healthRepository();
      expect(repository, isA<HealthCloudRepository>());
      http.reply(200, []);
      expect(await repository.read(), isNull);
      expect(http.requests.last.uri.path, '/rest/v1/miau_backups');
      expect(
          http.requests.last.uri.queryParameters['app_id'], 'eq.miau-remedios');
      await miau.vault().revoke();
      await expectLater(repository.read(), throwsStateError);
      expect(http.requests.length, 2);
    });
  });

  group('e-mail confirmation', () {
    test('sign-up without session waits for confirmation', () async {
      final miau = account();
      http.reply(200, {'id': userA, 'email': emailA});
      expect(await miau.signUp(emailA, 'senha-ficticia'),
          MiauSignUpResult.confirmationPending);
      expect(miau.signedIn, isFalse);
      expect(miau.pendingConfirmationEmail, emailA);
      final reloaded = account();
      await reloaded.load();
      expect(reloaded.pendingConfirmationEmail, emailA);

      // The resend guard survives a restart and must not hit the network.
      expect(reloaded.confirmationResendRemaining, const Duration(seconds: 60));
      await expectLater(
          reloaded.resendConfirmation(emailA), throwsA(isA<MiauAuthFailure>()));
      expect(http.requests.length, 1);
      now = now.add(const Duration(seconds: 60));

      http.reply(200, {});
      await reloaded.resendConfirmation(emailA);
      expect(http.requests.last.uri.path, '/auth/v1/resend');
      expect(http.bodyOf(1), {'email': emailA, 'type': 'signup'});

      http.reply(200, session('t1'));
      await reloaded.confirmEmail(emailA, ' 123456 ');
      expect(http.requests.last.uri.path, '/auth/v1/verify');
      expect(http.bodyOf(2),
          {'type': 'email', 'email': emailA, 'token': '123456'});
      expect(reloaded.signedIn, isTrue);
      expect(reloaded.pendingConfirmationEmail, isNull);
      expect(await storage.read(key: 'miau_remedios_pending_email_v1'), isNull);
    });

    test('sign-up with immediate session connects', () async {
      final miau = account();
      http.reply(200, session('t1'));
      expect(await miau.signUp(emailA, 'x'), MiauSignUpResult.connected);
      expect(miau.email, emailA);
    });

    test('unconfirmed sign in becomes a pending confirmation', () async {
      final miau = account();
      http.reply(400, {'error_code': 'email_not_confirmed'});
      await expectLater(
          miau.signIn(emailA, 'x'), throwsA(isA<MiauEmailNotConfirmed>()));
      expect(miau.pendingConfirmationEmail, emailA);
      await miau.cancelPendingConfirmation();
      expect(miau.pendingConfirmationEmail, isNull);
    });

    test('invalid codes are rejected without a request', () async {
      final miau = account();
      await expectLater(
          miau.confirmEmail(emailA, '12ab'), throwsA(isA<MiauAuthFailure>()));
      expect(http.requests, isEmpty);
    });

    test('server errors become safe Portuguese messages', () async {
      final miau = account();
      http.reply(400, {'error_code': 'invalid_credentials', 'msg': emailA});
      await expectLater(
          miau.signIn(emailA, 'x'),
          throwsA(isA<MiauAuthFailure>()
              .having(
                  (e) => e.message, 'message', 'E-mail ou senha incorretos.')
              .having((e) => e.toString(), 'text', isNot(contains('@')))));
      http.reply(429, '<html>');
      await expectLater(
          miau.signIn(emailA, 'x'),
          throwsA(isA<MiauAuthFailure>().having(
              (e) => e.message, 'message', contains('Muitas tentativas'))));
    });
  });

  group('password recovery by code', () {
    test('entry point stays hidden until the template is confirmed', () {
      expect(passwordRecoveryByCodeEnabled, isFalse);
    });

    test('recover, verify the code, then set a new password', () async {
      final miau = account();
      http.reply(200, {});
      await miau.requestPasswordRecovery(' $emailA ');
      expect(http.requests[0].uri.path, '/auth/v1/recover');
      expect(http.bodyOf(0), {'email': emailA});

      http.reply(200, session('rec', expiresAt: epoch(now) + 3600));
      await miau.verifyRecoveryCode(emailA, '654321');
      expect(http.requests[1].uri.path, '/auth/v1/verify');
      expect(http.bodyOf(1),
          {'type': 'recovery', 'email': emailA, 'token': '654321'});
      expect(miau.signedIn, isTrue);

      http.reply(200, {'id': userA, 'email': emailA});
      await miau.updatePassword('nova-senha-ficticia');
      final update = http.requests[2];
      expect(update.method, 'PUT');
      expect(update.uri.path, '/auth/v1/user');
      expect(update.headers['Authorization'], 'Bearer rec');
      expect(http.bodyOf(2), {'password': 'nova-senha-ficticia'});
    });

    test('recovery persists only a fresh password login', () async {
      final miau = account();
      http.reply(200, session('rec'));
      http.reply(200, {'id': userA, 'email': emailA});
      http.reply(200, session('new'));
      await miau.recoverPassword(emailA, '654321', 'nova-senha');
      expect(http.requests[1].headers['Authorization'], 'Bearer rec');
      expect(http.requests[2].uri.queryParameters['grant_type'], 'password');
      expect(http.bodyOf(2)['password'], 'nova-senha');
      final stored =
          jsonDecode((await storage.read(key: 'miau_remedios_account_v1'))!)
              as Map;
      expect(stored['access_token'], 'new');
    });

    test('failed password change does not persist recovery session', () async {
      final miau = account();
      http.reply(200, session('rec'));
      http.reply(422, {'code': 'weak_password'});
      await expectLater(
          miau.recoverPassword(emailA, '654321', 'nova-senha'),
          throwsA(isA<MiauAuthFailure>()
              .having((e) => e.code, 'code', 'weak_password')));
      expect(miau.signedIn, isFalse);
      expect(await storage.read(key: 'miau_remedios_account_v1'), isNull);
    });

    test('wrong recovery account is rejected before updating password',
        () async {
      final miau = account();
      final wrong = session('rec');
      wrong['user'] = {'id': userB, 'email': 'other@example.invalid'};
      http.reply(200, wrong);
      await expectLater(miau.recoverPassword(emailA, '654321', 'nova-senha'),
          throwsA(isA<MiauAuthFailure>()));
      expect(http.requests, hasLength(1));
      expect(miau.signedIn, isFalse);
    });

    test('expired code and weak password report clear errors', () async {
      final miau = account();
      http.reply(403, {'error_code': 'otp_expired'});
      await expectLater(
          miau.verifyRecoveryCode(emailA, '654321'),
          throwsA(isA<MiauAuthFailure>()
              .having((e) => e.message, 'message', contains('expirado'))));
      expect(miau.signedIn, isFalse);
      await expectLater(
          miau.updatePassword('123'), throwsA(isA<MiauAuthFailure>()));
      http.reply(200, session('t1', expiresAt: epoch(now) + 3600));
      await miau.signIn(emailA, 'x');
      http.reply(422, {'error_code': 'same_password'});
      await expectLater(
          miau.updatePassword('mesma-senha'),
          throwsA(isA<MiauAuthFailure>()
              .having((e) => e.message, 'message', contains('diferente'))));
    });
  });

  test('account deletion rejects reauthentication for another user', () async {
    final miau = await signedIn();
    http.reply(200, session('wrong', user: userB));
    await expectLater(miau.deleteAccount('senha-ficticia'),
        throwsA(isA<MiauSessionExpired>()));
    expect(http.requests, hasLength(2));
    expect(miau.userId, userA);
  });

  test('late deletion response preserves a new account session', () async {
    final miau = await signedIn();
    final gate = Completer<MiauHttpResponse>();
    final sent = Completer<void>();
    http.reply(200, session('reauth'));
    http.replyWith((_) {
      sent.complete();
      return gate.future;
    });
    final deletion = miau.deleteAccount('senha-ficticia');
    await sent.future;
    http.reply(200, session('new', user: userB));
    await miau.signIn('other@example.invalid', 'senha-ficticia');
    gate.complete(MiauHttpResponse(200, '{"deleted":true}'));
    await deletion;
    expect(miau.userId, userB);
  });

  test('sign out keeps local health secrets', () async {
    final miau = await signedIn();
    await storage.write(key: 'miau_health_key_v1_$userA', value: 'chave');
    await miau.signOut();
    expect(miau.signedIn, isFalse);
    expect(await storage.read(key: 'miau_health_key_v1_$userA'), 'chave');
  });
}
