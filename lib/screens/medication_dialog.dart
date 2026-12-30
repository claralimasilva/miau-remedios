part of '../main.dart';

class MedicationList extends StatefulWidget {
  const MedicationList({super.key, required this.onAdd, this.diary});
  final VoidCallback onAdd;
  final PenStore? diary;

  @override
  State<MedicationList> createState() => _MedicationListState();
}

class _MedicationListState extends State<MedicationList> {
  PenStore get diary => widget.diary ?? penStore;
  final Set<int> _busyAsNeeded = {};

  @override
  void initState() {
    super.initState();
    if (!diary.isLoaded) diary.load();
  }

  String _scheduleTimesSummary(Medication m) {
    if (m.isAsNeeded) return 'Uso eventual (sem horário fixo)';
    if (m.isContinuous) {
      final mins = m.currentVersion.intervalMinutes ?? 0;
      final h = mins ~/ 60;
      final rem = mins % 60;
      if (h > 0 && rem > 0) return 'A cada ${h}h ${rem}min';
      if (h > 0) return 'A cada ${h}h';
      return 'A cada $mins min';
    }
    return m.times.join(' / ');
  }

  Future<void> _recordAsNeededNow(Medication m) async {
    if (_busyAsNeeded.contains(m.id)) return;
    setState(() => _busyAsNeeded.add(m.id));
    try {
      final saved = await store.recordDose(m, DateTime.now());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Uso de ${m.name} registrado.'
                : 'Já existe um registro de ${m.name} para este horário. Use outro horário se for uma nova dose.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Não foi possível registrar o uso de ${m.name}. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyAsNeeded.remove(m.id));
    }
  }

  Future<void> _recordAsNeededCustomTime(Medication m) async {
    final now = DateTime.now();
    await showMiauDialog<void>(
      context: context,
      builder: (_) => _AsNeededRecordDialog(
        medication: m,
        initial: now,
        onSubmit: (takenAt) => store.recordDose(m, takenAt),
      ),
    );
  }

