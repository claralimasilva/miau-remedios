import 'package:flutter/material.dart';

import '../miau_account_panel.dart';

/// Swipeable introduction, adapted from Miauboxd. No medication or account
/// data is changed until the user finishes their local profile.
class MiauWelcomePage extends StatefulWidget {
  const MiauWelcomePage({
    super.key,
    required this.mascot,
    required this.onFinished,
    this.accountPanel = const MiauAccountPanel(welcome: true),
  });

  final Widget mascot;
  final Future<void> Function(String name) onFinished;
  final Widget accountPanel;

  @override
  State<MiauWelcomePage> createState() => _MiauWelcomePageState();
}

class _MiauWelcomePageState extends State<MiauWelcomePage> {
  static const _count = 4;
  final _pages = PageController();
  final _name = TextEditingController();
  final _form = GlobalKey<FormState>();
  int _page = 0;
  bool _saving = false;

  @override
  void dispose() {
    _pages.dispose();
    _name.dispose();
    super.dispose();
  }

  void _go(int page) {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    _pages.animateToPage(page,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await widget.onFinished(_name.text.trim());
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Não foi possível salvar. Tente novamente.')),
      );
    }
  }

  Widget _feature(IconData icon, String title, String description) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: colors.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(description),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slide(
      Widget illustration, String title, String body, List<Widget> content) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: illustration),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium),
              const SizedBox(height: 10),
              Text(body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge),
              const SizedBox(height: 20),
              ...content,
            ],
          ),
        ),
      ),
    );
  }

  Widget _illustration(IconData icon) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Icon(icon, size: 48, color: colors.onPrimaryContainer),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                child: Row(
                  children: [
                    for (var i = 0; i < _count; i++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Semantics(
                            label: 'Etapa ${i + 1} de $_count',
                            selected: i == _page,
                            child: Container(
                              height: 5,
                              decoration: BoxDecoration(
                                color: i <= _page
                                    ? colors.primary
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics:
                      _saving ? const NeverScrollableScrollPhysics() : null,
                  onPageChanged: (page) => setState(() => _page = page),
                  children: [
                    _slide(
                        widget.mascot,
                        'Boas-vindas ao Miau Remédios!',
                        'Organize sua rotina de medicamentos e acompanhe suas doses no seu ritmo.',
                        [
                          _feature(
                              Icons.medication_outlined,
                              'Seus medicamentos',
                              'Cadastre os remédios, doses e horários conforme a prescrição.'),
                          _feature(Icons.favorite_border_rounded, 'Sua rotina',
                              'Acompanhe os lembretes, registros e o seu gatinho.'),
                        ]),
                    _slide(
                        _illustration(Icons.alarm_rounded),
                        'Configure seus lembretes',
                        'Escolha como deseja ser avisada ou avisado quando chegar a hora de uma dose.',
                        [
                          _feature(
                              Icons.notifications_active_outlined,
                              'Notificações e alarmes',
                              'Escolha Som Miau, Alarme, os dois ou apenas notificação. Autorize as notificações e alarmes nas configurações do aparelho.'),
                          _feature(
                              Icons.schedule_rounded,
                              'Horários e intervalos',
                              'Cadastre horários fixos ou intervalos prescritos. O app pode sugerir horários sem mudar a frequência prescrita.'),
                          _feature(Icons.snooze_rounded, 'Adiar lembretes',
                              'Adie um lembrete quando precisar. O aviso não substitui orientações profissionais sobre o uso do medicamento.'),
                        ]),
                    _slide(
                        _illustration(Icons.fact_check_outlined),
                        'Acompanhe seu histórico',
                        'Registre as doses e confira sua rotina sempre que precisar.',
                        [
                          _feature(
                              Icons.check_circle_outline_rounded,
                              'Registros de doses',
                              'Marque quando tomou seu medicamento e consulte o histórico.'),
                          _feature(Icons.picture_as_pdf_outlined, 'Relatórios',
                              'Veja seus registros e exporte relatórios em PDF para compartilhar, se desejar.'),
                          _feature(Icons.pets_rounded, 'Seu gatinho',
                              'Personalize o gatinho com os itens da loja e acompanhe o estoque dos medicamentos.'),
                        ]),
                    _slide(
                        _illustration(Icons.person_outline_rounded),
                        'Vamos personalizar?',
                        'Entre na Conta Miau, crie uma conta ou use o aplicativo sem cadastro.',
                        [
                          widget.accountPanel,
                          const SizedBox(height: 16),
                          Form(
                            key: _form,
                            child: TextFormField(
                              key: const Key('welcome-name'),
                              controller: _name,
                              enabled: !_saving,
                              textCapitalization: TextCapitalization.words,
                              decoration: const InputDecoration(
                                labelText: 'Como podemos chamar você?',
                                prefixIcon: Icon(Icons.badge_outlined),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                      ? 'Informe seu nome para continuar.'
                                      : null,
                              onFieldSubmitted: (_) => _finish(),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                              'A conta é opcional. Seus medicamentos ficam neste aparelho.',
                              textAlign: TextAlign.center),
                        ]),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('${_page + 1}/$_count'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            if (_page > 0) ...[
                              IconButton(
                                tooltip: 'Voltar',
                                onPressed:
                                    _saving ? null : () => _go(_page - 1),
                                icon: const Icon(Icons.arrow_back_rounded),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: FilledButton(
                                onPressed: _saving
                                    ? null
                                    : _page == _count - 1
                                        ? _finish
                                        : () => _go(_page + 1),
                                child: Text(_page == _count - 1
                                    ? 'Começar a usar'
                                    : 'Continuar'),
                              ),
                            ),
                          ],
                        ),
                        if (_page < _count - 1)
                          TextButton(
                            onPressed: () => _go(_count - 1),
                            child: const Text('Pular apresentação'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
