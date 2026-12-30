import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'google_mark.dart';
import 'miau_oauth_return.dart';

import 'health_cloud_repository.dart';
import 'health_gateway_repository.dart';
import 'health_sync_review.dart';
import 'health_sync_review_page.dart';
import 'health_sync_service.dart';
import 'health_vault.dart';
import 'miau_account.dart';

String formatMiauDate(DateTime at) {
  final local = at.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

class MiauAccountPanel extends StatefulWidget {
  const MiauAccountPanel({
    super.key,
    this.account,
    this.readLocal,
    this.restoreLocal,
    this.passwordRecoveryEnabled = passwordRecoveryByCodeEnabled,
    this.cloudEnabled,
    this.syncServiceFactory,
    this.welcome = false,
  });

  final bool welcome;

  final MiauAccount? account;
  final Map<String, dynamic> Function()? readLocal;
  final Future<void> Function(Map<String, dynamic>)? restoreLocal;

  /// Shows "Esqueci minha senha". Defaults to the const flag (off).
  final bool passwordRecoveryEnabled;

  /// Defaults to [MiauAccount.manualHealthBackupAvailable]. Only controls
  /// which buttons are visible; the network path stays gated in
  /// [MiauAccount.healthRepository].
  final bool? cloudEnabled;

  /// For widget tests only.
  final Future<HealthSyncService> Function()? syncServiceFactory;

  @override
  State<MiauAccountPanel> createState() => _MiauAccountPanelState();
}

class _MiauAccountPanelState extends State<MiauAccountPanel> {
  late final account = widget.account ?? MiauAccount.shared;
  Timer? _resendTimer;
  bool _waitingOAuth = false;
  String? _busyOperation = 'Carregando estado da conta...';
  bool _loadedOnce = false;
  bool get busy => _busyOperation != null;
  bool weekly = false;
  bool recoveryPending = false;
  DateTime? lastSync;
  String? reviewReason;
  String message = '';

  @override
  void initState() {
    super.initState();
    if (widget.account == null) {
      MiauOAuthReturn.status.addListener(_oauthReturned);
    }
    _load();
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    MiauOAuthReturn.status.removeListener(_oauthReturned);
    super.dispose();
  }

  void _oauthReturned() {
    if (!mounted) return;
    setState(() {
      _waitingOAuth = false;
      message = MiauOAuthReturn.status.value ?? '';
    });
    if (!busy) _load();
  }

  void _updateResendTimer() {
    _resendTimer?.cancel();
    if (account.confirmationResendRemaining <= Duration.zero) return;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || account.confirmationResendRemaining <= Duration.zero) {
        timer.cancel();
      }
      if (mounted) setState(() {});
    });
  }

  Future<void> _google() => _run(
        'Abrindo acesso com Google...',
        () async {
          if (_waitingOAuth) return '';
          final uri = await account.beginOAuth();
          if (mounted) setState(() => _waitingOAuth = true);
          try {
            if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
              throw const MiauAuthFailure('Não foi possível abrir o acesso.');
            }
          } catch (_) {
            await account.cancelOAuth();
            if (mounted) setState(() => _waitingOAuth = false);
            rethrow;
          }
          return 'Conclua o acesso à Conta Miau no navegador.';
        },
      );

  Future<void> _load() async {
    if (mounted) {
      setState(() => _busyOperation = 'Carregando estado da conta...');
    }
    try {
      await account.load();
      await _refreshCloudStatus();
    } catch (_) {
      message = 'Não foi possível recuperar a sessão.';
    }
    if (mounted) {
      setState(() {
        _loadedOnce = true;
        _busyOperation = null;
      });
      _updateResendTimer();
    }
  }

  String _describe(Object error) {
    if (error is MiauAuthFailure) return error.message;
    if (error is HealthSyncBusy) {
      return 'Já existe uma sincronização em andamento. Aguarde.';
    }
    if (error is HealthCloudBackupDeleted) {
      final at = error.deletedAt;
      return 'O backup do Miau Remédios foi excluído'
          '${at == null ? '' : ' em ${formatMiauDate(at)}'}. '
          'Nada foi enviado. Para criar outro, use "Fazer backup agora".';
    }
    if (error is HealthCloudRestoreRequired) {
      return 'Já existe um backup desta conta. Use "Restaurar backup" para '
          'conferir a prévia antes de usá-lo neste aparelho.';
    }
    if (error is HealthCloudBackupMissing) {
      return 'O backup não foi encontrado na nuvem. Nada foi enviado.';
    }
    if (error is HealthCloudConflict) {
      return 'Há alterações de outro aparelho ou feitas durante a operação. '
          'Nada foi sobrescrito. Use "Sincronizar e revisar".';
    }
    return 'Não foi possível concluir. Confira a conexão e os dados da conta.';
  }

  void _setOperation(String operation) {
    if (mounted) setState(() => _busyOperation = operation);
  }

  Future<void> _run(String operation, Future<String> Function() action) async {
    if (busy) return;
    setState(() {
      _busyOperation = operation;
      message = '';
    });
    try {
      final result = await action();
      if (mounted) setState(() => message = result);
    } catch (error) {
      // Never log the error: it may describe the account or the payload.
      if (mounted) setState(() => message = _describe(error));
    } finally {
      try {
        await _refreshCloudStatus();
      } catch (_) {
        // A failed status read must not enable another restore.
        recoveryPending = true;
      }
      if (mounted) {
        setState(() => _busyOperation = null);
        _updateResendTimer();
      }
    }
  }

  Future<Map<String, String>?> _form(
    String title, {
    String? intro,
    required List<_Field> fields,
    String confirm = 'Confirmar',
    Map<String, String> initial = const {},
  }) =>
      showDialog<Map<String, String>>(
        context: context,
        builder: (_) => _FormDialog(
          title: title,
          intro: intro,
          fields: fields,
          confirm: confirm,
          initial: initial,
        ),
      );

  static const _emailField =
      ('email', 'E-mail', false, TextInputType.emailAddress);
  static const _passwordField =
      ('password', 'Senha', true, TextInputType.visiblePassword);
  static const _codeField =
      ('code', 'Código do e-mail', false, TextInputType.number);

  Future<void> _signIn({bool create = false}) async {
    final values = await _form(
      create ? 'Criar Conta Miau' : 'Entrar na Conta Miau',
      intro: create
          ? 'A mesma Conta Miau vale para os outros aplicativos Miau.'
          : null,
      fields: const [_emailField, _passwordField],
      initial: {'email': account.pendingConfirmationEmail ?? ''},
    );
    if (!mounted || values == null) return;
    final email = values['email']!.trim();
    final password = values['password']!;
    if (email.isEmpty || password.isEmpty) return;
    await _run(
      create ? 'Criando Conta Miau...' : 'Entrando na Conta Miau...',
      () async {
        if (create) {
          final result = await account.signUp(email, password);
          return result == MiauSignUpResult.connected
              ? 'Conta Miau conectada.'
              : 'Confirme seu e-mail para concluir o cadastro.';
        }
        await account.signIn(email, password);
        return 'Conta Miau conectada.';
      },
    );
  }

  Future<void> _confirmCode() async {
    final email = account.pendingConfirmationEmail;
    if (email == null) return;
    final values = await _form('Confirmar e-mail',
        intro: 'Digite o código enviado para $email.',
        fields: const [_codeField]);
    if (!mounted || values == null) return;
    await _run('Confirmando e-mail...', () async {
      await account.confirmEmail(email, values['code']!);
      return 'E-mail confirmado. Conta Miau conectada.';
    });
  }

  Future<void> _resendConfirmation() async {
    final email = account.pendingConfirmationEmail;
    if (email == null) return;
    await _run('Reenviando e-mail de confirmação...', () async {
      await account.resendConfirmation(email);
      return 'Novo e-mail de confirmação enviado.';
    });
  }

  Future<void> _recoverPassword() async {
    final first = await _form('Recuperar senha',
        intro: 'Enviaremos um código para o e-mail da Conta Miau.',
        fields: const [_emailField],
        initial: {'email': account.pendingConfirmationEmail ?? ''},
        confirm: 'Enviar código');
    if (!mounted || first == null) return;
    final email = first['email']!.trim();
    if (email.isEmpty) return;
    var sent = false;
    await _run('Enviando código de recuperação...', () async {
      await account.requestPasswordRecovery(email);
      sent = true;
      return 'Se houver uma Conta Miau com este e-mail, o código foi enviado.';
    });
    if (!mounted || !sent) return;
    final second = await _form('Nova senha',
        intro: 'Digite o código recebido e a nova senha.',
        fields: const [
          _codeField,
          ('password', 'Nova senha', true, TextInputType.visiblePassword),
        ],
        confirm: 'Alterar senha');
    if (!mounted || second == null) return;
    await _run('Alterando senha...', () async {
      await account.recoverPassword(
          email, second['code']!, second['password']!);
      return 'Senha alterada. Conta Miau conectada.';
    });
  }

  Future<void> _deleteAccount() async {
    final values = await _form('Excluir Conta Miau',
        intro:
            'Exclui a conta e os backups de TODOS os aplicativos Miau. Os dados locais deste aparelho permanecem. Digite EXCLUIR CONTA MIAU para confirmar.',
        fields: const [
          ('phrase', 'Confirmação', false, TextInputType.text),
          _passwordField,
        ]);
    if (!mounted || values == null) return;
    if (values['phrase'] != 'EXCLUIR CONTA MIAU' ||
        values['password']!.isEmpty) {
      return;
    }
    await _run('Excluindo Conta Miau...', () async {
      await account.deleteAccount(values['password']!);
      return 'Conta excluída. Os dados deste aparelho foram mantidos.';
    });
  }

  Future<void> _privacy() async {
    if (!account.signedIn) return;
    final vault = account.vault();
    final id = account.userId!;
    await _run('Atualizando privacidade do backup...', () async {
      final consent = await vault.readConsent();
      if (!mounted) return '';
      final accepted = consent?.appliesTo(id) ?? false;
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Privacidade do backup'),
          content: Text(accepted
              ? 'Você registrou sua autorização neste aparelho. Pode revogá-la a qualquer momento; a sincronização para em seguida.'
              : 'O backup poderá incluir medicamentos, doses, histórico, estoque, moedas e preferências, cifrados neste aparelho antes do envio. A finalidade é recuperar e sincronizar seus dados. O uso local não exige autorização. Você pode revogar esta escolha.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(accepted
                    ? 'Revogar autorização'
                    : 'Autorizo expressamente')),
          ],
        ),
      );
      if (choice != true) return '';
      if (accepted) {
        await vault.revoke();
        return 'Autorização revogada. Sincronização semanal desativada.';
      }
      await vault.accept();
      return cloudAvailable
          ? 'Autorização registrada.'
          : 'Autorização registrada. Nuvem indisponível nesta versão.';
    });
  }

  Future<void> _enrollTestDevice() =>
      _run('Autorizando dispositivo de teste...', () async {
        final values = await _form(
          'Autorizar dispositivo de teste',
          intro:
              'Use apenas uma conta e medicamentos fictícios. Confirme sua senha para registrar este dispositivo no servidor isolado.',
          fields: const [_passwordField],
        );
        if (values == null) return '';
        await account.enrollHealthDevice(values['password']!);
        return 'Dispositivo de teste autorizado.';
      });

  Future<void> _revokeTestGlobally() =>
      _run('Revogando autorização global...', () async {
        final values = await _form(
          'Revogar autorização global de teste?',
          intro:
              'O servidor de teste apagará o conteúdo do backup e revogará todos os dispositivos. Seus dados locais permanecem. Confirme com sua senha.',
          fields: const [_passwordField],
        );
        if (values == null) return '';
        try {
          await account.revokeHealthGlobally(values['password']!);
          return 'Autorização global revogada e backup de teste excluído.';
        } catch (_) {
          return 'Sincronização local desativada. Revogação no servidor não confirmada; tente novamente.';
        }
      });

  Future<void> _migrateTestBackup() =>
      _run('Convertendo backup antigo de teste...', () async {
        final repository = await account.healthRepository();
        if (repository is! HealthGatewayRepository) {
          throw StateError('Migração indisponível.');
        }
        final preview = await repository.previewLegacy();
        if (preview == null) return 'Nenhum backup antigo encontrado.';
        final confirmed = await _confirm(
            'Converter backup antigo de teste?',
            preview.deleted
                ? 'O backup antigo foi excluído. A conversão preservará a exclusão, sem restaurar dados.'
                : 'A revisão ${preview.revision} foi decifrada e validada. A conversão substitui apenas a cópia na nuvem, sem mudar os dados locais. Depois, use Restaurar backup para conferir a prévia.',
            action: 'Converter');
        if (!confirmed) return '';
        final revision =
            await repository.importLegacy(preview, confirmed: true);
        return 'Backup antigo convertido para a revisão $revision.';
      });

  Future<void> _forgetTestDevice() =>
      _run('Esquecendo autorização local...', () async {
        if (!await _confirm('Esquecer autorização deste aparelho?',
            'A sincronização local será desativada. Isso não revoga a autorização no servidor nem apaga o backup. Use a revogação global para isso.')) {
          return '';
        }
        await account.forgetLocalHealthDevice();
        return 'Autorização local esquecida.';
      });

  Future<void> _recovery({required bool importKey}) async {
    if (!account.signedIn) return;
    final vault = account.vault();
    await _run(
        importKey
            ? 'Salvando chave de recuperação...'
            : 'Preparando chave de recuperação...', () async {
      if (importKey) {
        final values = await _form('Recuperar chave',
            fields: const [
              ('code', 'Chave de recuperação', true, TextInputType.text),
            ],
            confirm: 'Recuperar');
        if (values == null) return '';
        await vault.recover(values['code']!);
        return 'Chave armazenada neste aparelho.';
      }
      final code = await vault.createRecoveryCode();
      if (!mounted) return '';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Chave de recuperação'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text(
                'Guarde em lugar seguro, fora do aplicativo. Ela é diferente da senha e é necessária para ler o backup em outro aparelho. Quem possuir esta chave poderá decifrar o backup. Não compartilhe.'),
            const SizedBox(height: 12),
            SelectableText(code),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar'))
          ],
        ),
      );
      return 'Chave preparada neste aparelho. Ela nunca é enviada.';
    });
  }

  bool get cloudAvailable =>
      (widget.cloudEnabled ?? MiauAccount.manualHealthBackupAvailable) &&
      widget.readLocal != null &&
      widget.restoreLocal != null;

  Future<void> _refreshCloudStatus() async {
    if (!account.signedIn || !cloudAvailable) {
      weekly = false;
      recoveryPending = false;
      lastSync = null;
      reviewReason = null;
      return;
    }
    final vault = account.vault();
    weekly = await vault.weeklyEnabled();
    reviewReason = await vault.readReviewNeeded();
    recoveryPending = await vault.readRestoreJournal() != null;
    lastSync = (await vault.readCheckpoint())?.lastSuccess;
  }

  Future<HealthSyncService> _service() async {
    if (!cloudAvailable || !account.signedIn) {
      throw StateError('Backup indisponível.');
    }
    final factory = widget.syncServiceFactory;
    if (factory != null) return factory();
    final vault = account.vault();
    if (await vault.readKey() == null) {
      throw const MiauAuthFailure(
          'Prepare ou recupere a chave de recuperação antes do backup.');
    }
    final consent = await vault.readConsent();
    if (!(consent?.appliesTo(account.userId!) ?? false)) {
      throw const MiauAuthFailure(
          'Autorize o backup em "Privacidade e consentimento".');
    }
    return HealthSyncService(
      repository: await account.healthRepository(),
      vault: account.vault(),
      readLocal: widget.readLocal!,
      restoreLocal: widget.restoreLocal!,
    );
  }

  Future<bool> _confirm(String title, String body,
      {String action = 'Confirmar'}) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(body)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(action)),
            ],
          ),
        ) ??
        false;
  }

  /// Runs [operation]; when the remote state needs an explicit decision
  /// (first backup, deleted backup, backup removed elsewhere) asks the user
  /// and retries with that permission. Returns null when cancelled.
  Future<T?> _withPermission<T>(
    HealthSyncService service,
    Future<T> Function({bool allowFirstUpload, bool allowRecreate}) operation,
  ) async {
    try {
      return await operation();
    } on HealthCloudFirstUploadRequired {
      if (!await _confirm('Criar backup?',
          'Ainda não há backup do Miau Remédios nesta conta. Criar agora, cifrado, com os dados deste aparelho?',
          action: 'Criar backup')) {
        return null;
      }
      return operation(allowFirstUpload: true);
    } on HealthCloudBackupDeleted catch (error) {
      final at = error.deletedAt;
      if (!await _confirm('Backup excluído',
          'O backup do Miau Remédios foi excluído${at == null ? '' : ' em ${formatMiauDate(at)}'}. Criar um novo backup com os dados deste aparelho?',
          action: 'Criar novo backup')) {
        return null;
      }
      return operation(allowRecreate: true);
    } on HealthCloudBackupMissing {
      if (!await _confirm('Backup não encontrado',
          'O backup sincronizado antes não existe mais na nuvem. Criar um novo backup com os dados deste aparelho?',
          action: 'Criar novo backup')) {
        return null;
      }
      await service.vault.clearCheckpoint();
      return operation(allowFirstUpload: true);
    }
  }

  Future<void> _backup() => _run('Enviando backup...', () async {
        final service = await _service();
        final revision = await _withPermission(
            service,
            ({allowFirstUpload = false, allowRecreate = false}) =>
                service.synchronize(
                    allowFirstUpload: allowFirstUpload,
                    allowRecreate: allowRecreate));
        return revision == null ? '' : 'Backup enviado.';
      });

  Future<void> _syncAndReview() =>
      _run('Preparando revisão de sincronização...', () async {
        final service = await _service();
        final review = await _withPermission(
            service,
            ({allowFirstUpload = false, allowRecreate = false}) =>
                service.prepareReview(
                    allowFirstUpload: allowFirstUpload,
                    allowRecreate: allowRecreate));
        if (review == null || !mounted) return '';
        final choices = await Navigator.of(context)
            .push<Map<String, HealthConflictChoice>>(MaterialPageRoute(
                builder: (_) => HealthSyncReviewPage(review: review)));
        if (choices == null) return 'Sincronização cancelada. Nada mudou.';
        _setOperation('Aplicando alterações e sincronizando...');
        final outcome = await service.commitReview(review, choices);
        return outcome.localChanged
            ? 'Sincronização aplicada. Confira os dados e os lembretes e finalize abaixo.'
            : 'Sincronização concluída.';
      });

  Future<void> _restore() => _run('Preparando prévia do backup...', () async {
        final service = await _service();
        final preview = await service.restorePreview();
        if (preview == null) return 'Nenhum backup disponível.';
        if (!await _confirm(
            'Restaurar backup?',
            [
              'Revisão ${preview.backup.revision}. Ao restaurar, este aparelho muda assim:',
              ...preview.changes.describe(),
              '',
              'A restauração substitui os dados locais. Uma cópia cifrada anterior ficará disponível para recuperação até você finalizar.',
            ].join('\n'),
            action: 'Restaurar')) {
          return '';
        }
        _setOperation('Restaurando backup...');
        await service.restore(preview.backup);
        return 'Restauração aplicada. Confira os dados e os lembretes e finalize abaixo.';
      });

  Future<void> _deleteBackup() =>
      _run('Verificando backup na nuvem...', () async {
        final service = await _service();
        final preview = await service.restorePreview();
        if (preview == null) return 'Nenhum backup disponível.';
        if (!await _confirm('Excluir backup do Miau Remédios?',
            'O backup deste aplicativo será apagado da nuvem. Os dados deste aparelho e os backups dos outros aplicativos Miau permanecem. Outros aparelhos não recriarão o backup sem sua confirmação.',
            action: 'Excluir backup')) {
          return '';
        }
        _setOperation('Excluindo backup...');
        await service.deleteBackup(preview.backup);
        return 'Backup excluído. Sincronização desativada e autorização revogada neste aparelho.';
      });

  Future<void> _setWeekly(bool value) =>
      _run('Atualizando backup automático...', () async {
        if (!value) {
          await account.vault().setWeeklyEnabled(false);
          return 'Backup automático desativado.';
        }
        final service = await _service();
        if (await service.vault.readCheckpoint() == null) {
          return 'Faça o primeiro backup manual antes de ativar o automático.';
        }
        await service.vault.setWeeklyEnabled(true);
        return 'Backup automático semanal ativado. O app não sobrescreve seus dados locais sem revisão.';
      });

  Future<void> _resolveJournal({required bool recover}) => _run(
        recover
            ? 'Recuperando cópia anterior...'
            : 'Finalizando conferência...',
        () async {
          if (!account.signedIn || widget.restoreLocal == null) return '';
          final vault = account.vault();
          final previous = await vault.readRestoreJournal();
          if (previous == null) return 'Nenhuma restauração pendente.';
          if (!await _confirm(
              recover ? 'Recuperar cópia anterior?' : 'Finalizar?',
              recover
                  ? 'Os dados atuais serão substituídos pela cópia anterior. Registros feitos depois da restauração podem ser perdidos.'
                  : 'Confirme somente se já conferiu os dados e os lembretes. A cópia anterior será removida.')) {
            return '';
          }
          if (recover) {
            await widget.restoreLocal!(previous);
            // Preserve the journal and checkpoint for review after rollback.
            return 'Cópia anterior aplicada. Confira os dados antes de finalizar.';
          }
          await vault.clearRestoreJournal();
          return 'Cópia de recuperação removida.';
        },
      );

  String? get _reviewMessage => switch (reviewReason) {
        HealthVault.reviewDeleted =>
          'O backup foi excluído em outro aparelho. A sincronização semanal não enviou nada.',
        HealthVault.reviewMissing =>
          'O backup não foi encontrado na nuvem. A sincronização semanal não enviou nada.',
        HealthVault.reviewConflict =>
          'Há alterações de outro aparelho para revisar. Use "Sincronizar e revisar".',
        _ => null,
      };

  List<Widget> _signedOut() {
    final pending = account.pendingConfirmationEmail;
    final remaining = account.confirmationResendRemaining.inSeconds;
    final locked = busy || _waitingOAuth;
    return [
      if (account.oauthAvailable) ...[
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            onPressed: locked ? null : _google,
            icon: const GoogleMark(size: 24),
            label: const Text('Continuar com Google'),
          ),
        ),
        if (_waitingOAuth) ...[
          OutlinedButton(
              onPressed: busy ? null : MiauOAuthReturn.consume,
              child: const Text('Concluir acesso')),
          TextButton(
              onPressed: busy
                  ? null
                  : () => _run('Cancelando acesso pelo navegador...', () async {
                        await account.cancelOAuth();
                        if (mounted) setState(() => _waitingOAuth = false);
                        return 'Acesso cancelado.';
                      }),
              child: const Text('Cancelar acesso pelo navegador')),
        ],
        const Text('O acesso central também permite entrar com e-mail.'),
        const SizedBox(height: 8),
      ] else ...[
        const Text('O acesso pelo Google não está habilitado nesta versão.'),
        const SizedBox(height: 8),
      ],
      if (pending != null) ...[
        const Text('Confirme seu e-mail',
            style: TextStyle(fontWeight: FontWeight.w700)),
        Text(
            'Enviamos uma confirmação para $pending. Digite o código recebido ou abra o link do e-mail e depois entre.'),
        Wrap(spacing: 8, children: [
          TextButton(
              onPressed: busy ? null : _confirmCode,
              child: const Text('Digitar código')),
          TextButton(
              onPressed:
                  busy || account.confirmationResendRemaining > Duration.zero
                      ? null
                      : _resendConfirmation,
              child: Text(remaining > 0
                  ? 'Reenviar em ${remaining}s'
                  : 'Reenviar e-mail')),
          TextButton(
              onPressed: busy
                  ? null
                  : () => _run('Cancelando confirmação pendente...', () async {
                        await account.cancelPendingConfirmation();
                        return '';
                      }),
              child: const Text('Usar outro e-mail')),
        ]),
      ],
      Wrap(
        spacing: 8,
        children: [
          TextButton(
              onPressed: locked ? null : () => _signIn(),
              child: const Text('Entrar')),
          TextButton(
              onPressed: locked ? null : () => _signIn(create: true),
              child: const Text('Criar conta')),
          if (widget.passwordRecoveryEnabled)
            TextButton(
                onPressed: locked ? null : _recoverPassword,
                child: const Text('Esqueci minha senha')),
        ],
      ),
    ];
  }

  List<Widget> _cloud() {
    final review = _reviewMessage;
    return [
      const Divider(),
      Text(lastSync == null
          ? 'Ainda não sincronizado neste aparelho.'
          : 'Última sincronização neste aparelho: ${formatMiauDate(lastSync!)}'),
      if (review != null) Text(review),
      if (recoveryPending) ...[
        const Text(
            'Dados restaurados ou sincronizados aguardando conferência. Confira medicamentos, histórico e lembretes.'),
        TextButton(
            onPressed: busy ? null : () => _resolveJournal(recover: true),
            child: const Text('Recuperar cópia anterior')),
        TextButton(
            onPressed: busy ? null : () => _resolveJournal(recover: false),
            child: const Text('Finalizar')),
      ] else ...[
        TextButton(
            onPressed: busy ? null : _backup,
            child: const Text('Fazer backup agora')),
        TextButton(
            onPressed: busy ? null : _syncAndReview,
            child: const Text('Sincronizar e revisar')),
        TextButton(
            onPressed: busy ? null : _restore,
            child: const Text('Restaurar backup')),
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: weekly,
            onChanged: busy ? null : _setWeekly,
            title: const Text('Backup automático semanal'),
            subtitle: const Text('Ao abrir o aplicativo, se houver internet.')),
        TextButton(
            onPressed: busy ? null : _deleteBackup,
            child: const Text('Excluir backup do Miau Remédios')),
      ],
      const Divider(),
    ];
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
        initiallyExpanded: widget.welcome,
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.cloud_outlined),
        title:
            Text(widget.welcome ? 'Conta Miau (opcional)' : 'Conta e backup'),
        subtitle: _loadedOnce && account.email != null
            ? Text('Conectada: ${account.email}')
            : null,
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(cloudAvailable
              ? 'Conta opcional. Faça um backup manual ou ative o automático. Para recuperar seus dados em outro aparelho, entre na mesma conta e use sua chave de recuperação.'
              : 'Conta opcional. Os medicamentos continuam armazenados neste aparelho. Backup e sincronização de saúde indisponíveis até validação de segurança.'),
          if (busy) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const SizedBox(height: 4),
            Semantics(
              liveRegion: true,
              child: Text(
                _busyOperation!,
                key: const Key('operacao-conta'),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 4),
          ],
          if (_loadedOnce && !account.signedIn) ..._signedOut(),
          if (_loadedOnce && account.signedIn) ...[
            if (account.displayName != null)
              Text(account.displayName!,
                  style: Theme.of(context).textTheme.titleMedium),
            Text('Conta Miau conectada como ${account.email ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            if (!widget.welcome) ...[
              TextButton(
                  onPressed: busy ? null : _privacy,
                  child: const Text('Privacidade e consentimento')),
              TextButton(
                  onPressed: busy ? null : () => _recovery(importKey: false),
                  child: const Text('Preparar chave de recuperação')),
              TextButton(
                  onPressed: busy ? null : () => _recovery(importKey: true),
                  child: const Text('Recuperar chave')),
              if (cloudAvailable && MiauAccount.stagingConfigured) ...[
                const Text('Ambiente de teste: use somente dados fictícios.'),
                TextButton(
                    onPressed: busy ? null : _enrollTestDevice,
                    child: const Text('Autorizar dispositivo de teste')),
                TextButton(
                    onPressed: busy ? null : _revokeTestGlobally,
                    child: const Text('Revogar autorização global de teste')),
                TextButton(
                    onPressed: busy ? null : _forgetTestDevice,
                    child: const Text('Esquecer autorização local de teste')),
                TextButton(
                    onPressed: busy ? null : _migrateTestBackup,
                    child: const Text('Converter backup antigo de teste')),
              ],
              if (cloudAvailable) ..._cloud(),
              TextButton(
                  onPressed: busy
                      ? null
                      : () => _run('Encerrando sessão...', () async {
                            if (!await _confirm('Sair da Conta Miau?',
                                'A sessão deste aplicativo será encerrada. Seus medicamentos, lembretes e backups permanecerão intactos.')) {
                              return '';
                            }
                            await account.signOut();
                            return 'Sessão encerrada neste aparelho. Os dados locais foram mantidos.';
                          }),
                  child: const Text('Sair')),
              TextButton(
                  onPressed: busy ? null : _deleteAccount,
                  child: const Text('Excluir Conta Miau')),
            ],
          ],
          if (message.isNotEmpty) Text(message, key: const Key('mensagem')),
        ],
      );
}

