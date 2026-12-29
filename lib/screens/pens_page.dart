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

Future<void> openPensPage(BuildContext context, PenStore diary,
    {bool openCatalog = false}) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: const Text('Canetas')),
        body: SafeArea(
          child: PensPage(
            diary: diary,
            openCatalog: openCatalog,
            showHeading: false,
          ),
        ),
      ),
    ),
  );
}

/// Diário de aplicações, sintomas, peso e medidas, estoque,
/// catálogo conferido e relatório. Não calcula nem sugere doses.
class PensPage extends StatefulWidget {
  const PensPage({
    super.key,
    PenStore? diary,
    this.now = DateTime.now,
    this.openCatalog = false,
    this.showHeading = true,
  }) : _diary = diary;

  final bool openCatalog;
  final bool showHeading;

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
    if (widget.openCatalog) _section = _PenSection.catalog;
    if (!diary.isLoaded) diary.load();
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<String?> _runAction(Future<void> Function() action) async {
    try {
      await action();
      return null;
    } on ArgumentError catch (e) {
      return '${e.message}';
    } on StateError catch (e) {
      return e.message;
    } catch (_) {
      return 'Não foi possível salvar neste aparelho. Nada foi alterado.';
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

  Widget _inlineError(String message) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.error_outline, color: deepPink, size: 18),
          const SizedBox(width: 6),
          Expanded(
              child: Text(message,
                  style: TextStyle(
                      color: ink, fontSize: 12, fontWeight: FontWeight.w600))),
        ]),
      );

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
              if (widget.showHeading)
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
                    diary.loadErrorMessage ??
                        'Não foi possível ler os dados salvos das canetas. Nada foi apagado ou alterado; '
                            'por segurança, novos registros ficam bloqueados até a leitura funcionar.'),
                TextButton.icon(
                  onPressed: diary.isLoading ? null : diary.load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar ler novamente'),
                ),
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
            onPressed: diary.loadFailed ? null : _addApplication,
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
              PopupMenuItem(
                  value: 'stock',
                  enabled: !diary.loadFailed,
                  child: const ListTile(
                      leading: Icon(Icons.inventory_2_outlined),
                      title: Text('Informar estoque'))),
              if (product != null)
                const PopupMenuItem(
                    value: 'source',
                    child: ListTile(
                        leading: Icon(Icons.fact_check_outlined),
                        title: Text('Registro e fontes'))),
              PopupMenuItem(
                  value: 'remove',
                  enabled: !diary.loadFailed,
                  child: const ListTile(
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
                : 'Estoque informado: ${formatStockNumber(pen.stock!)} ${pen.stockUnit.label}',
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
    var saving = false;
    String? error;
    final ok = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Remover ${pen.name}?', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    count == 0
                        ? 'A caneta será removida do diário.'
                        : 'A caneta e as $count aplicação(ões) registradas com ela serão apagadas deste aparelho. Sintomas, peso e medidas permanecem.',
                    style: TextStyle(color: ink)),
                if (error != null) _inlineError(error!),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: saving
                    ? null
                    : () async {
                        setLocal(() {
                          saving = true;
                          error = null;
                        });
                        final err =
                            await _runAction(() => diary.removePen(pen.id));
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setLocal(() {
                            saving = false;
                            error = err;
                          });
                        } else {
                          Navigator.pop(ctx, true);
                        }
                      },
                child: Text(saving ? 'Removendo...' : 'Remover')),
          ],
        ),
      ),
    );
    if (ok == true) _toast('Caneta removida deste aparelho.');
  }

  Future<void> _editStock(PenSetup pen) async {
    final controller = TextEditingController(
        text: pen.stock == null ? '' : formatStockNumber(pen.stock!));
    var unit = pen.stockUnit;
    var saving = false;
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Estoque de ${pen.name}', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Informe quanto você tem. Com "aplicações", use número inteiro e cada registro desconta 1 automaticamente.',
                  style: TextStyle(color: muted, fontSize: 12)),
              const SizedBox(height: 10),
              TextField(
                controller: controller,
                enabled: !saving,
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
                onChanged:
                    saving ? null : (u) => setLocal(() => unit = u ?? unit),
              ),
              if (error != null) _inlineError(error!),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: saving
                    ? null
                    : () async {
                        final text = controller.text.trim();
                        final value = text.isEmpty ? null : _parse(text);
                        if (text.isNotEmpty &&
                            (value == null || !value.isFinite || value < 0)) {
                          setLocal(() => error =
                              'Informe um número válido (zero ou maior) para o estoque.');
                          return;
                        }
                        if (unit == StockUnit.applications &&
                            value != null &&
                            value != value.roundToDouble()) {
                          setLocal(() => error =
                              'Para aplicações, informe um número inteiro (sem fração).');
                          return;
                        }
                        setLocal(() {
                          saving = true;
                          error = null;
                        });
                        final err = await _runAction(
                            () => diary.setStock(pen.id, value, unit));
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setLocal(() {
                            saving = false;
                            error = err;
                          });
                        } else {
                          Navigator.pop(ctx, true);
                        }
                      },
                child: Text(saving ? 'Salvando...' : 'Salvar')),
          ],
        ),
      ),
    );
    if (saved == true) _toast('Estoque salvo neste aparelho.');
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

  /// Educational graph only: independent of the diary, dose, time and person.
  /// Never predicts blood concentration, remaining drug or a dosing schedule.
  Widget _pkCard(PenSetup pen) {
    final selection = pen.selection;
    final pk = selection?.product.pk;
    final title = _title('Curva ilustrativa · ${pen.name}');
    Widget wrap(List<Widget> children) => _card(
          key: ValueKey('pk-${pen.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, ...children],
          ),
        );
    if (selection == null ||
        !selection.product.canSelectPresentation(selection.presentation) ||
        pk == null ||
        !pk.halfLifeHours.isFinite ||
        pk.halfLifeHours <= 0 ||
        pk.halfLifeHours > 100000) {
      return wrap([
        Text(
          'Sem parâmetros de bula verificáveis para esta apresentação.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      ]);
    }

    // The fixed epoch and one arbitrary normalized unit are mathematical
    // placeholders only. No application, date, dose or user datum is read.
    final origin = DateTime.utc(2000);
    final points = <ChartPoint>[];
    final estimates = <PkEstimate>[];
    final fullCurve = pk.supportsCurve;
    if (fullCurve) {
      final hours = (pk.tmaxMaxHours! + pk.halfLifeHours * 5).ceil();
      if (hours <= 0 || hours > 100000) {
        return wrap([const Text('Curva ilustrativa indisponível.')]);
      }
      final estimate = estimateRelativeExposure(
        pk: pk,
        doses: [PkDose(origin, 1)],
        from: origin,
        to: origin.add(Duration(hours: hours)),
        step: Duration(minutes: math.max(1, (hours * 60 / 120).ceil())),
      );
      if (estimate == null) {
        return wrap([const Text('Curva ilustrativa indisponível.')]);
      }
      estimates.add(estimate);
    } else {
      // Only a relative mathematical half-life illustration after a
      // hypothetical reference point, not a post-injection time curve.
      for (var i = 0; i <= 60; i++) {
        final elapsedHours = pk.halfLifeHours * i / 12;
        points.add(ChartPoint(
          origin.add(Duration(minutes: (elapsedHours * 60).round())),
          math.pow(.5, i / 12).toDouble(),
        ));
      }
    }
    String timeLabel(DateTime at) {
      final hours = at.difference(origin).inMinutes / 60;
      return hours >= 48
          ? '${(hours / 24).toStringAsFixed(0)} d'
          : '${hours.toStringAsFixed(0)} h';
    }

    Widget graph(List<ChartPoint> series, String label, String id) =>
        MiauLineChart(
          key: ValueKey('pk-educational-${pen.id}-$id'),
          points: series,
          lineColor: deepPink,
          textColor: muted,
          gridColor: progressTrack,
          minY: 0,
          maxY: 1,
          dots: false,
          timeFormat: timeLabel,
          semanticsLabel: label,
        );

    return wrap([
      _notice(
        Icons.science_outlined,
        'SIMULAÇÃO ILUSTRATIVA: exemplo genérico baseado na bula, independente '
        'das suas aplicações. Não é concentração real no sangue, não prevê '
        'efeito individual e não serve para decidir doses ou horários.',
      ),
      const SizedBox(height: 8),
      if (fullCurve)
        for (final estimate in estimates)
          for (final scenario in estimate.scenarios) ...[
            Text(scenario.label, style: TextStyle(color: muted)),
            graph(
              [
                for (final point in estimate.points)
                  ChartPoint(
                    point.at,
                    scenario.id == 'pico_tardio'
                        ? point.latePeak
                        : point.earlyPeak,
                  ),
              ],
              'Curva ilustrativa de ${pen.name}: ${scenario.label}',
              scenario.id,
            ),
          ]
      else ...[
        Text(
          'A bula consultada não documenta o tempo até o pico. '
          'Aqui mostramos apenas o decaimento teórico relativo após '
          'um ponto de referência hipotético, não após uma aplicação real.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        graph(points, 'Ilustração genérica de meia-vida de ${pen.name}',
            'half-life'),
      ],
      Text(
        'Escala relativa de 0 a 1 · meia-vida informada na bula: '
        '${pk.halfLifeHours.toStringAsFixed(0)} h. '
        'Nenhuma dose ou aplicação do diário participa do cálculo.',
        style: TextStyle(color: muted, fontSize: 11),
      ),
      if (selection.product.leafletUrl case final url?)
        TextButton(
          onPressed: () => _openUrl(url),
          child: const Text('Abrir a bula citada'),
        ),
    ]);
  }

  // ----------------------------------------------------------- relatório

  Widget _reportCard() => _card(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _title('Relatório para acompanhamento médico'),
          Text(
              'Reúne as aplicações, sintomas, peso e medidas que você registrou. Não inclui cálculo de doses, estimativa farmacocinética nem recomendações.',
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
        onPressed:
            diary.pens.isEmpty || diary.loadFailed ? null : _addApplication,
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
          Builder(builder: (context) {
            final pen = diary.penById(a.penId);
            final restoreStock = a.canRestoreStockFor(pen);
            final body = restoreStock
                ? 'O desconto de estoque feito neste registro será devolvido.'
                : a.stockDeducted > 0
                    ? 'O registro será apagado deste aparelho. Como a unidade ou o estoque atual mudou, o estoque não será alterado.'
                    : 'O registro será apagado deste aparelho.';
            return _card(
              key: ValueKey('app-${a.id}'),
              child: Row(children: [
                Icon(Icons.vaccines_outlined, color: pink),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(pen?.name ?? 'Caneta removida',
                          style: TextStyle(
                              color: ink, fontWeight: FontWeight.w800)),
                      Text(
                          '${DateFormat('dd/MM/yyyy HH:mm').format(a.at)} · dose prescrita informada: ${a.doseLabel} · ${a.site.label}',
                          style: TextStyle(color: muted, fontSize: 12)),
                      if (a.note.isNotEmpty)
                        Text(a.note,
                            style: TextStyle(color: muted, fontSize: 12)),
                    ])),
                IconButton(
                  tooltip: 'Excluir aplicação',
                  onPressed: diary.loadFailed
                      ? null
                      : () => _confirmDelete(
                            'Excluir esta aplicação?',
                            body,
                            () => diary.removeApplication(a.id),
                            successMessage:
                                'Aplicação excluída deste aparelho.',
                          ),
                  icon: Icon(Icons.delete_outline, color: muted),
                ),
              ]),
            );
          }),
    ];
  }

  Future<void> _confirmDelete(
    String title,
    String body,
    Future<void> Function() action, {
    String? successMessage,
  }) async {
    var saving = false;
    String? error;
    final ok = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text(title, style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(body, style: TextStyle(color: ink)),
                if (error != null) _inlineError(error!),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: saving
                    ? null
                    : () async {
                        setLocal(() {
                          saving = true;
                          error = null;
                        });
                        final err = await _runAction(action);
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setLocal(() {
                            saving = false;
                            error = err;
                          });
                        } else {
                          Navigator.pop(ctx, true);
                        }
                      },
                child: Text(saving ? 'Excluindo...' : 'Excluir')),
          ],
        ),
      ),
    );
    if (ok == true && successMessage != null) _toast(successMessage);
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

  String _applicationPenLabel(PenSetup pen) {
    final presentation = pen.selection?.presentation;
    final detail = presentation?.displayTitle ?? pen.customPresentation;
    return detail.isEmpty ? pen.name : '${pen.name} · $detail';
  }

  Future<void> _addApplication({int? initialPenId}) async {
    if (diary.pens.isEmpty || diary.loadFailed) return;
    if (initialPenId != null && diary.penById(initialPenId) == null) return;
    var penId = initialPenId ?? diary.pens.first.id;
    var at = widget.now();
    var site = InjectionSite.abdomen;
    var unit = 'mg';
    final dose = TextEditingController();
    final note = TextEditingController();
    var saving = false;
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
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
                      DropdownMenuItem(
                        value: p.id,
                        child: Text(
                          _applicationPenLabel(p),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged:
                      saving ? null : (v) => setLocal(() => penId = v ?? penId),
                )
              else
                Text(_applicationPenLabel(diary.pens.single),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              ListTile(
                key: const ValueKey('app-date-time'),
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: pink),
                title: const Text('Data e hora'),
                subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(at),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                onTap: saving
                    ? null
                    : () async {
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
                    enabled: !saving,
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
                    onChanged:
                        saving ? null : (v) => setLocal(() => unit = v ?? unit),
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
                onChanged:
                    saving ? null : (v) => setLocal(() => site = v ?? site),
              ),
              TextField(
                controller: note,
                enabled: !saving,
                decoration:
                    const InputDecoration(labelText: 'Observação (opcional)'),
              ),
              if (error != null) _inlineError(error!),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('app-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: saving
                  ? null
                  : () async {
                      final value = _parse(dose.text);
                      if (value == null || !value.isFinite || value <= 0) {
                        setLocal(() => error =
                            'Informe a dose prescrita (maior que zero).');
                        return;
                      }
                      if (at.isAfter(widget.now())) {
                        setLocal(() =>
                            error = 'A aplicação não pode estar no futuro.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      final err = await _runAction(() => diary.addApplication(
                            penId: penId,
                            at: at,
                            doseAmount: value,
                            doseUnit: unit,
                            site: site,
                            note: note.text,
                          ));
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setLocal(() {
                          saving = false;
                          error = err;
                        });
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: Text(saving ? 'Salvando...' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _toast('Aplicação salva neste aparelho.');
  }

  // ------------------------------------------------------------ sintomas

  List<Widget> _symptoms() {
    final list = diary.symptoms;
    final chart = list.reversed.toList();
    return [
      FilledButton.icon(
        key: const ValueKey('symptom-add'),
        style: FilledButton.styleFrom(backgroundColor: pink),
        onPressed: diary.loadFailed ? null : _addSymptom,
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
                onPressed: diary.loadFailed
                    ? null
                    : () => _confirmDelete(
                          'Excluir este sintoma?',
                          'O registro será apagado deste aparelho.',
                          () => diary.removeSymptom(s.id),
                          successMessage: 'Sintoma excluído deste aparelho.',
                        ),
                icon: Icon(Icons.delete_outline, color: muted),
              ),
            ]),
          ),
    ];
  }

  Future<void> _addSymptom() async {
    if (diary.loadFailed) return;
    var at = widget.now();
    var intensity = 2;
    final name = TextEditingController();
    final note = TextEditingController();
    var saving = false;
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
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
                      onPressed:
                          saving ? null : () => setLocal(() => name.text = s)),
              ]),
              TextField(
                key: const ValueKey('symptom-name'),
                controller: name,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'Sintoma'),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.event_outlined, color: pink),
                title: const Text('Data e hora'),
                subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(at),
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                onTap: saving
                    ? null
                    : () async {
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
                onChanged: saving
                    ? null
                    : (v) => setLocal(() => intensity = v.round()),
              ),
              TextField(
                controller: note,
                enabled: !saving,
                decoration:
                    const InputDecoration(labelText: 'Observação (opcional)'),
              ),
              if (error != null) _inlineError(error!),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('symptom-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        setLocal(() => error = 'Informe o sintoma.');
                        return;
                      }
                      if (at.isAfter(widget.now())) {
                        setLocal(() =>
                            error = 'O sintoma não pode estar no futuro.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      final err = await _runAction(() => diary.addSymptom(
                            at: at,
                            name: name.text,
                            intensity: intensity,
                            note: note.text,
                          ));
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setLocal(() {
                          saving = false;
                          error = err;
                        });
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: Text(saving ? 'Salvando...' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _toast('Sintoma salvo neste aparelho.');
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
        onPressed: diary.loadFailed ? null : _addBody,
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
                onPressed: diary.loadFailed
                    ? null
                    : () => _confirmDelete(
                          'Excluir este registro?',
                          'O registro será apagado deste aparelho.',
                          () => diary.removeBody(e.id),
                          successMessage: 'Registro excluído deste aparelho.',
                        ),
                icon: Icon(Icons.delete_outline, color: muted),
              ),
            ]),
          ),
    ];
  }

  Future<void> _addBody() async {
    if (diary.loadFailed) return;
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
    var saving = false;
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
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
                onTap: saving
                    ? null
                    : () async {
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
                  enabled: !saving,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: entry.key),
                ),
              if (error != null) _inlineError(error!),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('body-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: saving
                  ? null
                  : () async {
                      final values =
                          fields.values.map((c) => c.text.trim()).toList();
                      if (values.every((v) => v.isEmpty)) {
                        setLocal(() => error = 'Informe o peso ou uma medida.');
                        return;
                      }
                      if (values
                          .any((v) => v.isNotEmpty && _parse(v) == null)) {
                        setLocal(() => error = 'Use apenas números.');
                        return;
                      }
                      double? v(String k) => fields[k]!.text.trim().isEmpty
                          ? null
                          : _parse(fields[k]!.text);
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      final err = await _runAction(() => diary.addBody(
                            date: date,
                            weightKg: v('Peso (kg)'),
                            waistCm: v('Cintura (cm)'),
                            hipCm: v('Quadril (cm)'),
                            abdomenCm: v('Abdômen (cm)'),
                            armCm: v('Braço (cm)'),
                            thighCm: v('Coxa (cm)'),
                          ));
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setLocal(() {
                          saving = false;
                          error = err;
                        });
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: Text(saving ? 'Salvando...' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _toast('Medidas salvas neste aparelho.');
  }

  // ------------------------------------------------------------ catálogo

  List<Widget> _catalog() {
    final results = searchPenCatalog(_query, group: _group);
    return [
      OutlinedButton.icon(
        key: const ValueKey('pens-custom'),
        onPressed: diary.loadFailed ? null : () => _addCustomPen(),
        icon: const Icon(Icons.edit_note),
        label: const Text('Cadastro personalizado'),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('pens-search'),
        decoration: InputDecoration(
          labelText: 'Buscar por nome, apresentação, ativo ou registro',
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
  Widget _productCard(PenProduct p) {
    final visiblePresentations = matchingPenPresentations(p, _query);
    return Padding(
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
                  if (visiblePresentations.isEmpty ||
                      visiblePresentations.any((pr) => !p.canSelectPresentation(pr)))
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
                if (visiblePresentations.isEmpty)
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
                for (final pr in visiblePresentations)
                  ListTile(
                    key: ValueKey('presentation-${pr.id}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                        pr.displayTitle,
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${pr.mounjaroStrength == null ? pr.cmedDescription : 'Concentração: ${pr.concentration} · 4 canetas\n${pr.cmedDescription}'}\n${p.canSelectPresentation(pr) ? 'Apresentação verificada' : 'Apresentação não verificada · cadastro manual'}',
                        style: TextStyle(color: muted, fontSize: 11)),
                    trailing: p.canSelectPresentation(pr)
                        ? TextButton(
                            onPressed: diary.loadFailed
                                ? null
                                : () => _useCatalogPresentation(p, pr),
                            child: const Text('Usar'),
                          )
                        : IconButton(
                            tooltip: 'Cadastrar manualmente',
                            icon: const Icon(Icons.edit_note),
                            onPressed: diary.loadFailed
                                ? null
                                : () => _addCustomPen(
                                      name: p.commercialName,
                                      ingredient: p.activeIngredient,
                                      presentation: pr.cmedDescription,
                                    ),
                          ),
                  ),
                if (visiblePresentations.isEmpty ||
                    visiblePresentations.any((pr) => !p.canSelectPresentation(pr)))
                  TextButton.icon(
                    onPressed: diary.loadFailed
                        ? null
                        : () => _addCustomPen(
                            name: p.commercialName,
                            ingredient: p.activeIngredient),
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Cadastrar como personalizada'),
                  ),
              ],
            ),
          ),
        ),
      );
  }

  Future<void> _useCatalogPresentation(
      PenProduct product, PenPresentation presentation) async {
    if (diary.loadFailed || !product.canSelectPresentation(presentation)) {
      return;
    }
    PenSetup? created;
    var saving = false;
    String? error;
    final ok = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Usar esta apresentação?', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${product.commercialName} · ${presentation.displayTitle}\n'
                    'Concentração: ${presentation.concentration}\n${presentation.cmedDescription}\n\n'
                    'Apresentação comercial correspondente à bula oficial documentada. '
                    'Compare com a embalagem e a prescrição. Isso não define dose nem frequência.',
                    style: TextStyle(color: ink)),
                if (error != null) _inlineError(error!),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                key: const ValueKey('pens-confirm-use'),
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: saving
                    ? null
                    : () async {
                        setLocal(() {
                          saving = true;
                          error = null;
                        });
                        final err = await _runAction(() async {
                        created = await diary.addPen(
                          catalogProductId: product.id,
                          catalogPresentationId: presentation.id,
                        );
                      });
                        if (!ctx.mounted) return;
                        if (err != null) {
                          setLocal(() {
                            saving = false;
                            error = err;
                          });
                        } else {
                          Navigator.pop(ctx, true);
                        }
                      },
                child: Text(saving ? 'Salvando...' : 'Usar apresentação')),
          ],
        ),
      ),
    );
    if (ok == true && mounted && created != null) {
      _afterPenSaved(created!);
    }
  }

  void _afterPenSaved(PenSetup pen) {
    setState(() => _section = _PenSection.summary);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Caneta salva neste aparelho.'),
      action: SnackBarAction(
        key: const ValueKey('pens-register-saved'),
        label: 'Registrar aplicação',
        onPressed: () {
          if (mounted) _addApplication(initialPenId: pen.id);
        },
      ),
    ));
  }

  Future<void> _addCustomPen({
    String name = '',
    String ingredient = '',
    String presentation = '',
  }) async {
    if (diary.loadFailed) return;
    final n = TextEditingController(text: name);
    final i = TextEditingController(text: ingredient);
    final p = TextEditingController(text: presentation);
    PenSetup? created;
    var saving = false;
    String? error;
    final saved = await showMiauDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: blush,
          title: Text('Caneta personalizada', style: TextStyle(color: ink)),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                  'Os dados ficam como você digitar, sem verificação de registro. Não há curva ilustrativa sem parâmetros de bula verificados.',
                  style: TextStyle(color: muted, fontSize: 12)),
              TextField(
                  key: const ValueKey('custom-name'),
                  controller: n,
                  enabled: !saving,
                  decoration:
                      const InputDecoration(labelText: 'Nome da caneta')),
              TextField(
                  controller: i,
                  enabled: !saving,
                  decoration: const InputDecoration(
                      labelText: 'Princípio ativo (opcional)',
                      hintText: _penEmptyIngredientHint)),
              TextField(
                  key: const ValueKey('custom-presentation'),
                  controller: p,
                  enabled: !saving,
                  decoration: const InputDecoration(
                      labelText: 'Apresentação / concentração (opcional)')),
              if (error != null) _inlineError(error!),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
              key: const ValueKey('custom-save'),
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: saving
                  ? null
                  : () async {
                      if (n.text.trim().isEmpty) {
                        setLocal(() => error = 'Informe o nome da caneta.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      final err = await _runAction(() async {
                        created = await diary.addPen(
                          customName: n.text,
                          customIngredient: i.text,
                          customPresentation: p.text,
                        );
                      });
                      if (!ctx.mounted) return;
                      if (err != null) {
                        setLocal(() {
                          saving = false;
                          error = err;
                        });
                      } else {
                        Navigator.pop(ctx, true);
                      }
                    },
              child: Text(saving ? 'Salvando...' : 'Salvar'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted && created != null) {
      _afterPenSaved(created!);
    }
  }
}
