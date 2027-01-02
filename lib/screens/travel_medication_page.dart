import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../travel_medication_plan.dart';

/// A temporary, read-only checklist. Nothing is persisted, transmitted or
/// altered by this page, including checking a row.
class TravelMedicationPage extends StatefulWidget {
  const TravelMedicationPage({
    super.key,
    required this.readTreatments,
    required this.changes,
    this.readClipboard,
    this.copyGeneric,
  });

  final List<PackingTreatment> Function() readTreatments;
  final Listenable changes;
  final Future<String?> Function()? readClipboard;
  final Future<void> Function(String)? copyGeneric;

  @override
  State<TravelMedicationPage> createState() => _TravelMedicationPageState();
}

class _TravelMedicationPageState extends State<TravelMedicationPage> {
  MedicationPackingPeriod? _period;
  List<TravelMedicationItem>? _items;
  final _packed = <int>{};
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_invalidate);
  }

  @override
  void didUpdateWidget(covariant TravelMedicationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.changes, widget.changes)) {
      oldWidget.changes.removeListener(_invalidate);
      widget.changes.addListener(_invalidate);
      _invalidate();
    }
  }

  @override
  void dispose() {
    widget.changes.removeListener(_invalidate);
    super.dispose();
  }

  void _invalidate() {
    if (!mounted || _items == null) return;
    setState(() {
      _items = null;
      _packed.clear();
      _message = 'Os registros locais mudaram. Gere a lista novamente.';
    });
  }

  static String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  Future<void> _paste() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final reader = widget.readClipboard;
      final raw = reader == null
          ? (await Clipboard.getData(Clipboard.kTextPlain))?.text
          : await reader();
      final period = MedicationPackingPeriod.decode(raw ?? '');
      if (!mounted) return;
      // Always show imported values before reading any health records.
      setState(() {
        _period = period;
        _items = null;
        _packed.clear();
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _message =
              'Não foi possível colar. Copie um período válido no Miau Viagens.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _generate() {
    if (_busy || _period == null) return;
    try {
      final items = TravelMedicationPlan.build(
        _period!,
        widget.readTreatments(),
      );
      setState(() {
        _items = items;
        _packed.clear();
        _message = null;
      });
    } catch (_) {
      setState(() {
        _items = null;
        _packed.clear();
        _message =
            'Não foi possível preparar a lista. Confira os tratamentos salvos.';
      });
    }
  }

  void _cancel() {
    setState(() {
      _period = null;
      _items = null;
      _packed.clear();
      _message = null;
    });
  }

  Future<void> _copy() async {
    if (_busy || _items == null) return;
    setState(() => _busy = true);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Copiar item de bagagem?'),
        content: const Text(
          'Somente o texto “Medicamentos pessoais” será copiado. '
          'Nomes, doses, horários e quantidades não saem do Miau Remédios. '
          'A área de transferência pode ser lida por outros apps.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Copiar texto genérico'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    try {
      if (confirmed == true && _items != null) {
        final writer = widget.copyGeneric;
        if (writer == null) {
          await Clipboard.setData(
            const ClipboardData(text: 'Medicamentos pessoais'),
          );
        } else {
          await writer('Medicamentos pessoais');
        }
        if (mounted) {
          setState(() {
            _message = 'Texto genérico copiado. Cole manualmente na bagagem.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Não foi possível copiar.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = _period;
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('Medicamentos para viagem')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Prepare a bagagem',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : _paste,
              icon: const Icon(Icons.content_paste),
              label: const Text('Colar do Miau Viagens'),
            ),
            const Text(
              'Cole as datas da viagem. A lista usa seus tratamentos '
              'registrados sem alterar doses, estoque ou alarmes.',
            ),
            if (_busy && period == null)
              const Text('Aguardando leitura do texto copiado…'),
            if (period != null) ...[
              const SizedBox(height: 12),
              Text('Período: ${_date(period.start)} a ${_date(period.end)}'),
              Text('${period.days} dia(s), incluindo ida e volta.'),
              FilledButton(
                onPressed: _busy ? null : _generate,
                child: Text(
                  items == null
                      ? 'Confirmar período e gerar lista'
                      : 'Gerar lista novamente',
                ),
              ),
              TextButton(
                onPressed: _busy ? null : _cancel,
                child: const Text('Descartar período'),
              ),
            ],
            if (_message != null)
              Semantics(liveRegion: true, child: Text(_message!)),
            if (items != null) ...[
              const Divider(),
              Text(
                'Checklist nesta sessão',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Marque somente o que já separou na bagagem. A contagem '
                'considera dias e horários registrados, não quantidade a levar '
                'ou dose a tomar. Confira embalagem, prescrição e fuso com '
                'seu profissional de saúde. Nada será salvo ao sair.',
              ),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Nenhum tratamento registrado para este período. '
                    'Confira seus registros antes da viagem.',
                  ),
                ),
              for (final item in items)
                CheckboxListTile(
                  key: ValueKey('packing-${item.id}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(item.name),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.activeDays > 0)
                        Text(
                          '${item.activeDays} dia(s) de tratamento registrado',
                        ),
                      if (item.pauseDaysWithPills > 0)
                        Text(
                          '${item.pauseDaysWithPills} dia(s) de pausa com comprimidos registrados',
                        ),
                      if (item.wallClockSlots != null)
                        Text('${item.wallClockSlots} horário(s) registrados'),
                      if (item.hasContinuousInterval)
                        const Text(
                          'Intervalo contínuo: confira horários e fuso.',
                        ),
                      if (item.hasAsNeeded)
                        const Text(
                          'Uso eventual: confira se é necessário levar.',
                        ),
                      if (item.invalidTimes)
                        const Text('Horários precisam de revisão no cadastro.'),
                    ],
                  ),
                  value: _packed.contains(item.id),
                  onChanged: (value) => setState(() {
                    if (value == true) {
                      _packed.add(item.id);
                    } else {
                      _packed.remove(item.id);
                    }
                  }),
                ),
              if (items.isNotEmpty)
                OutlinedButton(
                  onPressed: _busy ? null : _copy,
                  child: const Text('Copiar item genérico para bagagem'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
