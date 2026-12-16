import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remedios_da_clara/miau_account.dart';
import 'package:remedios_da_clara/miau_http.dart';
import 'package:remedios_da_clara/miau_oauth_client.dart';

const email = 'pessoa@example.invalid';
final redirect =
    Uri.parse('https://miau-conta.vercel.app/callback/miau-remedios');
const uid = '00000000-0000-4000-8000-000000000001';

MiauHttpResponse reply(Map<String, dynamic> body) =>
    MiauHttpResponse(200, jsonEncode(body));

MiauOAuthClient client(MiauHttp http, {DateTime Function()? clock}) =>
    MiauOAuthClient(http,
        clientId: 'test-public-client',
        redirectUri: redirect,
        projectUrl: Uri.parse('https://project.example.invalid'),
        publishableKey: 'test-public-key',
        now: clock);

Uri callback(MiauOAuthAttempt attempt, {String? state}) =>
    redirect.replace(queryParameters: {
      'code': 'test-code',
      'state': state ?? attempt.authorizationUri.queryParameters['state']!,
    });

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('PKCE, validated identity, persistence and app-local logout', () async {
    var count = 0;
    late MiauOAuthAttempt attempt;
    final oauth = client((request) async {
      count++;
      if (request.uri.path.endsWith('/token')) {
        final form = Uri.splitQueryString(request.body!);
        expect(form['client_id'], 'test-public-client');
        expect(form.containsKey('client_secret'), isFalse);
        expect(request.headers['Content-Type'],
            'application/x-www-form-urlencoded');
        final verifier = form['code_verifier']!;
        expect(
            base64Url
                .encode(sha256.convert(ascii.encode(verifier)).bytes)
                .replaceAll('=', ''),
            attempt.authorizationUri.queryParameters['code_challenge']);
        return reply({
          'access_token': 'access',
          'refresh_token': 'refresh',
          'expires_in': 3600,
          'token_type': 'bearer'
        });
      }
      expect(request.uri.path, '/auth/v1/oauth/userinfo');
      expect(request.headers['Authorization'], 'Bearer access');
      return reply({
        'sub': uid,
        'email': email,
        'email_verified': true,
        'name': 'Pessoa'
      });
    });
    const storage = FlutterSecureStorage();
    final account = MiauAccount(storage: storage, oauth: oauth);
    final auth = await account.beginOAuth();
    final raw = await storage.read(key: 'miau_remedios_oauth_pending_v1');
    attempt = oauth.restorePending(jsonDecode(raw!));
    expect(auth, attempt.authorizationUri);
    expect(auth.queryParameters['code_challenge_method'], 'S256');
    await account.completeOAuth(callback(attempt));
    expect(account.userId, uid);
    expect(account.email, email);
    expect(account.displayName, 'Pessoa');
    expect(account.oauthSession, isTrue);
    expect(count, 2);
    final restored = MiauAccount(storage: storage, oauth: oauth);
    await restored.load();
    expect(restored.userId, uid);
    await expectLater(restored.completeOAuth(callback(attempt)),
        throwsA(isA<MiauAuthFailure>()));
    expect(count, 2);
    await restored.signOut();
    expect(restored.signedIn, isFalse);
    expect(await storage.read(key: 'miau_remedios_account_v1'), isNull);
  });

  test('OAuth rejects wrong state, other app callback and expired attempt',
      () async {
    var now = DateTime.utc(2026);
    final oauth =
        client((_) async => fail('No network expected'), clock: () => now);
    final wrong = oauth.begin();
    await expectLater(oauth.complete(wrong, callback(wrong, state: 'bad')),
        throwsA(isA<MiauOAuthFailure>()));
    final other = oauth.begin();
    await expectLater(
        oauth.complete(
            other, callback(other).replace(path: '/callback/miauboxd')),
        throwsA(isA<MiauOAuthFailure>()));
    final expired = oauth.begin();
    now = now.add(const Duration(minutes: 11));
    await expectLater(oauth.complete(expired, callback(expired)),
        throwsA(isA<MiauOAuthFailure>()));
  });

  test('OAuth rejects an unverified e-mail', () async {
    final oauth = client((request) async => request.method == 'POST'
        ? reply({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_in': 3600,
            'token_type': 'bearer'
          })
        : reply({'sub': uid, 'email': email, 'email_verified': false}));
    final attempt = oauth.begin();
    await expectLater(oauth.complete(attempt, callback(attempt)),
        throwsA(isA<MiauOAuthFailure>()));
  });

  test('confirmation resend cooldown persists across restarts', () async {
    var now = DateTime.utc(2026);
    var count = 0;
    Future<MiauHttpResponse> send(MiauHttpRequest request) async {
      count++;
      return reply({'id': uid, 'email': email});
    }

    const storage = FlutterSecureStorage();
    final account = MiauAccount(storage: storage, http: send, clock: () => now);
    expect(await account.signUp(email, 'test-password'),
        MiauSignUpResult.confirmationPending);
    final restored =
        MiauAccount(storage: storage, http: send, clock: () => now);
    await restored.load();
    expect(restored.confirmationResendRemaining, const Duration(seconds: 60));
    await expectLater(
        restored.resendConfirmation(email), throwsA(isA<MiauAuthFailure>()));
    expect(count, 1);
    now = now.add(const Duration(seconds: 60));
    await restored.resendConfirmation(email);
    expect(count, 2);
  });

  test(
      'OAuth refresh uses the registered public client and validates the same user',
      () async {
    var calls = 0;
    final oauth = client((request) async {
      calls++;
      if (request.method == 'POST') {
        expect(request.uri.path, '/auth/v1/oauth/token');
        expect(Uri.splitQueryString(request.body!), {
          'grant_type': 'refresh_token',
          'client_id': 'test-public-client',
          'refresh_token': 'old',
        });
        return reply({
          'access_token': 'new',
          'refresh_token': 'rotated',
          'expires_in': 3600,
          'token_type': 'bearer'
        });
      }
      return reply({'sub': uid, 'email': email, 'email_verified': true});
    });
    final session = await oauth.refresh('old', expectedUser: uid);
    expect(session['refresh_token'], 'rotated');
    await expectLater(oauth.refresh('old', expectedUser: 'different-user'),
        throwsA(isA<MiauOAuthFailure>()));
    expect(calls, 4);
  });

  test('cancelled OAuth transaction cannot complete after returning', () async {
    final oauth = client((_) async => fail('No network expected'));
    const storage = FlutterSecureStorage();
    final account = MiauAccount(storage: storage, oauth: oauth);
    final authorization = await account.beginOAuth();
    await account.cancelOAuth();
    final returned = redirect.replace(queryParameters: {
      'code': 'test-code',
      'state': authorization.queryParameters['state']!,
    });
    await expectLater(
        account.completeOAuth(returned), throwsA(isA<MiauAuthFailure>()));
    expect(account.signedIn, isFalse);
  });
}