  Future<void> _editMedication(Medication m) async {
    final updated = await showMiauDialog<Medication>(
      context: context,
      builder: (_) => MedicationDialog(medication: m),
    );
    if (updated == null) return;
    try {
      await store.update(updated);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Medicamento atualizado, mas o alarme não foi confirmado: $error',
          ),
        ),
      );
    }
  }

  Future<void> _confirmDeleteMedication(Medication m) async {
    final errorColor = Theme.of(context).colorScheme.error;
    final ok = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text(
          'Excluir medicamento?',
          style: TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Deseja retirar ${m.name} da lista e cancelar seu lembrete? O histórico de doses já registradas será preservado.',
          style: TextStyle(color: ink),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: errorColor,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await store.delete(m);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível excluir ${m.name}. Tente novamente.'),
        ),
      );
    }
  }

  Widget _medicationCard(BuildContext context, Medication m) {
    final errorColor = Theme.of(context).colorScheme.error;
    final isBusy = _busyAsNeeded.contains(m.id);
    final cycle = cycleStatus(m.schedule, DateTime.now());
    final doseLine = m.form == MedicationForm.unspecified
        ? m.amount
        : '${m.amount} · ${m.form.label}';
    return Card(
      color: surfaceColor,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: blush,
                  child: Icon(m.form.icon, color: pink),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Icon(Icons.schedule_outlined, size: 15, color: pink),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              _scheduleTimesSummary(m),
                              style: TextStyle(
                                color: ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        doseLine,
                        style: TextStyle(color: muted, fontSize: 13),
                      ),
                      Text(
                        describeSchedule(m.schedule),
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                      if (cycle != null)
                        Text(
                          cycle,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      if (m.note.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            m.note,
                            style: TextStyle(color: muted, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Mais opções para ${m.name}',
                  icon: Icon(Icons.more_vert, color: muted),
                  onSelected: (value) {
                    if (value == 'as_needed_custom') {
                      _recordAsNeededCustomTime(m);
                    } else if (value == 'delete') {
                      _confirmDeleteMedication(m);
                    }
                  },
                  itemBuilder: (_) => [
                    if (m.isAsNeeded)
                      const PopupMenuItem(
                        value: 'as_needed_custom',
                        child: Text('Registrar uso em outro horário'),
                      ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_outline, color: errorColor),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'Excluir medicamento',
                              style: TextStyle(
                                color: errorColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (m.needsRestock)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: alertSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: alertBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.warning_amber_rounded,
                        size: 16, color: deepPink),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        m.stockRemaining == 0
                            ? 'Estoque zerado · Comprar mais'
                            : 'Estoque baixo: ${m.stockLabel}${m.estimatedStockDays == null ? '' : ' · ${m.stockForecastLabel}'}',
                        style: TextStyle(
                          color: deepPink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else if (m.stockRemaining != null)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 52),
                child: Text(
                  'Estoque: ${m.stockLabel}${m.estimatedStockDays == null ? '' : ' · ${m.stockForecastLabel}'}',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                if (m.isAsNeeded)
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : () => _recordAsNeededNow(m),
                    icon: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_task, size: 18),
                    label: Text(isBusy ? 'Registrando...' : 'Registrar uso'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _editMedication(m),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: diary,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          children: [
            Text('Meus remédios',
                style: TextStyle(
                    fontSize: 26, fontWeight: FontWeight.w800, color: ink)),
            Text('Organize seus medicamentos e horários.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            if (store.items.isEmpty)
              const EmptyState(text: 'Você ainda não cadastrou medicamentos.'),
            ...store.items.map((m) => _medicationCard(context, m)),
            if (diary.isLoaded &&
                (diary.pens.isNotEmpty ||
                    diary.loadFailed ||
                    diary.body.isNotEmpty ||
                    diary.symptoms.isNotEmpty ||
                    diary.applications.isNotEmpty))
              Card(
                child: ListTile(
                  key: const ValueKey('medications-pens-section'),
                  leading: Icon(
                      diary.loadFailed
                          ? Icons.warning_amber_rounded
                          : Icons.vaccines_outlined,
                      color: diary.loadFailed ? deepPink : pink),
                  title: Text(diary.loadFailed
                      ? 'Recuperar dados das canetas'
                      : diary.pens.isEmpty
                          ? 'Histórico de canetas'
                          : 'Canetas'),
                  subtitle: diary.loadFailed
                      ? const Text(
                          'Não foi possível ler os dados. Nada foi apagado.')
                      : null,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPensPage(context, diary),
                ),
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                    onPressed: widget.onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    )),
                OutlinedButton.icon(
                    key: const ValueKey('medications-record-adhoc'),
                    onPressed: () async {
                      final saved = await openAdHocDoseDialog(context);
                      if (saved && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Dose avulsa salva no histórico.')),
                        );
                      }
                    },
                    icon: const Icon(Icons.post_add_outlined),
                    label: const Text('Registrar dose avulsa'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    )),
              ],
            ),
          ],
        ),
      );
}

class _AsNeededRecordDialog extends StatefulWidget {
  const _AsNeededRecordDialog({
    required this.medication,
    required this.initial,
    required this.onSubmit,
  });

  final Medication medication;
  final DateTime initial;
  final Future<bool> Function(DateTime takenAt) onSubmit;

  @override
  State<_AsNeededRecordDialog> createState() => _AsNeededRecordDialogState();
}

class _AsNeededRecordDialogState extends State<_AsNeededRecordDialog> {
  late DateTime selectedDate = DateTime(
    widget.initial.year,
    widget.initial.month,
    widget.initial.day,
  );
  late TimeOfDay selectedTime = TimeOfDay.fromDateTime(widget.initial);
  bool saving = false;
  String? errorMessage;

  Future<void> _submit() async {
    if (saving) return;
    final takenAt = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );
    if (takenAt.isAfter(DateTime.now())) {
      setState(
          () => errorMessage = 'A data e o horário não podem estar no futuro.');
      return;
    }
    setState(() {
      saving = true;
      errorMessage = null;
    });
    try {
      final saved = await widget.onSubmit(takenAt);
      if (!mounted) return;
      if (!saved) {
        setState(() {
          saving = false;
          errorMessage =
              'Já existe um registro de ${widget.medication.name} para este horário. Altere o horário para registrar outra dose.';
        });
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Uso de ${widget.medication.name} registrado.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        saving = false;
        errorMessage =
            'Não foi possível salvar o registro. Seus dados do formulário foram mantidos; tente novamente.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return AlertDialog(
      backgroundColor: blush,
      title: Text(
        'Registrar ${widget.medication.name}',
        style: TextStyle(color: ink, fontWeight: FontWeight.w800),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Informe quando você utilizou ${widget.medication.amount}.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: !saving,
              leading: Icon(Icons.calendar_today_outlined, color: pink),
              title: const Text('Data'),
              subtitle: Text(
                DateFormat('dd/MM/yyyy').format(selectedDate),
                style: TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
              onTap: saving
                  ? null
                  : () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(now.year - 3),
                        lastDate: DateTime(now.year, now.month, now.day),
                        locale: const Locale('pt', 'BR'),
                      );
                      if (picked != null && mounted) {
                        setState(() {
                          selectedDate = picked;
                          errorMessage = null;
                        });
                      }
                    },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              enabled: !saving,
              leading: Icon(Icons.access_time, color: pink),
              title: const Text('Horário'),
              subtitle: Text(
                selectedTime.format(context),
                style: TextStyle(color: ink, fontWeight: FontWeight.w700),
              ),
              onTap: saving
                  ? null
                  : () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: selectedTime,
                      );
                      if (picked != null && mounted) {
                        setState(() {
                          selectedTime = picked;
                          errorMessage = null;
                        });
                      }
                    },
            ),
            if (errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  errorMessage!,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.error, fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: pink),
          onPressed: saving ? null : _submit,
          child: Text(saving ? 'Salvando...' : 'Salvar registro'),
        ),
      ],
    );
  }
}

