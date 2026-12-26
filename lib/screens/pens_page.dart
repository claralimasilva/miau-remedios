part of '../main.dart';

enum _PenSection {
  summary('Resumo'),
  applications('Aplicações'),
  symptoms('Sintomas'),
  body('Peso e medidas'),
  catalog('Catálogo');

  const _PenSection(this.label);
  final String label;
}

const _penEmptyIngredientHint = 'ex.: semaglutida';

// Os TextEditingController dos diálogos não são descartados ao fechar: a
// animação de saída do diálogo ainda desenha o campo e descartar antes
// quebra a tela. Sem ouvintes, não há vazamento; o coletor os recolhe.

/// Aba Canetas: diário de aplicações, sintomas, peso e medidas, estoque,
/// catálogo conferido e relatório. Não calcula nem sugere doses.
class PensPage extends StatefulWidget {
  const PensPage({super.key, PenStore? diary, this.now = DateTime.now})
      : _diary = diary;

  final PenStore? _diary;
  final DateTime Function() now;

  @override
  State<PensPage> createState() => _PensPageState();
}

class _PensPageState extends State<PensPage> {
  _PenSection _section = _PenSection.summary;
  String _query = '';
  PenGroup? _group;
  int _reportDays = 0; // 0 = todo o período

  PenStore get diary => widget._diary ?? penStore;

