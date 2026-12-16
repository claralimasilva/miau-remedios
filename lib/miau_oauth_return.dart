import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'miau_account.dart';

/// The platform adapter never logs URLs or OAuth codes.
class MiauOAuthReturn {
  static const _channel = MethodChannel('miau_remedios/oauth');
  static final status = ValueNotifier<String?>(null);
  static bool _consuming = false;

  static void initialize() {
    if (!MiauAccount.shared.oauthAvailable) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'callbackReady') await consume();
    });
    consume();
  }

  static Future<void> consume() async {
    final account = MiauAccount.shared;
    if (!account.oauthAvailable || _consuming) return;
    _consuming = true;
    try {
      final raw = await _channel.invokeMethod<String>('consumeCallback');
      if (raw == null) return;
      final uri = Uri.tryParse(raw);
      if (uri == null) return;
      await account.load();
      await account.completeOAuth(uri);
      status.value = 'Conta Miau conectada.';
    } on MiauAuthFailure catch (error) {
      status.value = error.message;
    } catch (_) {
      status.value = 'Não foi possível concluir o acesso.';
    } finally {
      _consuming = false;
    }
  }
}