class MedicationDialog extends StatefulWidget {
  const MedicationDialog({
    super.key,
    this.medication,
    this.readReservedAlarms = NotificationService.reservedPendingCount,
  });
  final Medication? medication;

  /// Native pending-alarm count, injectable for deterministic widget tests.
  final Future<int> Function() readReservedAlarms;
  @override
  State<MedicationDialog> createState() => _MedicationDialogState();
}

class _MedicationDialogState extends State<MedicationDialog> {
  late final TextEditingController name;
  late final TextEditingController amount;
  late final TextEditingController note;
  late final TextEditingController stockRemaining;
  late final TextEditingController stockUnit;
  late final TextEditingController stockAlertAt;
  late final TextEditingController unitsPerDose;
  late List<TimeOfDay> times;
  late MedicationForm form;
  late ReminderMode reminderMode;
  String? validationError;
  bool checkingAlarmBudget = false;
  int? continuousMinutes;
  DateTime? continuousAnchor;
  int? previousContinuousMinutes;
  DateTime? previousContinuousAnchor;
  MedicationSchedule? schedule;
  String? scheduleError;
  late final MedicationSchedule initialSchedule;

  @override
  void initState() {
    super.initState();
    final medication = widget.medication;
    name = TextEditingController(text: medication?.name ?? '');
    form = medication?.form ?? MedicationForm.unspecified;
    catalogPresentationId = medication?.catalogPresentationId;
    reminderMode = medication?.reminderMode ?? store.defaultReminderMode;
    amount = TextEditingController(text: medication?.amount ?? '');
    note = TextEditingController(text: medication?.note ?? '');
    stockRemaining = TextEditingController(
      text: medication?.stockRemaining == null
          ? ''
          : formatQuantity(medication!.stockRemaining!),
    );
    stockUnit =
        TextEditingController(text: medication?.stockUnit ?? 'unidades');
    stockAlertAt = TextEditingController(
      text: formatQuantity(medication?.stockAlertAt ?? 5.0),
    );
    unitsPerDose = TextEditingController(
      text: formatQuantity(medication?.unitsPerDose ?? 1.0),
    );
    final now = DateTime.now();
    initialSchedule = medication?.schedule ??
        MedicationSchedule.daily(DateTime(now.year, now.month, now.day));
    schedule = initialSchedule;
    continuousMinutes = medication?.currentVersion.intervalMinutes;
    continuousAnchor = medication?.currentVersion.intervalAnchor;
    final storedTimes = medication?.times ?? ['07:00'];
    times = storedTimes.map((value) {
      final parts = value.split(':');
      return TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
    }).toList()
      ..sort((a, b) => formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
  }

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    note.dispose();
    stockRemaining.dispose();
    stockUnit.dispose();
    stockAlertAt.dispose();
    unitsPerDose.dispose();
    super.dispose();
  }

