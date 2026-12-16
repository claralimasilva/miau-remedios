import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'health_cloud_repository.dart';
import 'health_consent.dart';
import 'health_gateway_repository.dart';
import 'health_vault.dart';
import 'miau_http.dart';
import 'miau_oauth_client.dart';

/// Password recovery by code depends on the shared Supabase "Reset password"
/// e-mail template containing `{{ .Token }}`. That template is shared with
/// other Miau apps and must not be changed from here: keep the entry point
/// hidden until Clara confirms the template.
const passwordRecoveryByCodeEnabled =
    bool.fromEnvironment('MIAU_PASSWORD_RECOVERY_CODE', defaultValue: false);

/// A user-facing, data-free failure. [message] is safe to show and never
/// contains e-mails, tokens or server text.
class MiauAuthFailure implements Exception {
  const MiauAuthFailure(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// The refresh token was rejected. The session was removed from this device;
/// local medication data and the encryption key were kept.
class MiauSessionExpired extends MiauAuthFailure {
  const MiauSessionExpired()
      : super('Sua sessão expirou. Entre novamente. '
            'Os dados deste aparelho foram mantidos.');
}

class MiauEmailNotConfirmed extends MiauAuthFailure {
  const MiauEmailNotConfirmed()
      : super('Confirme seu e-mail antes de entrar.',
            code: 'email_not_confirmed');
}

enum MiauSignUpResult { connected, confirmationPending }

/// Conta Miau authentication over the Supabase Auth REST API.
/// Health data transport stays gated by [healthProtectionsValidated].
class MiauAccount {
  MiauAccount({
    MiauHttp? http,
    FlutterSecureStorage? storage,
    DateTime Function()? clock,
    MiauOAuthClient? oauth,
  })  : http = http ?? sendMiauHttp,
        storage = storage ?? const FlutterSecureStorage(),
        clock = clock ?? DateTime.now,
        _oauthOverride = oauth;

  /// Release approval. Stays false until Clara explicitly approves.
  static const healthCloudEnabled = false;

  /// Manual encrypted backups use the existing owner-scoped cloud table.
  /// The experimental gateway and automatic sync remain separately gated.
  static const manualHealthBackupEnabled = true;
  static bool get manualHealthBackupAvailable =>
      _stagingRequested ? stagingConfigured : manualHealthBackupEnabled;

  /// Debug health transfers require an explicitly separate test project.
  /// An incomplete debug configuration must never fall back to production.
  static const _testOrigin = String.fromEnvironment('MIAU_HEALTH_TEST_ORIGIN');
  static const _testKey = String.fromEnvironment('MIAU_HEALTH_TEST_KEY');

  static bool get _stagingRequested => kDebugMode && healthCloudDebugDefine;

  static bool get stagingConfigured {
    final uri = Uri.tryParse(_testOrigin);
    return _stagingRequested &&
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.endsWith('.supabase.co') &&
        uri.host != Uri.parse(origin).host &&
        uri.userInfo.isEmpty &&
        !uri.hasPort &&
        (uri.path.isEmpty || uri.path == '/') &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        _testKey.startsWith('sb_publishable_');
  }

  static bool get healthProtectionsValidated => healthProtectionsValidatedFor(
        releaseApproved: healthCloudEnabled,
        debugDefine: stagingConfigured,
        debugMode: kDebugMode,
        releaseMode: kReleaseMode,
        profileMode: kProfileMode,
      );

  static const origin = 'https://gpdlrimrskohvgcanuod.supabase.co';
  static const _key = 'sb_publishable_s_rss8MaInl5RhnhbaltRQ_ey0oqBMM';
  static String get _storageSuffix => _stagingRequested
      ? '_test_${stagingConfigured ? Uri.parse(_testOrigin).host : 'invalid'}'
      : '';
  static String get _sessionKey => 'miau_remedios_account_v1$_storageSuffix';
  static String get _pendingKey =>
      'miau_remedios_pending_email_v1$_storageSuffix';
  static String get _activeOrigin =>
      stagingConfigured ? 'https://${Uri.parse(_testOrigin).host}' : origin;

  /// Refresh this long before the access token expires.
  static const refreshMargin = Duration(seconds: 60);

  final MiauHttp http;
  final FlutterSecureStorage storage;
  final DateTime Function() clock;

  // Public client IDs are specific to each app. Never reuse Miauboxd's ID.
  static const _oauthEnabled = bool.fromEnvironment('MIAU_OAUTH_ENABLED');
  static const _oauthClientId = String.fromEnvironment('MIAU_OAUTH_CLIENT_ID');
  static const oauthRedirect =
      'https://miau-conta.vercel.app/callback/miau-remedios';
  static const _oauthPendingKey = 'miau_remedios_oauth_pending_v1';
  static const _resendKey = 'miau_remedios_confirmation_resend_v1';
  static const _resendInterval = Duration(seconds: 60);
  static final shared = MiauAccount();

  final MiauOAuthClient? _oauthOverride;
  late final MiauOAuthClient? oauth = _oauthOverride ??
      (_oauthEnabled &&
              _oauthClientId.isNotEmpty &&
              !kIsWeb &&
              defaultTargetPlatform == TargetPlatform.android &&
              !_stagingRequested
          ? MiauOAuthClient(http,
              clientId: _oauthClientId,
              redirectUri: Uri.parse(oauthRedirect),
              projectUrl: Uri.parse(origin),
              publishableKey: _key,
              now: clock)
          : null);
  bool get oauthAvailable => oauth != null;
  bool get oauthSession => _session?['oauth_client_id'] != null;
  bool _oauthCompleting = false;
  DateTime? _resendAt;
  String? get displayName {
    final metadata = (_session?['user'] as Map?)?['user_metadata'];
    if (metadata is! Map) return null;
    final name = metadata['full_name'] ?? metadata['name'];
    return name is String && name.trim().isNotEmpty ? name.trim() : null;
  }

  Future<Uri> beginOAuth() async {
    final client = oauth;
    if (client == null || _oauthCompleting || signedIn) {
      throw const MiauAuthFailure('Acesso central indisponível.');
    }
    final attempt = client.begin();
    await storage.write(
        key: _oauthPendingKey,
        value: jsonEncode(client.pendingRecord(attempt)));
    return attempt.authorizationUri;
  }

  Future<void> cancelOAuth() => storage.delete(key: _oauthPendingKey);

  Future<void> completeOAuth(Uri callback) async {
    final client = oauth;
    if (client == null || _oauthCompleting || signedIn) {
      throw const MiauAuthFailure('Solicitação de acesso indisponível.');
    }
    _oauthCompleting = true;
    String? marker;
    try {
      final raw = await storage.read(key: _oauthPendingKey);
      if (raw == null) {
        throw const MiauAuthFailure('Solicitação de acesso inválida.');
      }
      final attempt = client.restorePending(jsonDecode(raw));
      marker = jsonEncode({
        'completing': attempt.authorizationUri.queryParameters['state'],
      });
      await storage.write(key: _oauthPendingKey, value: marker);
      final data = await client.complete(attempt, callback);
      if (signedIn || await storage.read(key: _oauthPendingKey) != marker) {
        throw const MiauAuthFailure('A solicitação de acesso mudou.');
      }
      await _save(data);
    } on MiauOAuthFailure catch (error) {
      throw MiauAuthFailure(error.message);
    } on FormatException {
      throw const MiauAuthFailure('Solicitação de acesso inválida.');
    } finally {
      try {
        if (marker != null &&
            await storage.read(key: _oauthPendingKey) == marker) {
          await cancelOAuth();
        }
      } finally {
        _oauthCompleting = false;
      }
    }
  }

  Duration get confirmationResendRemaining {
    final at = _resendAt;
    if (at == null) return Duration.zero;
    final remaining = at.difference(clock());
    return remaining.isNegative ? Duration.zero : remaining;
  }

  Future<void> _markResend() async {
    _resendAt = clock().add(_resendInterval);
    await storage.write(
        key: '$_resendKey$_storageSuffix', value: _resendAt!.toIso8601String());
  }

  Map<String, dynamic>? _session;
  String? _pendingEmail;
  Future<void>? _refreshing;

  String? get userId => (_session?['user'] as Map?)?['id'] as String?;
  String? get email => (_session?['user'] as Map?)?['email'] as String?;
  bool get signedIn => userId != null;

  /// E-mail of a sign-up that still awaits confirmation on this device.
  String? get pendingConfirmationEmail => _pendingEmail;

  DateTime? get expiresAt {
    final value = _session?['expires_at'];
    return value is num
        ? DateTime.fromMillisecondsSinceEpoch((value * 1000).round(),
            isUtc: true)
        : null;
  }

  HealthVault vault() {
    final id = userId;
    if (id == null) throw const MiauAuthFailure('Entre na sua Conta Miau.');
    return HealthVault(id, storage: storage);
  }

  Future<void> load() async {
    final raw = await storage.read(key: _sessionKey);
    _pendingEmail = await storage.read(key: _pendingKey);
    _resendAt = DateTime.tryParse(
        await storage.read(key: '$_resendKey$_storageSuffix') ?? '');
    if (raw == null) {
      _session = null;
      return;
    }
    try {
      final data = jsonDecode(raw);
      _session =
          data is Map<String, dynamic> && _validSession(data) ? data : null;
    } on FormatException {
      _session = null;
    }
    // A corrupt session is discarded; local data never depends on it.
    if (_session == null) await storage.delete(key: _sessionKey);
  }

  static bool _validSession(Map<String, dynamic> data) =>
      data['access_token'] is String &&
      data['refresh_token'] is String &&
      data['user'] is Map &&
      (data['user'] as Map)['id'] is String;

  Map<String, String> _headers([String? token]) => {
        'apikey': stagingConfigured ? _testKey : _key,
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Future<MiauHttpResponse> _send(String method, String path,
      {Map<String, String>? query,
      Map<String, dynamic>? body,
      String? token,
      Map<String, String> extraHeaders = const {}}) async {
    if (_stagingRequested && !stagingConfigured) {
      throw const MiauAuthFailure(
          'Configure um projeto Supabase de teste separado.');
    }
    try {
      return await http(MiauHttpRequest(
        method: method,
        uri: Uri.parse('$_activeOrigin$path')
            .replace(queryParameters: query?.isEmpty ?? true ? null : query),
        headers: {..._headers(token), ...extraHeaders},
        body: body == null ? null : jsonEncode(body),
      ));
    } on MiauAuthFailure {
      rethrow;
    } catch (_) {
      throw const MiauAuthFailure(
          'Sem conexão com a Conta Miau. Tente novamente mais tarde.',
          code: 'network');
    }
  }

  static MiauAuthFailure _failure(MiauHttpResponse response) {
    final data = response.jsonObject();
    final code =
        (data['error_code'] ?? data['code'] ?? data['error'])?.toString();
    final message = switch (code) {
      'email_not_confirmed' => null,
      'invalid_credentials' || 'invalid_grant' => 'E-mail ou senha incorretos.',
      'otp_expired' ||
      'otp_disabled' =>
        'Código inválido ou expirado. Solicite outro.',
      'over_email_send_rate_limit' ||
      'over_request_rate_limit' =>
        'Aguarde antes de tentar novamente.',
      'weak_password' => 'Escolha uma senha mais forte.',
      'same_password' => 'Escolha uma senha diferente da atual.',
      'user_already_exists' ||
      'email_exists' =>
        'Este e-mail já tem uma Conta Miau. Entre ou recupere a senha.',
      'signup_disabled' => 'Novos cadastros estão indisponíveis.',
      _ => response.statusCode == 429
          ? 'Muitas tentativas. Aguarde e tente novamente.'
          : 'Não foi possível concluir. Confira os dados e tente novamente.',
    };
    if (message == null) return const MiauEmailNotConfirmed();
    return MiauAuthFailure(message, code: code);
  }

  Future<Map<String, dynamic>> _auth(String path, Map<String, dynamic> body,
      {Map<String, String>? query}) async {
    final response =
        await _send('POST', '/auth/v1/$path', query: query, body: body);
    if (!response.ok) throw _failure(response);
    return response.jsonObject();
  }

  Future<void> _save(Map<String, dynamic> data) async {
    if (!_validSession(data)) {
      throw const MiauAuthFailure('Sessão inválida. Entre novamente.');
    }
    final copy = Map<String, dynamic>.from(data);
    if (copy['expires_at'] is! num) {
      final seconds = (copy['expires_in'] as num?) ?? 3600;
      copy['expires_at'] =
          clock().toUtc().millisecondsSinceEpoch ~/ 1000 + seconds.round();
    }
    await storage.write(key: _sessionKey, value: jsonEncode(copy));
    _session = copy;
    await _clearPending();
  }

  Future<void> _setPending(String email) async {
    await storage.write(key: _pendingKey, value: email);
    _pendingEmail = email;
  }

  Future<void> _clearPending() async {
    if (_pendingEmail == null) return;
    await storage.delete(key: _pendingKey);
    await storage.delete(key: '$_resendKey$_storageSuffix');
    _pendingEmail = null;
    _resendAt = null;
  }

  /// Forget a pending confirmation on this device (does not touch the server).
  Future<void> cancelPendingConfirmation() => _clearPending();

  Future<void> signIn(String email, String password) async {
    await cancelOAuth();
    final address = email.trim();
    try {
      await _save(await _auth('token', {'email': address, 'password': password},
          query: {'grant_type': 'password'}));
    } on MiauEmailNotConfirmed {
      await _setPending(address);
      rethrow;
    }
  }

  /// Returns [MiauSignUpResult.confirmationPending] when the project requires
  /// e-mail confirmation: no session exists yet.
  Future<MiauSignUpResult> signUp(String email, String password) async {
    await cancelOAuth();
    final address = email.trim();
    final data =
        await _auth('signup', {'email': address, 'password': password});
    if (data['access_token'] == null) {
      await _setPending(address);
      await _markResend();
      return MiauSignUpResult.confirmationPending;
    }
    await _save(data);
    return MiauSignUpResult.connected;
  }

  /// Compatibility wrapper: true when a session is active.
  Future<bool> authenticate(String email, String password,
      {required bool create}) async {
    if (create) {
      return await signUp(email, password) == MiauSignUpResult.connected;
    }
    await signIn(email, password);
    return true;
  }

  Future<void> resendConfirmation(String email) async {
    if (confirmationResendRemaining > Duration.zero) {
      throw const MiauAuthFailure('Aguarde 60 segundos antes de reenviar.');
    }
    await _markResend();
    await _auth('resend', {'email': email.trim(), 'type': 'signup'});
  }

  static final _codePattern = RegExp(r'^\d{6,10}$');

  /// Confirms a sign-up with the numeric code from the confirmation e-mail.
  Future<void> confirmEmail(String email, String code) async {
    final token = code.trim();
    if (!_codePattern.hasMatch(token)) {
      throw const MiauAuthFailure('Informe o código numérico do e-mail.');
    }
    await cancelOAuth();
    final data = await _auth(
        'verify', {'type': 'email', 'email': email.trim(), 'token': token});
    if (!_validSession(data) ||
        (data['user'] as Map)['email']?.toString().toLowerCase() !=
            email.trim().toLowerCase()) {
      throw const MiauAuthFailure('Não foi possível confirmar a identidade.');
    }
    await _save(data);
  }

  /// Sends the recovery e-mail. The server answers the same way whether the
  /// e-mail exists or not.
  Future<void> requestPasswordRecovery(String email) =>
      _auth('recover', {'email': email.trim()});

  /// Exchanges the recovery code for a session, then [updatePassword].
  Future<void> verifyRecoveryCode(String email, String code) async {
    final token = code.trim();
    if (!_codePattern.hasMatch(token)) {
      throw const MiauAuthFailure('Informe o código numérico do e-mail.');
    }
    await _save(await _auth(
        'verify', {'type': 'recovery', 'email': email.trim(), 'token': token}));
  }

  /// Complete recovery before persisting a normal session. If verification or
  /// the password update fails, the previously stored session is untouched.
  Future<void> recoverPassword(
      String email, String code, String password) async {
    final address = email.trim();
    final token = code.trim();
    if (password.length < 6) {
      throw const MiauAuthFailure('Escolha uma senha mais forte.');
    }
    if (!_codePattern.hasMatch(token)) {
      throw const MiauAuthFailure('Informe o código numérico do e-mail.');
    }
    final recovery = await _auth(
        'verify', {'type': 'recovery', 'email': address, 'token': token});
    if (!_validSession(recovery) ||
        (recovery['user'] as Map)['email']?.toString().toLowerCase() !=
            address.toLowerCase()) {
      throw const MiauAuthFailure('Sessão de recuperação inválida.');
    }
    final response = await _send('PUT', '/auth/v1/user',
        token: recovery['access_token'] as String,
        body: {'password': password});
    if (!response.ok) throw _failure(response);
    final updated = response.jsonObject();
    if (updated['id'] != (recovery['user'] as Map)['id']) {
      throw const MiauAuthFailure(
          'Não foi possível confirmar a alteração. Entre com a nova senha.');
    }
    // A password change may revoke sessions on the server. Authenticate with
    // the new password rather than retaining the temporary recovery token.
    await signIn(address, password);
  }

  Future<void> updatePassword(String password) async {
    if (password.length < 6) {
      throw const MiauAuthFailure('Escolha uma senha mais forte.');
    }
    final response = await authorizedRequest('PUT', '/auth/v1/user', body: {
      'password': password,
    });
    if (!response.ok) throw _failure(response);
  }

  /// Renews the access token. Concurrent callers share one request, because
  /// refresh tokens are single-use. A rejected refresh token signs out locally
  /// and throws [MiauSessionExpired]; network failures keep the session.
  Future<void> refreshSession() {
    return _refreshing ??= _refreshNow().whenComplete(() => _refreshing = null);
  }

  Future<void> _refreshNow() async {
    final session = _session;
    final refreshToken = session?['refresh_token'];
    final id = userId;
    if (session == null || refreshToken is! String || id == null) {
      throw const MiauAuthFailure('Entre na sua Conta Miau.');
    }
    if (session['oauth_client_id'] != null) {
      final client = oauth;
      if (client == null || client.clientId != session['oauth_client_id']) {
        throw const MiauAuthFailure(
            'Acesso central indisponível nesta versão.');
      }
      try {
        final data = await client.refresh(refreshToken, expectedUser: id);
        if (identical(_session, session)) await _save(data);
      } on MiauOAuthFailure catch (error) {
        if (identical(_session, session) &&
            const [400, 401, 403].contains(error.statusCode)) {
          await signOut();
          throw const MiauSessionExpired();
        }
        throw MiauAuthFailure(error.message);
      }
      return;
    }
    final response = await _send('POST', '/auth/v1/token',
        query: {'grant_type': 'refresh_token'},
        body: {'refresh_token': refreshToken});
    // A delayed response must never sign out a newer account.
    if (!identical(_session, session)) return;
    if (response.statusCode == 400 ||
        response.statusCode == 401 ||
        response.statusCode == 403) {
      await signOut();
      throw const MiauSessionExpired();
    }
    if (!response.ok) throw _failure(response);
    final data = response.jsonObject();
    if (!_validSession(data) || (data['user'] as Map)['id'] != id) {
      await signOut();
      throw const MiauSessionExpired();
    }
    // Ignore a result for a session that was replaced meanwhile.
    if (!identical(_session, session)) return;
    await _save(data);
  }

  Future<String> _freshToken() async {
    if (_session == null) {
      throw const MiauAuthFailure('Entre na sua Conta Miau.');
    }
    final expiry = expiresAt;
    if (expiry == null ||
        !clock().toUtc().add(refreshMargin).isBefore(expiry)) {
      await refreshSession();
    }
    final token = _session?['access_token'];
    if (token is! String) {
      throw const MiauAuthFailure('Entre na sua Conta Miau.');
    }
    return token;
  }

  /// Authenticated request with proactive refresh and one retry after 401.
  Future<MiauHttpResponse> authorizedRequest(String method, String path,
      {Map<String, String>? query,
      Map<String, dynamic>? body,
      Map<String, String> extraHeaders = const {},
      Future<void> Function()? checkAccess}) async {
    final owner = userId;
    if (owner == null) throw const MiauSessionExpired();
    final token = await _freshToken();
    if (checkAccess != null) await checkAccess();
    if (userId != owner) throw const MiauSessionExpired();
    final first = await _send(method, path,
        query: query, body: body, token: token, extraHeaders: extraHeaders);
    if (userId != owner) throw const MiauSessionExpired();
    if (first.statusCode != 401) {
      if (checkAccess != null) await checkAccess();
      if (userId != owner) throw const MiauSessionExpired();
      return first;
    }
    // Another request may already have renewed the token.
    if (_session?['access_token'] == token) await refreshSession();
    if (checkAccess != null) await checkAccess();
    final retryToken = _session?['access_token'];
    if (retryToken is! String || userId != owner) {
      throw const MiauSessionExpired();
    }
    final retry = await _send(method, path,
        query: query,
        body: body,
        token: retryToken,
        extraHeaders: extraHeaders);
    if (checkAccess != null) await checkAccess();
    if (userId != owner) throw const MiauSessionExpired();
    return retry;
  }

  Future<Map<String, dynamic>> _gatewayRequest(
    Map<String, dynamic> body, {
    required Future<void> Function() checkAccess,
  }) async {
    if (!healthProtectionsValidated || oauthSession) {
      throw StateError('Backup indisponível nesta versão.');
    }
    await checkAccess();
    final response = await authorizedRequest(
        'POST', '/functions/v1/miau-health',
        body: body, checkAccess: checkAccess);
    if (response.statusCode == 409) throw const HealthCloudConflict();
    if (!response.ok) {
      throw const MiauAuthFailure(
          'Operação de backup não autorizada ou indisponível.');
    }
    return response.jsonObject();
  }

  /// Explicit password reauthentication, after local consent was accepted.
  Future<void> enrollHealthDevice(String password) async {
    final id = userId;
    if (id == null) throw const MiauSessionExpired();
    final healthVault = HealthVault(id, storage: storage);
    if (await healthVault.readGatewayCredential() != null) {
      throw StateError('Este aparelho já possui uma autorização.');
    }
    Future<void> checkAccess() async {
      final consent = await healthVault.readConsent();
      if (userId != id || consent?.appliesTo(id) != true) {
        throw StateError('Autorize o backup neste aparelho.');
      }
    }

    final result = await _gatewayRequest({
      'action': 'enroll',
      'password': password,
      'consentVersion': HealthConsent.currentPolicyVersion,
      'confirmed': true,
    }, checkAccess: checkAccess);
    await checkAccess();
    await healthVault
        .saveGatewayCredential(HealthGatewayCredential.fromJson(result));
  }

  /// Stop local sync even when the server is unreachable. Fresh account
  /// authentication allows idempotent global revocation from any device,
  /// including a replacement device without a saved capability.
  Future<void> revokeHealthGlobally(String password) async {
    final id = userId;
    if (id == null) throw const MiauSessionExpired();
    final healthVault = HealthVault(id, storage: storage);
    await healthVault.revoke();
    final result = await _gatewayRequest({
      'action': 'revoke_account',
      'password': password,
      'confirmed': true,
    }, checkAccess: () async {
      if (userId != id) throw const MiauSessionExpired();
    });
    if (result['revoked'] != true) {
      throw StateError('Revogação não confirmada.');
    }
    await healthVault.forgetGatewayCredential();
  }

  /// Local credential removal is deliberately separate from remote revocation.
  Future<void> forgetLocalHealthDevice() async {
    final healthVault = vault();
    await healthVault.revoke();
    await healthVault.forgetGatewayCredential();
  }

  /// Manual backups use encrypted, revision-checked owner-scoped rows.
  /// A requested staging build never falls back to production.
  Future<HealthBackupRepository> healthRepository() async {
    final id = userId;
    if (id == null || !manualHealthBackupAvailable) {
      throw StateError('Backup de saúde indisponível.');
    }
    final healthVault = HealthVault(id, storage: storage);
    final key = await healthVault.readKey();
    if (!_stagingRequested) {
      Future<void> checkManualAccess() async {
        final consent = await healthVault.readConsent();
        if (userId != id ||
            !healthTransferAllowed(
              protectionsValidated: manualHealthBackupAvailable,
              keyUnlocked: key != null,
              accountId: id,
              consent: consent,
            )) {
          throw StateError('Backup de saúde indisponível.');
        }
      }

      await checkManualAccess();
      if (key == null) throw StateError('Chave indisponível.');
      return HealthCloudRepository(
        accountId: id,
        key: key,
        request: backupTransport(accountId: id, checkAccess: checkManualAccess),
      );
    }
    if (!healthProtectionsValidated || oauthSession) {
      throw StateError('Backup de saúde indisponível.');
    }
    final credential = await healthVault.readGatewayCredential();
    Future<void> checkAccess() async {
      final consent = await healthVault.readConsent();
      final current = await healthVault.readGatewayCredential();
      if (userId != id ||
          credential == null ||
          current?.deviceId != credential.deviceId ||
          current?.deviceToken != credential.deviceToken ||
          !healthTransferAllowed(
            protectionsValidated: healthProtectionsValidated,
            keyUnlocked: key != null,
            accountId: id,
            consent: consent,
          )) {
        throw StateError('Backup de saúde indisponível.');
      }
    }

    await checkAccess();
    if (key == null || credential == null) {
      throw StateError('Chave ou dispositivo indisponível.');
    }
    return HealthGatewayRepository(
      accountId: id,
      key: key,
      credential: credential,
      request: (body) => _gatewayRequest(body, checkAccess: checkAccess),
    );
  }

  /// Authenticated PostgREST transport for `public.miau_backups`, with the
  /// access check repeated before every request. Used for manual encrypted
  /// backup; the experimental gateway remains separate.
  HealthCloudRequest backupTransport({
    required String accountId,
    required Future<void> Function() checkAccess,
  }) =>
      (method, filters, body) async {
        await checkAccess();
        if (userId != accountId) throw StateError('Conta alterada.');
        final response = await authorizedRequest(
            method, '/rest/v1/miau_backups',
            query: filters,
            body: body,
            extraHeaders: const {'Prefer': 'return=representation'},
            checkAccess: checkAccess);
        // After a refresh the account must still be the same.
        if (userId != accountId) throw StateError('Conta alterada.');
        if (response.statusCode == 409) throw const HealthCloudConflict();
        if (!response.ok) {
          throw StateError('Operação de backup não concluída.');
        }
        final decoded = response.body.isEmpty ? [] : jsonDecode(response.body);
        if (decoded is! List) {
          throw const FormatException('Resposta inválida.');
        }
        return decoded
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
      };

  /// Removes the session from this device only. Local medication data, the
  /// encryption key and consent records are kept.
  Future<void> signOut() async {
    await cancelOAuth();
    await storage.delete(key: _sessionKey);
    _session = null;
  }

  Future<void> deleteAccount(String password) async {
    final owner = userId;
    final current = email;
    if (owner == null || current == null) {
      throw StateError('Conta indisponível.');
    }
    final fresh = await _auth('token', {'email': current, 'password': password},
        query: {'grant_type': 'password'});
    final token = fresh['access_token'];
    if (token is! String ||
        !_validSession(fresh) ||
        (fresh['user'] as Map)['id'] != owner ||
        userId != owner) {
      throw const MiauSessionExpired();
    }
    final response = await _send('POST', '/functions/v1/delete-miau-account',
        body: {'confirm': 'EXCLUIR CONTA MIAU', 'password': password},
        token: token);
    if (!response.ok || response.jsonObject()['deleted'] != true) {
      throw StateError('Exclusão não confirmada.');
    }
    // A delayed deletion response must not remove another account's session.
    if (userId == owner) await signOut();
  }
}
