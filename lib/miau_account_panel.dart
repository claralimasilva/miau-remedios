import 'package:flutter/material.dart';
import 'miau_account.dart';

class MiauAccountPanel extends StatefulWidget {
  const MiauAccountPanel({super.key});

  @override
  State<MiauAccountPanel> createState() => _MiauAccountPanelState();
}

class _MiauAccountPanelState extends State<MiauAccountPanel> {
  final account = MiauAccount();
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
      if (mounted)
        setState(() => message =
            'Não foi possível concluir. Confira a conexão e os dados da conta.');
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
      if (password.text.isEmpty || (!delete && email.text.trim().isEmpty))
        return;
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