  Future<void> _suggestTimes() async {
    final rules = schedule;
    if (rules == null || !rules.isDaily) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final result = await showMiauDialog<_IntervalDraft>(
      context: context,
      builder: (_) => _IntervalDialog(
        prefs: prefs,
        start: rules.start,
        end: rules.end,
        initialMinutes: continuousMinutes ?? previousContinuousMinutes ?? 480,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      continuousMinutes = result.continuous.intervalMinutes;
      continuousAnchor = result.continuous.anchor.toUtc();
      previousContinuousMinutes = continuousMinutes;
      previousContinuousAnchor = continuousAnchor;
      validationError = null;
    });
  }

  String? catalogPresentationId;
  String? catalogNotice;

  CatalogSelection? get _catalogSelection =>
      findCatalogSelection(catalogPresentationId,
          name: name.text.trim(), formName: form.name);

  void _unlinkCatalog() {
    catalogPresentationId = null;
    catalogNotice = null;
  }

  Future<void> _consultBulary(CatalogEntry entry) async {
    bool opened;
    try {
      opened =
          await launchUrl(entry.bulaUri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!mounted || opened) return;
    setState(() => catalogNotice =
        'Não foi possível abrir o Bulário. Tente novamente com internet.');
  }

  /// Preenche só identidade e apresentação. A observação, dose, agenda e
  /// duração nunca são copiadas da bula ou substituídas ao selecionar.
  Future<void> _pickFromCatalog() async {
    final picked = await showMiauDialog<(CatalogEntry, CatalogPresentation)>(
        context: context, builder: (_) => const _CatalogSearchDialog());
    if (picked == null || !mounted) return;
    final (entry, presentation) = picked;
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Confirmar apresentação'),
        content: Text('${entry.commercialName} · ${presentation.label}\n\n'
            'Confira o produto na embalagem e na prescrição. '
            'O nome e o tipo serão atualizados; a dose, os horários e a observação permanecerão como você informou.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Usar apresentação')),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() {
      name.text = entry.commercialName;
      final newForm = switch (presentation.form) {
        CatalogForm.tablet => MedicationForm.tablet,
        CatalogForm.capsule => MedicationForm.capsule,
        CatalogForm.drops => MedicationForm.drops,
        CatalogForm.liquid => MedicationForm.liquid,
      };
      if (stockRemaining.text.trim().isEmpty && stockUnit.text == form.unit) {
        stockUnit.text = newForm.unit;
      }
      form = newForm;
      catalogPresentationId = presentation.id;
      catalogNotice = null;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: blush,
        title: Text(
          widget.medication == null ? 'Novo medicamento' : 'Editar medicamento',
          style: TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (widget.medication == null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _pickFromCatalog,
                icon: const Icon(Icons.search),
                label: const Text('Buscar no catálogo'),
              ),
            ),
          if (_catalogSelection case final selection?) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${selection.entry.activeIngredient} · ${selection.presentation.label}',
                key: const ValueKey('catalog-presentation'),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _consultBulary(selection.entry),
                icon: const Icon(Icons.description_outlined),
                label: const Text('Consultar bulário da Anvisa'),
              ),
            ),
            const Text(
                'Busque pelo nome e confira a apresentação na embalagem. A consulta não seleciona uma bula específica.'),
            if (catalogNotice != null) Text(catalogNotice!),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(_unlinkCatalog),
                child: const Text('Desvincular do catálogo'),
              ),
            ),
          ],
          TextField(
              controller: name,
              onChanged: (_) {
                if (catalogPresentationId != null &&
                    _catalogSelection == null) {
                  setState(_unlinkCatalog);
                }
              },
              textCapitalization: TextCapitalization.sentences,
              decoration:
                  const InputDecoration(labelText: 'Nome do medicamento')),
          const SizedBox(height: 8),
          TextField(
              controller: amount,
              decoration: const InputDecoration(
                  labelText: 'Dose prescrita',
                  hintText: 'Informe a quantidade e a unidade')),
          const SizedBox(height: 8),
          DropdownButtonFormField<MedicationForm>(
            key: ValueKey(form),
            initialValue: form,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tipo de medicamento'),
            items: MedicationForm.values.map((item) {
              return DropdownMenuItem(value: item, child: Text(item.label));
            }).toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                if (widget.medication == null &&
                    stockRemaining.text.trim().isEmpty &&
                    stockUnit.text == form.unit) {
                  stockUnit.text = value.unit;
                }
                if (value != form) _unlinkCatalog();
                form = value;
              });
            },
          ),
          const SizedBox(height: 14),
          ScheduleEditor(
            initial: initialSchedule,
            times: times.map(formatTimeOfDay).toList(),
            intervalMinutes: continuousMinutes,
            intervalAnchor: continuousAnchor,
            onChanged: (value, error) => setState(() {
              schedule = value;
              scheduleError = error;
            }),
          ),
          if (continuousMinutes != null) ...[
            Text(
                'Intervalo contínuo: ${continuousMinutes! ~/ 60}h ${continuousMinutes! % 60}min'),
            Text(
                'Âncora do intervalo: ${DateFormat('dd/MM/yyyy HH:mm').format(tz.TZDateTime.from(continuousAnchor!, localAlarmLocation))}'),
            TextButton(
                onPressed: () => setState(() {
                      previousContinuousMinutes = continuousMinutes;
                      previousContinuousAnchor = continuousAnchor;
                      continuousMinutes = null;
                      continuousAnchor = null;
                    }),
                child: const Text('Voltar a horários fixos')),
          ],
          if (continuousMinutes == null &&
              previousContinuousMinutes != null &&
              schedule?.isDaily == true)
            TextButton(
              onPressed: () => setState(() {
                continuousMinutes = previousContinuousMinutes;
                continuousAnchor = previousContinuousAnchor;
              }),
              child: const Text('Retomar intervalo contínuo'),
            ),
          if (widget.medication != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                  'Mudanças na frequência ou nos horários valem a partir de hoje; o histórico anterior não muda.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ),
          if (schedule?.isAsNeeded != true) ...[
            const SizedBox(height: 12),
            Align(
                alignment: Alignment.centerLeft,
                child: Text('Horários',
                    style: TextStyle(
                        color: deepPink, fontWeight: FontWeight.w800))),
            const SizedBox(height: 7),
            if (schedule?.frequency == MedicationFrequency.daily)
              OutlinedButton.icon(
                onPressed: _suggestTimes,
                icon: const Icon(Icons.auto_awesome),
                label: Text(continuousMinutes == null
                    ? 'Sugerir horários por intervalo'
                    : 'Alterar intervalo e primeira dose'),
              ),
            if (continuousMinutes == null) ...[
              Wrap(spacing: 8, runSpacing: 6, children: [
                ...times.map((scheduled) => InputChip(
                      avatar: Icon(Icons.alarm, size: 16, color: deepPink),
                      label: Text(formatTimeOfDay(scheduled)),
                      tooltip: 'Toque para alterar este horário',
                      onPressed: () async {
                        final selected = await showTimePicker(
                          context: context,
                          initialTime: scheduled,
                        );
                        if (selected == null) return;
                        final formatted = formatTimeOfDay(selected);
                        final duplicate = times.any((existing) =>
                            existing != scheduled &&
                            formatTimeOfDay(existing) == formatted);
                        if (duplicate) {
                          setState(() => validationError =
                              'Esse horário já foi adicionado.');
                          return;
                        }
                        setState(() {
                          final index = times.indexOf(scheduled);
                          if (index >= 0) times[index] = selected;
                          times.sort((a, b) =>
                              formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
                          validationError = null;
                        });
                      },
                      onDeleted: times.length > 1
                          ? () => setState(() => times.remove(scheduled))
                          : null,
                    )),
                ActionChip(
                  avatar: Icon(Icons.add, color: pink),
                  label: const Text('Adicionar horário'),
                  onPressed: () async {
                    final selected = await showTimePicker(
                      context: context,
                      initialTime: times.isEmpty
                          ? const TimeOfDay(hour: 7, minute: 0)
                          : times.last,
                    );
                    if (selected == null) return;
                    final formatted = formatTimeOfDay(selected);
                    if (times.any(
                        (existing) => formatTimeOfDay(existing) == formatted)) {
                      setState(() =>
                          validationError = 'Esse horário já foi adicionado.');
                      return;
                    }
                    setState(() {
                      times.add(selected);
                      times.sort((a, b) =>
                          formatTimeOfDay(a).compareTo(formatTimeOfDay(b)));
                      validationError = null;
                    });
                  },
                ),
              ]),
              const SizedBox(height: 4),
              Text(
                  'Toque em um horário para alterá-lo ou use “Adicionar horário” para incluir outros.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ],
            const SizedBox(height: 10),
            DropdownButtonFormField<ReminderMode>(
              initialValue: reminderMode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tipo de lembrete'),
              items: [
                for (final mode in ReminderMode.values)
                  DropdownMenuItem(value: mode, child: Text(mode.label)),
              ],
              onChanged: (mode) {
                if (mode != null) setState(() => reminderMode = mode);
              },
            ),
            if (reminderMode.isLoud)
              TextButton.icon(
                icon: const Icon(Icons.lock_clock),
                label: const Text('Autorizar despertador em tela cheia'),
                onPressed: () async {
                  try {
                    await NotificationService.initialize();
                    final plugin =
                        notifications.resolvePlatformSpecificImplementation<
                            AndroidFlutterLocalNotificationsPlugin>();
                    await plugin?.requestFullScreenIntentPermission();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text(
                              'Confira a permissão de tela cheia nas configurações do Android.')));
                    }
                  }
                },
              ),
          ],
          const SizedBox(height: 12),
          TextField(
              controller: note,
              decoration:
                  const InputDecoration(labelText: 'Observação (opcional)')),
          const SizedBox(height: 8),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 8),
            initiallyExpanded: widget.medication?.stockRemaining != null,
            title: Text(
              'Controle de estoque (opcional)',
              style: TextStyle(color: deepPink, fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              stockRemaining.text.trim().isEmpty
                  ? 'Não cadastrado'
                  : '${stockRemaining.text.trim()} ${stockUnit.text.trim()}',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            children: [
              TextField(
                controller: stockRemaining,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Quantidade restante',
                  hintText: 'Ex.: 30 ou 120,5',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: stockUnit,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Unidade do estoque',
                  hintText: 'Ex.: comprimidos, cápsulas ou mL',
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: TextField(
                  controller: stockAlertAt,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Avisar quando restarem'),
                )),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                  controller: unitsPerDose,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      const InputDecoration(labelText: 'Unidades por dose'),
                )),
              ]),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Ao marcar uma dose como tomada, o estoque será reduzido automaticamente.',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ),
            ],
          ),
          if (validationError != null)
            Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  validationError!,
                  style: TextStyle(color: Colors.red, fontSize: 12),
                )),
        ])),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: checkingAlarmBudget
                ? null
                : () async {
                    final stockText = stockRemaining.text.trim();
                    double? parseQuantity(String value) =>
                        double.tryParse(value.trim().replaceAll(',', '.'));
                    final stock =
                        stockText.isEmpty ? null : parseQuantity(stockText);
                    final alert = parseQuantity(stockAlertAt.text);
                    final doseUnits = parseQuantity(unitsPerDose.text);
                    if (name.text.trim().isEmpty ||
                        amount.text.trim().isEmpty) {
                      setState(() => validationError =
                          'Informe o nome e a dose do medicamento.');
                      return;
                    }
                    if ((stockText.isNotEmpty &&
                            (stock == null || !stock.isFinite || stock < 0)) ||
                        alert == null ||
                        !alert.isFinite ||
                        alert < 0 ||
                        doseUnits == null ||
                        !doseUnits.isFinite ||
                        doseUnits <= 0 ||
                        stockUnit.text.trim().isEmpty) {
                      setState(() => validationError =
                          'Confira os valores do estoque e informe uma unidade válida.');
                      return;
                    }
                    final rules = schedule;
                    if (rules == null) {
                      setState(() => validationError =
                          scheduleError ?? 'Confira a frequência.');
                      return;
                    }
                    final previous = widget.medication;
                    final id = previous?.id ??
                        DateTime.now()
                            .microsecondsSinceEpoch
                            .remainder(2147483647);
                    final now = DateTime.now();
                    final today = DateTime(now.year, now.month, now.day);
                    final newTimes = continuousAnchor == null
                        ? times.map(formatTimeOfDay).toList()
                        : previous != null &&
                                previous.currentVersion.intervalAnchor ==
                                    continuousAnchor
                            ? previous.times
                            : [
                                formatTimeOfDay(TimeOfDay.fromDateTime(
                                    tz.TZDateTime.from(
                                        continuousAnchor!, localAlarmLocation)))
                              ];
                    // New medications start today at the earliest, so days before
                    // registration never become pending; a cycle keeps its anchor.
                    final version = ScheduleVersion(
                      effectiveFrom: previous == null &&
                              rules.start.isAfter(civilDay(today))
                          ? rules.start
                          : today,
                      schedule: rules,
                      times: newTimes,
                      intervalMinutes: continuousMinutes,
                      intervalAnchor: continuousAnchor,
                    );
                    final unchanged = previous != null &&
                        previous.schedule.sameRulesAs(rules) &&
                        previous.times.join() == newTimes.join() &&
                        previous.currentVersion.intervalMinutes ==
                            continuousMinutes &&
                        previous.currentVersion.intervalAnchor ==
                            continuousAnchor;
                    final schedules = previous == null
                        ? ScheduleHistory([version])
                        : unchanged
                            ? previous.schedules
                            : previous.schedules.withVersion(version);
                    final candidate = Medication(
                      id: id,
                      name: name.text.trim(),
                      amount: amount.text.trim(),
                      time: newTimes.first,
                      times: newTimes,
                      note: note.text.trim(),
                      taken: previous?.taken ?? false,
                      takenDate: previous?.takenDate,
                      stockRemaining: stock,
                      stockUnit: stockUnit.text.trim(),
                      stockAlertAt: alert,
                      unitsPerDose: doseUnits,
                      form: form,
                      reminderMode: reminderMode,
                      catalogPresentationId: _catalogSelection?.presentation.id,
                      schedules: schedules,
                    );
                    // Check the shared alarm budget before committing a new schedule.
                    // Existing unchanged schedules can still be edited for stock/name.
                    if (!unchanged) {
                      final proposed = [
                        for (final medication in store.items)
                          if (medication.id != id) medication,
                        candidate,
                      ];
                      final planNow = tz.TZDateTime.now(localAlarmLocation);
                      setState(() => checkingAlarmBudget = true);
                      int reserved;
                      try {
                        reserved = await widget.readReservedAlarms();
                      } catch (_) {
                        // Do not assume zero pending alarms when the platform cannot
                        // confirm its current capacity.
                        if (!mounted) return;
                        setState(() {
                          checkingAlarmBudget = false;
                          validationError =
                              'Não foi possível verificar os lembretes do Android. Tente novamente.';
                        });
                        return;
                      }
                      if (!mounted) return;
                      setState(() => checkingAlarmBudget = false);
                      final preview = planAlarms(
                        medications: [
                          for (final medication in proposed)
                            medication.toAlarmMedication(now),
                        ],
                        handled: const <String>{},
                        now: planNow,
                        windowDays: minimumWindowDays,
                        reservedPending: reserved + snoozeHeadroom,
                      );
                      if (!preview.complete) {
                        setState(() => validationError =
                            'O limite de lembretes do Android não comporta todos os horários. '
                                'Não altere a prescrição para caber no limite; use outro recurso de lembrete.');
                        return;
                      }
                    }
                    Navigator.pop(context, candidate);
                  },
            child: Text(
                checkingAlarmBudget ? 'Verificando lembretes...' : 'Salvar'),
          ),
        ],
      );
}

