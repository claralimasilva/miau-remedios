import 'package:flutter/material.dart';
import 'miau_account.dart';
import 'health_vault.dart';
import 'health_sync_service.dart';
import 'health_cloud_repository.dart';
import 'health_snapshot.dart';

class MiauAccountPanel extends StatefulWidget {
  const MiauAccountPanel({
    super.key,
    this.account,
    this.readLocal,
    this.restoreLocal,
  });

  final MiauAccount? account;
  final Map<String, dynamic> Function()? readLocal;
  final Future<void> Function(Map<String, dynamic>)? restoreLocal;

  @override
  State<MiauAccountPanel> createState() => _MiauAccountPanelState();
}

class _MiauAccountPanelState extends State<MiauAccountPanel> {
  late final account = widget.account ?? MiauAccount();
  bool busy = true;
  bool weekly = false;
  bool recoveryPending = false;
  String message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await account.load();
      await _refreshCloudStatus();
    } catch (_) {
      message = 'Não foi possível recuperar a sessão.';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _run(Future<String> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      final result = await action();
      if (mounted) setState(() => message = result);
    } on HealthCloudConflict {
      if (mounted) {
        setState(() => message =
            'Há alterações incompatíveis. Nenhuma restauração automática foi feita. Confira os dados e a prévia do backup.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'Não foi possível concluir. Confira a conexão e os dados da conta.');
      }
    } finally {
      try {
        await _refreshCloudStatus();
      } catch (_) {
        // A failed status read must not enable another restore.
        recoveryPending = true;
      }
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _credentials({bool create = false, bool delete = false}) async {
    final email = TextEditingController();
    final password = TextEditingController();
    final confirmation = TextEditingController();
    try {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(delete
              ? 'Excluir Conta Miau'
              : create
                  ? 'Criar Conta Miau'
                  : 'Entrar'),
          content: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (delete) ...[
                const Text(
                    'Exclui a conta e os backups de TODOS os aplicativos Miau. Os dados locais deste aparelho permanecem. Digite EXCLUIR CONTA MIAU para confirmar.'),
                TextField(controller: confirmation, autocorrect: false),
              ] else
                TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'E-mail'),
                    autocorrect: false),
              TextField(
                  controller: password,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(labelText: 'Senha')),
            ],
          )),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Confirmar')),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
      if (delete && confirmation.text != 'EXCLUIR CONTA MIAU') return;
      if (password.text.isEmpty || (!delete && email.text.trim().isEmpty)) {
        return;
      }
      await _run(() async {
        if (delete) {
          await account.deleteAccount(password.text);
          return 'Conta excluída.';
        }
        final active = await account.authenticate(email.text, password.text,
            create: create);
        return active
            ? 'Conta conectada.'
            : 'Confirme seu e-mail antes de entrar.';
      });
    } finally {
      email.dispose();
      password.dispose();
      confirmation.dispose();
    }
  }

  Future<void> _privacy() async {
    final id = account.userId;
    if (id == null) return;
    final vault = HealthVault(id);
    await _run(() async {
      final consent = await vault.readConsent();
      if (!mounted) return '';
      final accepted = consent?.appliesTo(id) ?? false;
      final choice = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Privacidade do backup'),
          content: Text(accepted
              ? 'Você registrou sua autorização neste aparelho. Pode revogá-la. A nuvem permanece bloqueada.'
              : 'O backup futuro poderá incluir medicamentos, doses, histórico e preferências, cifrados no dispositivo. A finalidade é recuperar e sincronizar seus dados. O uso local não exige autorização. Você pode revogar esta escolha. Nenhum dado será enviado nesta versão.'),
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
        return 'Autorização local revogada.';
      }
      await vault.accept();
      return 'Autorização local registrada. Nuvem indisponível.';
    });
  }

  Future<void> _recovery({required bool importKey}) async {
    final id = account.userId;
    if (id == null) return;
    final vault = HealthVault(id);
    await _run(() async {
      if (importKey) {
        String code = '';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Recuperar chave'),
            content: TextField(
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (value) => code = value,
              decoration:
                  const InputDecoration(labelText: 'Código de recuperação'),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Recuperar')),
            ],
          ),
        );
        if (confirmed != true) return '';
        await vault.recover(code);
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
                'Guarde em lugar seguro, fora do aplicativo. Quem possuir esta chave poderá decifrar o backup. Não compartilhe.'),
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
      return 'Chave preparada localmente. Nenhum envio realizado.';
    });
  }

  bool get cloudAvailable =>
      MiauAccount.healthCloudEnabled &&
      widget.readLocal != null &&
      widget.restoreLocal != null;

  Future<void> _refreshCloudStatus() async {
    final id = account.userId;
    if (id == null || !cloudAvailable) {
      weekly = false;
      recoveryPending = false;
      return;
    }
    final vault = HealthVault(id);
    weekly = await vault.weeklyEnabled();
    recoveryPending = await vault.readRestoreJournal() != null;
  }

  Future<HealthSyncService> _service() async {
    final id = account.userId;
    if (!cloudAvailable || id == null) {
      throw StateError('Backup indisponível.');
    }
    return HealthSyncService(
      repository: await account.healthRepository(),
      vault: HealthVault(id),
      readLocal: widget.readLocal!,
      restoreLocal: widget.restoreLocal!,
    );
  }

  Future<bool> _confirm(String title, String body) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancelar')),
              FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Confirmar')),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _sync() => _run(() async {
        final service = await _service();
        final checkpoint = await service.vault.readCheckpoint();
        if (!await _confirm('Sincronizar agora?',
            'Enviar os dados deste aparelho de forma cifrada? Alterações incompatíveis não serão sobrescritas.')) {
          return '';
        }
        await service.synchronize(allowFirstUpload: checkpoint == null);
        return 'Backup sincronizado.';
      });

  Future<void> _restore() => _run(() async {
        final service = await _service();
        final remote = await service.previewRestore();
        if (remote == null) return 'Nenhum backup disponível.';
        final candidate = HealthSnapshot.restoreCandidate(remote.payload);
        final medications = (candidate['medications'] as List).length;
        final history = (candidate['history'] as List).length;
        if (!await _confirm('Restaurar backup?',
            'O backup possui $medications medicamentos e $history registros de doses. A restauração substitui os dados locais. Uma cópia cifrada anterior ficará disponível para recuperação.')) {
          return '';
        }
        await service.restore(remote);
        return 'Restauração aplicada. Confira os dados e os lembretes antes de finalizar.';
      });

  Future<void> _deleteBackup() => _run(() async {
        final service = await _service();
        final remote = await service.previewRestore();
        if (remote == null) return 'Nenhum backup disponível.';
        if (!await _confirm('Excluir backup do Miau Remédios?',
            'O backup remoto deste aplicativo será excluído. Os dados locais e os backups dos outros aplicativos Miau permanecerão.')) {
          return '';
        }
        await service.deleteBackup(remote);
        return 'Backup excluído e sincronização desativada neste aparelho.';
      });

  Future<void> _setWeekly(bool value) => _run(() async {
        final service = await _service();
        if (value && await service.vault.readCheckpoint() == null) {
          return 'Faça uma sincronização manual antes de ativar a semanal.';
        }
        await service.vault.setWeeklyEnabled(value);
        return value
            ? 'Preferência semanal registrada.'
            : 'Sincronização semanal desativada.';
      });

  Future<void> _resolveJournal({required bool recover}) => _run(() async {
        final id = account.userId;
        if (id == null || widget.restoreLocal == null) return '';
        final vault = HealthVault(id);
        final previous = await vault.readRestoreJournal();
        if (previous == null) return 'Nenhuma restauração pendente.';
        if (!await _confirm(
            recover ? 'Recuperar cópia anterior?' : 'Finalizar restauração?',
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
      });

  @override
  Widget build(BuildContext context) => ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: const Icon(Icons.cloud_outlined),
        title: const Text('Conta e backup'),
        children: [
          const Text(
              'Conta opcional. Os medicamentos continuam armazenados neste aparelho. Backup e sincronização de saúde indisponíveis até validação de segurança.'),
          if (busy) const LinearProgressIndicator(),
          if (!busy && account.email == null)
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                    onPressed: () => _credentials(),
                    child: const Text('Entrar')),
                TextButton(
                    onPressed: () => _credentials(create: true),
                    child: const Text('Criar conta')),
              ],
            ),
          if (!busy && account.email != null) ...[
            Text(account.email!),
            TextButton(
                onPressed: _privacy,
                child: const Text('Privacidade e consentimento')),
            TextButton(
                onPressed: () => _recovery(importKey: false),
                child: const Text('Preparar chave de recuperação')),
            TextButton(
                onPressed: () => _recovery(importKey: true),
                child: const Text('Recuperar chave')),
            if (cloudAvailable) ...[
              if (recoveryPending) ...[
                const Text('Restauração pendente de conferência.'),
                TextButton(
                    onPressed: () => _resolveJournal(recover: true),
                    child: const Text('Recuperar cópia anterior')),
                TextButton(
                    onPressed: () => _resolveJournal(recover: false),
                    child: const Text('Finalizar restauração')),
              ] else ...[
                TextButton(
                    onPressed: _sync,
                    child: const Text('Sincronizar agora')),
                TextButton(
                    onPressed: _restore,
                    child: const Text('Restaurar backup')),
                SwitchListTile(
                    value: weekly,
                    onChanged: _setWeekly,
                    title: const Text('Sincronização semanal')),
                TextButton(
                    onPressed: _deleteBackup,
                    child: const Text('Excluir backup do Miau Remédios')),
              ],
            ],
            TextButton(
                onPressed: () => _run(() async {
                      await account.signOut();
                      return 'Sessão local encerrada.';
                    }),
                child: const Text('Sair')),
            TextButton(
                onPressed: () => _credentials(delete: true),
                child: const Text('Excluir Conta Miau')),
          ],
          if (message.isNotEmpty) Text(message),
        ],
      );
}
