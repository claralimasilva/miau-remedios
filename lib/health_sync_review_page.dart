import 'package:flutter/material.dart';

import 'health_sync_review.dart';

/// Full-screen review before a sync is applied: what changes on this device
/// and in the cloud, and one explicit choice per conflicting record.
/// Pops with the choices, or null when cancelled.
class HealthSyncReviewPage extends StatefulWidget {
  const HealthSyncReviewPage({super.key, required this.review});
  final HealthSyncReview review;

  @override
  State<HealthSyncReviewPage> createState() => _HealthSyncReviewPageState();
}

class _HealthSyncReviewPageState extends State<HealthSyncReviewPage> {
  final choices = <String, HealthConflictChoice>{};
  bool _submitting = false;

  Widget _summary(String title, List<String> lines) => Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              for (final line in lines) Text(line),
            ],
          ),
        ),
      );

  Widget _option(HealthConflictItem item, HealthConflictChoice side) {
    final selected = choices[item.key] == side;
    return ListTile(
      key: Key('${item.key}:${side.name}'),
      dense: true,
      enabled: !_submitting,
      selected: selected,
      leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
      title: Text(side == HealthConflictChoice.keepLocal
          ? 'Manter deste aparelho'
          : 'Usar da nuvem'),
      subtitle: Text(item.describe(side)),
      onTap:
          _submitting ? null : () => setState(() => choices[item.key] = side),
    );
  }

  void _apply() {
    if (_submitting || !widget.review.isComplete(choices)) return;
    setState(() => _submitting = true);
    Navigator.pop(context, Map<String, HealthConflictChoice>.of(choices));
  }

  @override
  Widget build(BuildContext context) {
    final review = widget.review;
    final complete = review.isComplete(choices);
    return Scaffold(
      appBar: AppBar(title: const Text('Revisar sincronização')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_submitting) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: const Text('Aplicando alterações e sincronizando...'),
            ),
            const SizedBox(height: 10),
          ],
          if (review.recreatesDeletedBackup)
            const Text(
                'O backup anterior foi excluído. Um novo backup será criado com os dados deste aparelho.')
          else if (review.createsBackup)
            const Text(
                'Ainda não há backup desta conta. Ele será criado com os dados deste aparelho.'),
          _summary('Neste aparelho', review.localChanges(choices).describe()),
          _summary(
              'No backup da nuvem', review.cloudChanges(choices).describe()),
          if (review.conflicts.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Conflitos (${review.conflicts.length})',
                style: Theme.of(context).textTheme.titleMedium),
            const Text(
                'Estes registros mudaram nos dois lugares. Escolha qual versão manter em cada um. Nada será combinado nem criado automaticamente.'),
            for (final item in review.conflicts)
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(item.title,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    _option(item, HealthConflictChoice.keepLocal),
                    _option(item, HealthConflictChoice.keepRemote),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          const Text(
              'Se os dados deste aparelho mudarem, uma cópia cifrada anterior ficará disponível para recuperação até você finalizar.'),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: OverflowBar(
            spacing: 8,
            overflowSpacing: 8,
            alignment: MainAxisAlignment.end,
            overflowAlignment: OverflowBarAlignment.end,
            children: [
              TextButton(
                onPressed: _submitting ? null : () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: complete && !_submitting ? _apply : null,
                child: Text(
                  _submitting
                      ? 'Aplicando alterações e sincronizando...'
                      : complete
                          ? 'Aplicar alterações e sincronizar'
                          : 'Escolha ${review.conflicts.length - choices.length} item(ns)',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