/// The suggestion is a draft only; the medication form still needs saving.
class _IntervalDraft {
  const _IntervalDraft(this.continuous);
  final ContinuousIntervalSuggestion continuous;
}

class _IntervalDialog extends StatefulWidget {
  const _IntervalDialog(
      {required this.prefs,
      required this.start,
      required this.end,
      required this.initialMinutes});
  final SharedPreferences prefs;
  final DateTime start;
  final DateTime? end;
  final int initialMinutes;

  @override
  State<_IntervalDialog> createState() => _IntervalDialogState();
}

class _IntervalDialogState extends State<_IntervalDialog> {
  late final TextEditingController hours;
  late final TextEditingController minutes;
  late int wake;
  late int sleep;

  @override
  void initState() {
    super.initState();
    hours = TextEditingController(text: '${widget.initialMinutes ~/ 60}');
    minutes = TextEditingController(text: '${widget.initialMinutes % 60}');
    wake = widget.prefs.getInt('reminder_wake_minute') ?? 360;
    sleep = widget.prefs.getInt('reminder_sleep_minute') ?? 1380;
  }

  @override
  void dispose() {
    hours.dispose();
    minutes.dispose();
    super.dispose();
  }

  TimeOfDay asTime(int value) =>
      TimeOfDay(hour: value ~/ 60, minute: value % 60);