typedef _Field = (String key, String label, bool secret, TextInputType type);

/// Owns its controllers so they outlive the closing animation.
class _FormDialog extends StatefulWidget {
  const _FormDialog({
    required this.title,
    required this.intro,
    required this.fields,
    required this.confirm,
    required this.initial,
  });

  final String title;
  final String? intro;
  final List<_Field> fields;
  final String confirm;
  final Map<String, String> initial;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final controllers = {
    for (final field in widget.fields)
      field.$1: TextEditingController(text: widget.initial[field.$1] ?? ''),
  };

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.intro != null) Text(widget.intro!),
              for (final field in widget.fields)
                TextField(
                  key: Key('campo-${field.$1}'),
                  controller: controllers[field.$1],
                  obscureText: field.$3,
                  autocorrect: false,
                  enableSuggestions: !field.$3,
                  keyboardType: field.$4,
                  autofillHints: field.$4 == TextInputType.number
                      ? const [AutofillHints.oneTimeCode]
                      : field.$4 == TextInputType.emailAddress
                          ? const [AutofillHints.email]
                          : null,
                  inputFormatters: field.$4 == TextInputType.number
                      ? [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10)
                        ]
                      : null,
                  decoration: InputDecoration(labelText: field.$2),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, {
                    for (final entry in controllers.entries)
                      entry.key: entry.value.text
                  }),
              child: Text(widget.confirm)),
        ],
      );
}
