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
      selected: selected,
      leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked),
      title: Text(side == HealthConflictChoice.keepLocal
          ? 'Manter deste aparelho'
          : 'Usar da nuvem'),
      subtitle: Text(item.describe(side)),
      onTap: () => setState(() => choices[item.key] = side),
    );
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
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar')),
              ),
              Expanded(
                child: FilledButton(
                  onPressed: complete
                      ? () => Navigator.pop(context,
                          Map<String, HealthConflictChoice>.of(choices))
                      : null,
                  child: Text(complete
                      ? 'Aplicar'
                      : 'Escolha ${review.conflicts.length - choices.length} item(ns)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