  Future<void> pick(bool isWake) async {
    final value = await showTimePicker(
      context: context,
      initialTime: asTime(isWake ? wake : sleep),
    );
    if (!mounted || value == null) return;
    setState(() {
      final minute = value.hour * 60 + value.minute;
      if (isWake) {
        wake = minute;
      } else {
        sleep = minute;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = int.tryParse(hours.text);
    final m = int.tryParse(minutes.text);
    final now = tz.TZDateTime.now(localAlarmLocation);
    final treatmentStart = tz.TZDateTime(localAlarmLocation, widget.start.year,
        widget.start.month, widget.start.day);
    final end = widget.end;
    final treatmentEnd = end == null
        ? null
        : tz.TZDateTime(localAlarmLocation, end.year, end.month, end.day + 1);
    final continuous = h == null || m == null || h < 0 || m < 0 || m > 59
        ? null
        : suggestContinuousInterval(
            intervalMinutes: h * 60 + m,
            wakeMinute: wake,
            sleepMinute: sleep,
            notBefore: treatmentStart.isAfter(now) ? treatmentStart : now,
            treatmentEndExclusive: treatmentEnd);
    return AlertDialog(
      title: const Text('Sugerir horários'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Informe o intervalo da sua prescrição.'),
          Row(children: [
            Expanded(
              child: TextField(
                controller: hours,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Horas'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minutos'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ]),
          TextButton.icon(
            onPressed: () => pick(true),
            icon: const Icon(Icons.wb_sunny_outlined),
            label: Text('Acordo às ${formatTimeOfDay(asTime(wake))}'),
          ),
          TextButton.icon(
            onPressed: () => pick(false),
            icon: const Icon(Icons.bedtime_outlined),
            label: Text('Durmo às ${formatTimeOfDay(asTime(sleep))}'),
          ),
          if (continuous == null)
            const Text(
                'Informe um intervalo de 1 minuto a 7 dias e horários de sono distintos. É necessário haver ao menos uma dose dentro do tratamento.')
          else ...[
            const Text(
                'O intervalo exato é mantido, inclusive à noite e em mudanças de horário.'),
            for (final at in continuous.preview.take(12))
              Text(DateFormat('dd/MM HH:mm').format(at)),
            Text(continuous.duringSleep == 0
                ? 'Nenhuma dose durante o sono na amostra analisada.'
                : '${continuous.duringSleep} dose(s) durante o sono na amostra analisada; não foi possível evitá-las mantendo o intervalo e o número de doses.'),
          ],
          const SizedBox(height: 8),
          const Text(
              'Não altere os horários de um tratamento já iniciado sem confirmar com o profissional que o orientou.'),
        ]),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: continuous == null
              ? null
              : () async {
                  await widget.prefs.setInt('reminder_wake_minute', wake);
                  await widget.prefs.setInt('reminder_sleep_minute', sleep);
                  if (context.mounted) {
                    Navigator.pop(context, _IntervalDraft(continuous));
                  }
                },
          child: const Text('Aplicar horários'),
        ),
      ],
    );
  }
}

class _CatalogSearchDialog extends StatefulWidget {
  const _CatalogSearchDialog();
  @override
  State<_CatalogSearchDialog> createState() => _CatalogSearchDialogState();
}

class _CatalogSearchDialogState extends State<_CatalogSearchDialog> {
  String query = '';
  CatalogEntry? selected;

  @override
  Widget build(BuildContext context) {
    final results = searchMedicationCatalog(query);
    final entry = selected;
    return AlertDialog(
      backgroundColor: blush,
      scrollable: true,
      title: const Text('Catálogo de medicamentos'),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
                labelText: 'Nome comercial ou princípio ativo'),
            key: const ValueKey('catalog-search'),
            onChanged: (v) => setState(() {
              query = v;
              selected = null;
            }),
          ),
          const SizedBox(height: 8),
          ...[
            if (entry == null)
              for (final r in results)
                ListTile(
                  title: Text(r.commercialName),
                  subtitle: Text(r.activeIngredient),
                  onTap: () => setState(() => selected = r),
                )
            else ...[
              ListTile(
                  title: Text(entry.commercialName),
                  subtitle: Text(entry.activeIngredient)),
              for (final p in entry.presentations)
                ListTile(
                  title: Text(p.label),
                  onTap: () => Navigator.pop(context, (entry, p)),
                ),
            ],
            if (entry == null && query.trim().length >= 2 && results.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(8),
                  child:
                      Text('Nada encontrado. Use o cadastro personalizado.')),
          ],
          const SizedBox(height: 8),
          const Text(
              'Catálogo inicial conferido em bulas publicadas pelos fabricantes. Confira a embalagem. Dose, frequência e duração seguem sua prescrição.',
              style: TextStyle(fontSize: 12)),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar')),
      ],
    );
  }
}