  @override
  void initState() {
    super.initState();
    if (!diary.isLoaded) diary.load();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _guarded(Future<void> Function() action) async {
    try {
      await action();
    } on ArgumentError catch (e) {
      _toast('${e.message}');
    } on StateError catch (e) {
      _toast(e.message);
    }
  }

  Future<void> _openUrl(String url) async {
    try {
      final ok =
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) _toast('Não foi possível abrir o link.');
    } catch (_) {
      _toast('Não foi possível abrir o link.');
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: diary,
        builder: (context, _) {
          if (!diary.isLoaded) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 96),
            children: [
              Text('Canetas',
                  style: TextStyle(
                      fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
              Text('Seu diário de aplicações, sintomas, peso e medidas.',
                  style: TextStyle(color: muted)),
              const SizedBox(height: 12),
              _notice(
                  Icons.info_outline,
                  'Este espaço guarda o que você registra, neste aparelho. '
                  'O app não calcula doses, não sugere ajustes ou trocas e não compara canetas. '
                  'Siga sempre a prescrição.'),
              if (diary.loadFailed) ...[
                const SizedBox(height: 10),
                _notice(
                    Icons.warning_amber_rounded,
                    'Não foi possível ler os dados salvos das canetas. Nada foi apagado ou alterado; '
                    'por segurança, novos registros ficam bloqueados até a leitura funcionar.'),
              ],
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in _PenSection.values)
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _section == s,
                    onSelected: (_) => setState(() => _section = s),
                  ),
              ]),
              const SizedBox(height: 16),
              ...switch (_section) {
                _PenSection.summary => _summary(),
                _PenSection.applications => _applications(),
                _PenSection.symptoms => _symptoms(),
                _PenSection.body => _bodySection(),
                _PenSection.catalog => _catalog(),
              },
            ],
          );
        },
      );

  Widget _notice(IconData icon, String text) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: alertSurface,
          border: Border.all(color: alertBorder),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: deepPink, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text, style: TextStyle(color: ink, fontSize: 12))),
        ]),
      );

  Widget _card({required Widget child, Key? key}) => Container(
        key: key,
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(22)),
        child: child,
      );

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                color: ink, fontSize: 17, fontWeight: FontWeight.w800)),
      );

  Widget _badge(String text, {bool strong = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: strong ? softPink : blush,
          border: Border.all(color: alertBorder),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text,
            style: TextStyle(
                color: strong ? deepPink : muted,
                fontSize: 11,
                fontWeight: FontWeight.w700)),
      );

  String _num1(double v) => v.toStringAsFixed(1).replaceAll('.', ',');

  // -------------------------------------------------------------- resumo

  List<Widget> _summary() {
    final pens = diary.pens;
    return [
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          key: const ValueKey('pens-add'),
          style: FilledButton.styleFrom(backgroundColor: pink),
          onPressed: () => setState(() => _section = _PenSection.catalog),
          icon: const Icon(Icons.add),
          label: const Text('Adicionar caneta'),
        ),
        if (pens.isNotEmpty)
          OutlinedButton.icon(
            key: const ValueKey('pens-register'),
            onPressed: _addApplication,
            icon: const Icon(Icons.vaccines_outlined),
            label: const Text('Registrar aplicação'),
          ),
      ]),
      const SizedBox(height: 14),
      if (pens.isEmpty)
        const EmptyState(
            text:
                'Nenhuma caneta cadastrada. Faça um cadastro personalizado ou escolha uma apresentação verificada, quando disponível.')
      else
        for (final pen in pens) _penCard(pen),
      if (diary.outOfStock.isNotEmpty)
        _notice(Icons.inventory_2_outlined,
            'Estoque informado zerado: ${diary.outOfStock.map((p) => p.name).join(', ')}.'),
      if (pens.isNotEmpty) ...[
        const SizedBox(height: 12),
        _title('Evolução do peso'),
        _weightChart(),
        const SizedBox(height: 12),
        for (final pen in pens) _pkCard(pen),
      ],
      const SizedBox(height: 4),
      _reportCard(),
    ];
  }

  Widget _penCard(PenSetup pen) {
    final selection = pen.selection;
    final product = selection?.product;
    final last = diary.applications.where((a) => a.penId == pen.id).firstOrNull;
    return _card(
      key: ValueKey('pen-${pen.id}'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
              child: Text(pen.name,
                  style: TextStyle(
                      color: ink, fontSize: 18, fontWeight: FontWeight.w800))),
          PopupMenuButton<String>(
            tooltip: 'Mais opções da caneta',
            icon: Icon(Icons.more_vert, color: muted),
            onSelected: (v) async {
              if (v == 'stock') await _editStock(pen);
              if (v == 'source') _showSources(pen);
              if (v == 'remove') await _removePen(pen);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'stock',
                  child: ListTile(
                      leading: Icon(Icons.inventory_2_outlined),
                      title: Text('Informar estoque'))),
              if (product != null)
                const PopupMenuItem(
                    value: 'source',
                    child: ListTile(
                        leading: Icon(Icons.fact_check_outlined),
                        title: Text('Registro e fontes'))),
              const PopupMenuItem(
                  value: 'remove',
                  child: ListTile(
                      leading: Icon(Icons.delete_outline),
                      title: Text('Remover caneta'))),
            ],
          ),
        ]),
        if (pen.ingredient.isNotEmpty)
          Text(pen.ingredient, style: TextStyle(color: muted)),
        if (pen.presentation.isNotEmpty)
          Text(pen.presentation, style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (product != null) _badge(product.group.title, strong: true),
          if (product != null)
            _badge('Registro ${product.registrationNumber}')
          else
            _badge('Cadastro personalizado'),
        ]),
        const SizedBox(height: 8),
        Text(
            pen.stock == null
                ? 'Estoque não informado'
                : 'Estoque informado: ${_num1(pen.stock!).replaceAll(RegExp(r',0$'), '')} ${pen.stockUnit.label}',
            style: TextStyle(color: ink, fontSize: 13)),
        Text(
            last == null
                ? 'Nenhuma aplicação registrada'
                : 'Última aplicação registrada: ${DateFormat('dd/MM/yyyy HH:mm').format(last.at)} · ${last.doseLabel}',
            style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (product != null) ..._leafletButtons(product),
        ]),
      ]),
    );
  }

  List<Widget> _leafletButtons(PenProduct product) => [
        OutlinedButton.icon(
          onPressed: () => _openUrl(product.bulaUri.toString()),
          icon: const Icon(Icons.menu_book_outlined),
          label: const Text('Ver bula oficial'),
        ),
        if (product.leafletUrl != null)
          OutlinedButton.icon(
            onPressed: () => _openUrl(product.leafletUrl!),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Bula do fabricante'),
          ),
      ];

  void _showSources(PenSetup pen) {
    final s = pen.selection;
    if (s == null) return;
    final p = s.product;
    showMiauDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text('Registro e fontes', style: TextStyle(color: ink)),
        content: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: _productFacts(p, presentation: s.presentation)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))
        ],
      ),
    );
  }

  List<Widget> _productFacts(PenProduct p, {PenPresentation? presentation}) {
    Widget line(String k, String v) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: '$k: ',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                TextSpan(text: v, style: TextStyle(color: ink)),
              ]),
              style: const TextStyle(fontSize: 12)),
        );
    return [
      line('Princípio ativo', p.activeIngredient),
      line('Empresa', p.holder),
      line('Categoria', p.category),
      line('Registro', p.registrationNumber),
      line('Processo finalizado em', p.registrationFinalized),
      line('Validade do registro', p.registrationValidUntil),
      if (presentation != null) ...[
        line('Apresentação (CMED)', presentation.cmedDescription),
        line('Código da apresentação', presentation.registrationCode),
      ],
      line('Indicação', '${p.indicationText} · ${p.group.title}'),
      Text(p.group.explanation, style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 4),
      if (p.indicationSourceUrl.isNotEmpty)
        TextButton(
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          onPressed: () => _openUrl(p.indicationSourceUrl),
          child: Text('Fonte da indicação: ${p.indicationSourceLabel}',
              textAlign: TextAlign.left, style: const TextStyle(fontSize: 12)),
        ),
      if (p.note != null)
        Text(p.note!, style: TextStyle(color: muted, fontSize: 11)),
      line('Consultado em', penCatalogConsultedOn),
      TextButton(
        style: TextButton.styleFrom(
            padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
        onPressed: () => _openUrl(penCmedSourceUrl),
        child: const Text('Fonte das apresentações: lista CMED (Anvisa)',
            style: TextStyle(fontSize: 12)),
      ),
      TextButton(
        style: TextButton.styleFrom(
            padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
        onPressed: () => _openUrl(penAnvisaDataUrl),
        child: const Text('Fonte do registro: dados abertos da Anvisa',
            style: TextStyle(fontSize: 12)),
      ),
      Text(
          'Confirme sempre no Bulário e na embalagem. Registro ativo na data da consulta não garante comercialização.',
          style: TextStyle(color: muted, fontSize: 11)),
    ];
  }

  Future<void> _removePen(PenSetup pen) async {
    final count = diary.applications.where((a) => a.penId == pen.id).length;
    final ok = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text('Remover ${pen.name}?', style: TextStyle(color: ink)),
        content: Text(
            count == 0
                ? 'A caneta será removida do diário.'
                : 'A caneta e as $count aplicação(ões) registradas com ela serão apagadas deste aparelho. Sintomas, peso e medidas permanecem.',
            style: TextStyle(color: ink)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remover')),
        ],
      ),
    );
    if (ok == true) await _guarded(() => diary.removePen(pen.id));
  }

  Future<void> _editStock(PenSetup pen) async {
    final controller = TextEditingController(
        text: pen.stock == null
            ? ''
            : _num1(pen.stock!).replaceAll(RegExp(r',0$'), ''));
    var unit = pen.stockUnit;
    final saved = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Estoque de ${pen.name}', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Informe quanto você tem. Com "aplicações", cada registro desconta 1 automaticamente.',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Quantidade'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<StockUnit>(
                initialValue: unit,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Unidade'),
                items: [
                  for (final u in StockUnit.values)
                    DropdownMenuItem(value: u, child: Text(u.label)),
                ],
                onChanged: (u) => setLocal(() => unit = u ?? unit),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Salvar')),
          ],
        ),
      ),
    );
    final text = controller.text.trim();
    if (saved != true) return;
    final value = text.isEmpty ? null : _parse(text);
    if (text.isNotEmpty && (value == null || value < 0)) {
      _toast('Informe um número válido para o estoque.');
      return;
    }
    await _guarded(() => diary.setStock(pen.id, value, unit));
  }

  double? _parse(String text) =>
      double.tryParse(text.trim().replaceAll(',', '.'));

  // ------------------------------------------------------------ gráficos

  Widget _weightChart() {
    final entries = diary.body.where((b) => b.weightKg != null).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    if (entries.length < 2) {
      return Text(
          'Registre ao menos dois pesos (aba Peso e medidas) para ver a evolução.',
          style: TextStyle(color: muted, fontSize: 12));
    }
    return _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      MiauLineChart(
        points: [for (final e in entries) ChartPoint(e.date, e.weightKg!)],
        lineColor: pink,
        textColor: muted,
        gridColor: progressTrack,
        semanticsLabel:
            'Gráfico de peso em kg, de ${_num1(entries.first.weightKg!)} em ${DateFormat('dd/MM/yyyy').format(entries.first.date)} a ${_num1(entries.last.weightKg!)} em ${DateFormat('dd/MM/yyyy').format(entries.last.date)}',
      ),
      const SizedBox(height: 6),
      Text(
          'Primeiro registro: ${_num1(entries.first.weightKg!)} kg · último: ${_num1(entries.last.weightKg!)} kg',
          style: TextStyle(color: muted, fontSize: 12)),
    ]));
  }

  Widget _pkCard(PenSetup pen) {
    final selection = pen.selection;
    final pk = pen.pk;
    final apps = diary.applications.where((a) => a.penId == pen.id).toList()
      ..sort((a, b) => a.at.compareTo(b.at));
    final title = _title('Estimativa teórica · ${pen.name}');
    Widget wrap(List<Widget> children) => _card(
        key: ValueKey('pk-${pen.id}'),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, ...children]));
    if (selection == null || pk == null || !pk.supportsCurve) {
      return wrap([
        Text(
            selection == null
                ? 'Caneta personalizada: sem parâmetros oficiais verificáveis, a curva não é gerada.'
                : 'A bula lida não traz meia-vida e tempo até o pico para ${selection.product.commercialName}. Sem parâmetros adequados, a curva não é gerada.',
            style: TextStyle(color: muted, fontSize: 12)),
      ]);
    }
    if (apps.isEmpty) {
      return wrap([
        Text('Registre aplicações desta caneta para ver a estimativa.',
            style: TextStyle(color: muted, fontSize: 12)),
      ]);
    }
    final units = apps.map((a) => a.doseUnit.trim().toLowerCase()).toSet();
    if (units.length != 1) {
      return wrap([
        Text(
            'As aplicações usam unidades de dose diferentes (${units.join(', ')}); a curva exige uma unidade única e não é gerada.',
            style: TextStyle(color: muted, fontSize: 12)),
      ]);
    }
    final now = widget.now();
    final from = [
      now.subtract(const Duration(days: 56)),
      apps.first.at.subtract(const Duration(days: 1)),
    ].reduce((a, b) => a.isAfter(b) ? a : b);
    final estimate = estimateRelativeExposure(
      pk: pk,
      doses: [for (final a in apps) PkDose(a.at, a.doseAmount)],
      from: from,
      to: now,
    );
    if (estimate == null) {
      return wrap([
        Text('Não foi possível gerar a estimativa com os dados informados.',
            style: TextStyle(color: muted, fontSize: 12)),
      ]);
    }
    final source = selection.product;
    final tmax = pk.tmaxMinHours == pk.tmaxMaxHours
        ? '${pk.tmaxMinHours!.toStringAsFixed(0)} h'
        : '${pk.tmaxMinHours!.toStringAsFixed(0)} a ${pk.tmaxMaxHours!.toStringAsFixed(0)} h';
    return wrap([
      _notice(
          Icons.science_outlined,
          'ESTIMATIVA TEÓRICA. Não é a concentração medida no seu sangue e não prevê o seu resultado. '
          'É um cálculo simples a partir de parâmetros da bula, com as aplicações que você registrou.'),
      const SizedBox(height: 10),
      MiauLineChart(
        points: [
          for (final p in estimate.points)
            ChartPoint(p.at, (p.low + p.high) / 2)
        ],
        bandLow: [for (final p in estimate.points) ChartPoint(p.at, p.low)],
        bandHigh: [for (final p in estimate.points) ChartPoint(p.at, p.high)],
        lineColor: deepPink,
        textColor: muted,
        gridColor: progressTrack,
        dots: false,
        minY: 0,
        valueFormat: (v) => v.toStringAsFixed(1).replaceAll('.', ','),
        semanticsLabel:
            'Estimativa teórica de exposição relativa de ${pen.name}, não é concentração medida no sangue',
      ),
      const SizedBox(height: 6),
      Text(
          'Eixo vertical: exposição relativa (1,0 = pico de uma aplicação com a maior dose registrada, '
          '${estimate.referenceAmount.toString().replaceAll('.', ',')} ${apps.first.doseUnit}). A faixa cobre a variação do tempo até o pico informada na bula.',
          style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 4),
      Text(
          'Parâmetros usados (bula profissional, ${source.registrationNumber}): meia-vida ${pk.halfLifeHours.toStringAsFixed(0)} h; tempo até o pico $tmax. '
          'Trecho: ${pk.quote}.',
          style: TextStyle(color: muted, fontSize: 11)),
      if (source.leafletUrl != null)
        TextButton(
          style: TextButton.styleFrom(
              padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
          onPressed: () => _openUrl(source.leafletUrl!),
          child:
              const Text('Abrir a bula citada', style: TextStyle(fontSize: 12)),
        ),
    ]);
  }

  // ----------------------------------------------------------- relatório

  Widget _reportCard() => _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Relatório para acompanhamento médico'),
          Text(
              'Reúne as aplicações, sintomas, peso e medidas que você registrou. Não inclui a estimativa teórica nem recomendações.',
              style: TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (days, label) in [
              (30, '30 dias'),
              (90, '90 dias'),
              (0, 'Tudo')
            ])
              ChoiceChip(
                  label: Text(label),
                  selected: _reportDays == days,
                  onSelected: (_) => setState(() => _reportDays = days)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
                key: const ValueKey('pens-export-csv'),
                onPressed: _exportCsv,
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('CSV')),
            OutlinedButton.icon(
                key: const ValueKey('pens-export-pdf'),
                onPressed: _exportPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF')),
          ]),
        ]),
      );

  PenReportData _reportData() {
    final now = widget.now();
    return PenReportData.fromStore(diary,
        generatedAt: now,
        from: _reportDays == 0
            ? null
            : now.subtract(Duration(days: _reportDays - 1)),
        to: _reportDays == 0 ? null : now);
  }

  Future<void> _exportCsv() async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(buildPenReportCsv(_reportData()),
              mimeType: 'text/csv', name: 'miau-remedios-canetas.csv')
        ],
        text: 'Relatório de canetas do Miau Remédios',
      ));
    } catch (_) {
      _toast('Não foi possível exportar o relatório.');
    }
  }

  Future<void> _exportPdf() async {
    try {
      await Printing.sharePdf(
        bytes: await buildPenReportPdf(_reportData()),
        filename: 'miau-remedios-canetas.pdf',
      );
    } catch (_) {
      _toast('Não foi possível exportar o relatório.');
    }
  }

  // ---------------------------------------------------------- aplicações

  List<Widget> _applications() {
    final apps = diary.applications;
    return [
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: pink),
        onPressed: diary.pens.isEmpty ? null : _addApplication,
        icon: const Icon(Icons.add),
        label: const Text('Registrar aplicação'),
      ),
      if (diary.pens.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Cadastre uma caneta antes de registrar aplicações.',
                style: TextStyle(color: muted, fontSize: 12))),
      const SizedBox(height: 12),
      if (apps.isEmpty)
        const EmptyState(text: 'Nenhuma aplicação registrada.')
      else
        for (final a in apps)
          _card(
            key: ValueKey('app-${a.id}'),
            child: Row(children: [
              Icon(Icons.vaccines_outlined, color: pink),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(diary.penById(a.penId)?.name ?? 'Caneta removida',
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w800)),
                    Text(
                        '${DateFormat('dd/MM/yyyy HH:mm').format(a.at)} · dose prescrita informada: ${a.doseLabel} · ${a.site.label}',
                        style: TextStyle(color: muted, fontSize: 12)),
                    if (a.note.isNotEmpty)
                      Text(a.note,
                          style: TextStyle(color: muted, fontSize: 12)),
                  ])),
              IconButton(
                tooltip: 'Excluir aplicação',
                onPressed: () => _confirmDelete(
                    'Excluir esta aplicação?',
                    a.stockDeducted > 0
                        ? 'O desconto de estoque feito neste registro será devolvido.'
                        : 'O registro será apagado deste aparelho.',
                    () => diary.removeApplication(a.id)),
                icon: Icon(Icons.delete_outline, color: muted),
              ),
            ]),
          ),
    ];
  }

  Future<void> _confirmDelete(
      String title, String body, Future<void> Function() action) async {
    final ok = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text(title, style: TextStyle(color: ink)),
        content: Text(body, style: TextStyle(color: ink)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Excluir')),
        ],
      ),
    );
    if (ok == true) await _guarded(action);
  }

  Future<DateTime?> _pickDateTime(BuildContext ctx, DateTime initial) async {
    final now = widget.now();
    final date = await showDatePicker(
      context: ctx,
      initialDate: initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year, now.month, now.day),
      locale: const Locale('pt', 'BR'),
    );
    if (date == null || !ctx.mounted) return null;
    final time = await showTimePicker(
        context: ctx, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _addApplication() async {
    if (diary.pens.isEmpty) return;
    var penId = diary.pens.first.id;
    var at = widget.now();
    var site = InjectionSite.abdomen;
    var unit = 'mg';
    final dose = TextEditingController();
    final note = TextEditingController();
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Registrar aplicação', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Registre uma aplicação que você já fez. Informe a dose que consta na sua prescrição; o app não calcula nem sugere doses.',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              if (diary.pens.length > 1)
                DropdownButtonFormField<int>(
                  initialValue: penId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Caneta'),
                  items: [
                    for (final p in diary.pens)
                      DropdownMenuItem(value: p.id, child: Text(p.name)),
                  ],
                  onChanged: (v) => setLocal(() => penId = v ?? penId),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: pink),
                title: const Text('Data e hora'),
                subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(at),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                onTap: () async {
                  final picked = await _pickDateTime(ctx, at);
                  if (picked != null) setLocal(() => at = picked);
                },
              ),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const ValueKey('app-dose'),
                    controller: dose,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Dose prescrita (informada)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: DropdownButtonFormField<String>(
                    initialValue: unit,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Unidade'),
                    items: const [
                      DropdownMenuItem(value: 'mg', child: Text('mg')),
                      DropdownMenuItem(value: 'mcg', child: Text('mcg')),
                      DropdownMenuItem(value: 'unidades', child: Text('unid.')),
                    ],
                    onChanged: (v) => setLocal(() => unit = v ?? unit),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              DropdownButtonFormField<InjectionSite>(
                initialValue: site,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Local da aplicação'),
                items: [
                  for (final s in InjectionSite.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (v) => setLocal(() => site = v ?? site),
              ),
              TextField(
                controller: note,
                decoration:
                    const InputDecoration(labelText: 'Observação (opcional)'),
              ),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('app-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final value = _parse(dose.text);
                if (value == null || value <= 0) {
                  setLocal(() =>
                      error = 'Informe a dose prescrita (maior que zero).');
                } else if (at.isAfter(widget.now())) {
                  setLocal(
                      () => error = 'A aplicação não pode estar no futuro.');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    final amount = _parse(dose.text);
    final noteText = note.text;
    if (saved != true || amount == null) return;
    await _guarded(() => diary.addApplication(
        penId: penId,
        at: at,
        doseAmount: amount,
        doseUnit: unit,
        site: site,
        note: noteText));
  }

  // ------------------------------------------------------------ sintomas

  List<Widget> _symptoms() {
    final list = diary.symptoms;
    final chart = list.reversed.toList();
    return [
      FilledButton.icon(
        key: const ValueKey('symptom-add'),
        style: FilledButton.styleFrom(backgroundColor: pink),
        onPressed: _addSymptom,
        icon: const Icon(Icons.add),
        label: const Text('Registrar sintoma'),
      ),
      const SizedBox(height: 12),
      if (chart.length >= 2)
        _card(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Intensidade ao longo do tempo'),
          MiauLineChart(
            points: [
              for (final s in chart) ChartPoint(s.at, s.intensity.toDouble())
            ],
            lineColor: deepPink,
            textColor: muted,
            gridColor: progressTrack,
            minY: 0,
            maxY: 5,
            valueFormat: (v) => v.toStringAsFixed(0),
            semanticsLabel:
                'Gráfico da intensidade dos sintomas registrados, de 1 a 5',
          ),
          Text('1 = muito leve · 5 = muito forte. Todos os sintomas juntos.',
              style: TextStyle(color: muted, fontSize: 11)),
        ])),
      if (list.isEmpty)
        const EmptyState(text: 'Nenhum sintoma registrado.')
      else
        for (final s in list)
          _card(
            key: ValueKey('sym-${s.id}'),
            child: Row(children: [
              Icon(Icons.healing_outlined, color: pink),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(s.name,
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w800)),
                    Text(
                        '${DateFormat('dd/MM/yyyy HH:mm').format(s.at)} · ${s.intensity} - ${intensityLabels[s.intensity]}',
                        style: TextStyle(color: muted, fontSize: 12)),
                    if (s.note.isNotEmpty)
                      Text(s.note,
                          style: TextStyle(color: muted, fontSize: 12)),
                  ])),
              IconButton(
                tooltip: 'Excluir sintoma',
                onPressed: () => _confirmDelete(
                    'Excluir este sintoma?',
                    'O registro será apagado deste aparelho.',
                    () => diary.removeSymptom(s.id)),
                icon: Icon(Icons.delete_outline, color: muted),
              ),
            ]),
          ),
    ];
  }

  Future<void> _addSymptom() async {
    var at = widget.now();
    var intensity = 2;
    final name = TextEditingController();
    final note = TextEditingController();
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Registrar sintoma', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final s in symptomSuggestions)
                  ActionChip(
                      label: Text(s, style: const TextStyle(fontSize: 12)),
                      onPressed: () => setLocal(() => name.text = s)),
              ]),
              TextField(
                key: const ValueKey('symptom-name'),
                controller: name,
                decoration: const InputDecoration(labelText: 'Sintoma'),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: pink),
                title: const Text('Data e hora'),
                subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(at),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                onTap: () async {
                  final picked = await _pickDateTime(ctx, at);
                  if (picked != null) setLocal(() => at = picked);
                },
              ),
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Intensidade: ${intensityLabels[intensity]}',
                      style:
                          TextStyle(color: ink, fontWeight: FontWeight.w700))),
              Slider(
                key: const ValueKey('symptom-intensity'),
                value: intensity.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                label: '$intensity',
                onChanged: (v) => setLocal(() => intensity = v.round()),
              ),
              TextField(
                controller: note,
                decoration:
                    const InputDecoration(labelText: 'Observação (opcional)'),
              ),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('symptom-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                if (name.text.trim().isEmpty) {
                  setLocal(() => error = 'Informe o sintoma.');
                } else if (at.isAfter(widget.now())) {
                  setLocal(() => error = 'O sintoma não pode estar no futuro.');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    final nameText = name.text, noteText = note.text;
    if (saved != true) return;
    await _guarded(() => diary.addSymptom(
        at: at, name: nameText, intensity: intensity, note: noteText));
  }

  // ------------------------------------------------------ peso e medidas

  List<Widget> _bodySection() {
    final list = diary.body;
    final waist =
        list.where((b) => b.waistCm != null).toList().reversed.toList();
    return [
      FilledButton.icon(
        key: const ValueKey('body-add'),
        style: FilledButton.styleFrom(backgroundColor: pink),
        onPressed: _addBody,
        icon: const Icon(Icons.add),
        label: const Text('Registrar peso ou medidas'),
      ),
      const SizedBox(height: 12),
      _weightChart(),
      if (waist.length >= 2)
        _card(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Cintura (cm)'),
          MiauLineChart(
            points: [for (final e in waist) ChartPoint(e.date, e.waistCm!)],
            lineColor: deepPink,
            textColor: muted,
            gridColor: progressTrack,
            semanticsLabel: 'Gráfico da medida da cintura em centímetros',
          ),
        ])),
      if (list.isEmpty)
        const EmptyState(text: 'Nenhum peso ou medida registrado.')
      else
        for (final e in list)
          _card(
            key: ValueKey('body-${e.id}'),
            child: Row(children: [
              Icon(Icons.monitor_weight_outlined, color: pink),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(DateFormat('dd/MM/yyyy').format(e.date),
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w800)),
                    Text(
                        [
                          if (e.weightKg != null)
                            'Peso ${_num1(e.weightKg!)} kg',
                          if (e.waistCm != null)
                            'cintura ${_num1(e.waistCm!)} cm',
                          if (e.hipCm != null) 'quadril ${_num1(e.hipCm!)} cm',
                          if (e.abdomenCm != null)
                            'abdômen ${_num1(e.abdomenCm!)} cm',
                          if (e.armCm != null) 'braço ${_num1(e.armCm!)} cm',
                          if (e.thighCm != null) 'coxa ${_num1(e.thighCm!)} cm',
                        ].join(' · '),
                        style: TextStyle(color: muted, fontSize: 12)),
                  ])),
              IconButton(
                tooltip: 'Excluir registro',
                onPressed: () => _confirmDelete(
                    'Excluir este registro?',
                    'O registro será apagado deste aparelho.',
                    () => diary.removeBody(e.id)),
                icon: Icon(Icons.delete_outline, color: muted),
              ),
            ]),
          ),
    ];
  }

  Future<void> _addBody() async {
    var date = widget.now();
    final fields = {
      for (final k in [
        'Peso (kg)',
        'Cintura (cm)',
        'Quadril (cm)',
        'Abdômen (cm)',
        'Braço (cm)',
        'Coxa (cm)'
      ])
        k: TextEditingController()
    };
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Peso e medidas', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: pink),
                title: const Text('Data'),
                subtitle: Text(DateFormat('dd/MM/yyyy').format(date),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                onTap: () async {
                  final now = widget.now();
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: date,
                    firstDate: DateTime(now.year - 5),
                    lastDate: DateTime(now.year, now.month, now.day),
                    locale: const Locale('pt', 'BR'),
                  );
                  if (picked != null) setLocal(() => date = picked);
                },
              ),
              for (final entry in fields.entries)
                TextField(
                  key: ValueKey('body-${entry.key}'),
                  controller: entry.value,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: entry.key),
                ),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('body-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final values = fields.values.map((c) => c.text.trim()).toList();
                if (values.every((v) => v.isEmpty)) {
                  setLocal(() => error = 'Informe o peso ou uma medida.');
                } else if (values
                    .any((v) => v.isNotEmpty && _parse(v) == null)) {
                  setLocal(() => error = 'Use apenas números.');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    double? v(String k) =>
        fields[k]!.text.trim().isEmpty ? null : _parse(fields[k]!.text);
    final values = [
      v('Peso (kg)'),
      v('Cintura (cm)'),
      v('Quadril (cm)'),
      v('Abdômen (cm)'),
      v('Braço (cm)'),
      v('Coxa (cm)'),
    ];
    if (saved != true) return;
    await _guarded(() => diary.addBody(
        date: date,
        weightKg: values[0],
        waistCm: values[1],
        hipCm: values[2],
        abdomenCm: values[3],
        armCm: values[4],
        thighCm: values[5]));
  }

  // ------------------------------------------------------------ catálogo

  List<Widget> _catalog() {
    final results = searchPenCatalog(_query, group: _group);
    return [
      OutlinedButton.icon(
        key: const ValueKey('pens-custom'),
        onPressed: () => _addCustomPen(),
        icon: const Icon(Icons.edit_note),
        label: const Text('Cadastro personalizado'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('pens-search'),
        decoration: InputDecoration(
          labelText: 'Buscar por nome, princípio ativo, empresa ou registro',
          prefixIcon: Icon(Icons.search, color: muted),
        ),
        onChanged: (v) => setState(() => _query = v),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ChoiceChip(
            label: const Text('Todas'),
            selected: _group == null,
            onSelected: (_) => setState(() => _group = null)),
        for (final g in PenGroup.values)
          ChoiceChip(
              label: Text(g.title),
              selected: _group == g,
              onSelected: (_) =>
                  setState(() => _group = _group == g ? null : g)),
      ]),
      const SizedBox(height: 8),
      Text(
          'Registros ativos conferidos em $penCatalogConsultedOn nos dados abertos e na lista CMED da Anvisa. '
          'A seleção depende de evidência de cada apresentação. Enquanto não verificada, use o cadastro personalizado. '
          'Confirme sempre a bula no Bulário e a embalagem. Esta lista não é recomendação nem comparação.',
          style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 12),
      if (results.isEmpty)
        const EmptyState(text: 'Nada encontrado. Use o cadastro personalizado.')
      else
        for (final group in PenGroup.values)
          if (results.any((p) => p.group == group)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 6),
              child: Text(group.title,
                  style: TextStyle(
                      color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Text(group.explanation,
                style: TextStyle(color: muted, fontSize: 11)),
            const SizedBox(height: 8),
            for (final p in results.where((p) => p.group == group))
              _productCard(p),
          ],
    ];
  }

  // Material (e não Container com cor): o toque do ExpansionTile e dos
  // ListTile precisa pintar o efeito sobre este fundo.
  Widget _productCard(PenProduct p) => Padding(
        key: ValueKey('product-${p.id}'),
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(p.commercialName,
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              subtitle: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${p.activeIngredient} · registro ${p.registrationNumber}',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  if (p.presentations.isEmpty ||
                      p.presentations.any((pr) => !p.canSelectPresentation(pr)))
                    Text(
                      p.isSelectable
                          ? 'Apresentações não verificadas'
                          : 'Não verificada',
                      key: ValueKey('unverified-${p.id}'),
                      style: TextStyle(
                        color: ink,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  _badge(p.indicationText, strong: p.hasVerifiedIndication),
                  _badge(switch (p.evidence) {
                    PenEvidence.leaflet => 'Bula lida',
                    PenEvidence.press => 'Imprensa: confirmar no Bulário',
                    PenEvidence.none => 'Sem fonte da indicação',
                  }),
                ]),
                const SizedBox(height: 8),
                ..._productFacts(p),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: _leafletButtons(p)),
                const SizedBox(height: 10),
                Text('Apresentações (lista CMED)',
                    style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
                if (p.presentations.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        'Ainda sem apresentação na lista CMED. Confira no Bulário ou use o cadastro personalizado.',
                        style: TextStyle(color: muted, fontSize: 12)),
                  ),
                if (!p.isSelectable)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                        'Não verificada: falta comprovação da bula oficial para cada apresentação. Indisponível para escolha no catálogo.',
                        style: TextStyle(
                            color: ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ),
                for (final pr in p.presentations)
                  ListTile(
                    key: ValueKey('presentation-${pr.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        pr.concentration.isEmpty
                            ? pr.cmedDescription
                            : pr.concentration,
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${pr.cmedDescription}\n${p.canSelectPresentation(pr) ? 'Apresentação verificada' : 'Apresentação não verificada'}',
                        style: TextStyle(color: muted, fontSize: 11)),
                    trailing: p.canSelectPresentation(pr)
                        ? TextButton(
                            onPressed: () => _useCatalogPresentation(p, pr),
                            child: const Text('Usar'),
                          )
                        : null,
                  ),
                if (p.presentations.isEmpty ||
                    p.presentations.any((pr) => !p.canSelectPresentation(pr)))
                  TextButton.icon(
                    onPressed: () => _addCustomPen(
                        name: p.commercialName, ingredient: p.activeIngredient),
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Cadastrar como personalizada'),
                  ),
              ],
            ),
          ),
        ),
      );

  Future<void> _useCatalogPresentation(
      PenProduct product, PenPresentation presentation) async {
    if (!product.canSelectPresentation(presentation)) return;
    final ok = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text('Usar esta apresentação?', style: TextStyle(color: ink)),
        content: SingleChildScrollView(
          child: Text(
              '${product.commercialName} · ${presentation.concentration}\n${presentation.cmedDescription}\n\n'
              'Apresentação comercial correspondente à bula oficial documentada. '
              'Compare com a embalagem e a prescrição. Isso não define dose nem frequência.',
              style: TextStyle(color: ink)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              key: const ValueKey('pens-confirm-use'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Usar apresentação')),
        ],
      ),
    );
    if (ok != true || !product.canSelectPresentation(presentation)) return;
    await _guarded(() async {
      await diary.addPen(
          catalogProductId: product.id, catalogPresentationId: presentation.id);
      if (mounted) setState(() => _section = _PenSection.summary);
    });
  }

  Future<void> _addCustomPen({String name = '', String ingredient = ''}) async {
    final n = TextEditingController(text: name);
    final i = TextEditingController(text: ingredient);
    final p = TextEditingController();
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Caneta personalizada', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Os dados ficam como você digitar, sem verificação de registro. A estimativa teórica não é gerada para cadastros personalizados.',
                  style: TextStyle(color: muted, fontSize: 12)),
              TextField(
                  key: const ValueKey('custom-name'),
                  controller: n,
                  decoration:
                      const InputDecoration(labelText: 'Nome da caneta')),
              TextField(
                  controller: i,
                  decoration: const InputDecoration(
                      labelText: 'Princípio ativo (opcional)',
                      hintText: _penEmptyIngredientHint)),
              TextField(
                  controller: p,
                  decoration: const InputDecoration(
                      labelText: 'Apresentação / concentração (opcional)')),
              if (error != null)
                Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!,
                        style:
                            const TextStyle(color: Colors.red, fontSize: 12))),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('custom-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                if (n.text.trim().isEmpty) {
                  setLocal(() => error = 'Informe o nome da caneta.');
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    final values = (n.text, i.text, p.text);
    if (saved != true) return;
    await _guarded(() async {
      await diary.addPen(
          customName: values.$1,
          customIngredient: values.$2,
          customPresentation: values.$3);
      if (mounted) setState(() => _section = _PenSection.summary);
    });
  }
}
