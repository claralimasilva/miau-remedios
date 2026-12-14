import 'package:flutter/material.dart';
import 'miau_account.dart';
import 'health_vault.dart';

class MiauAccountPanel extends StatefulWidget {
  const MiauAccountPanel({super.key, this.account});

  final MiauAccount? account;

  @override
  State<MiauAccountPanel> createState() => _MiauAccountPanelState();
}

class _MiauAccountPanelState extends State<MiauAccountPanel> {
  late final account = widget.account ?? MiauAccount();
  bool busy = true;
  String message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await account.load();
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
    } catch (_) {
      if (mounted) {
        setState(() => message =
            'Não foi possível concluir. Confira a conexão e os dados da conta.');
      }
    } finally {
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
