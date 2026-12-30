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

  @override
  void initState() {
    super.initState();
    if (!diary.isLoaded) diary.load();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: diary,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 90),
          children: [
            Text('Meus remédios',
                style: TextStyle(
                    fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
            Text('Organize seus medicamentos e horários.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 20),
            if (store.items.isEmpty)
              const EmptyState(text: 'Você ainda não cadastrou medicamentos.'),
            ...store.items.map((m) => Card(
                  color: surfaceColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22)),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    leading: CircleAvatar(
                        backgroundColor: blush,
                        child: Icon(m.form.icon, color: pink)),
                    title: Text(m.name,
                        style:
                            TextStyle(fontWeight: FontWeight.w800, color: ink)),
                    subtitle: Text(
                      '${m.form == MedicationForm.unspecified ? '' : '${m.form.label} · '}'
                      '${m.amount} · ${m.isAsNeeded ? 'uso eventual' : m.isContinuous ? 'intervalo de ${m.currentVersion.intervalMinutes} min' : m.times.join(' / ')}'
                      '\n${describeSchedule(m.schedule)}'
                      '${cycleStatus(m.schedule, DateTime.now()) == null ? '' : '\n${cycleStatus(m.schedule, DateTime.now())}'}'
                      '${m.note.isEmpty ? '' : '\n${m.note}'}'
                      '${m.stockRemaining == null ? '\nEstoque não cadastrado' : '\nEstoque: ${m.stockLabel}'}'
                      '${m.estimatedStockDays == null ? '' : '\nDuração estimada: ${m.stockForecastLabel}'}'
                      '${m.needsRestock ? ' · Comprar mais' : ''}',
                      style:
                          TextStyle(color: m.needsRestock ? deepPink : muted),
                    ),
                    isThreeLine: true,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (m.isAsNeeded)
                        IconButton(
                          tooltip: 'Registrar uso agora',
                          icon: Icon(Icons.add_task, color: pink),
                          onPressed: () async {
                            await store.recordDose(m, DateTime.now());
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(
                                          'Uso de ${m.name} registrado.')));
                            }
                          },
                        ),
                      IconButton(
                        tooltip: 'Editar medicamento',
                        icon: Icon(Icons.edit_outlined, color: pink),
                        onPressed: () async {
                          final updated = await showMiauDialog<Medication>(
                            context: context,
                            builder: (_) => MedicationDialog(medication: m),
                          );
                          if (updated != null) await store.update(updated);
                        },
                      ),
                      IconButton(
                        tooltip: 'Excluir',
                        icon: Icon(Icons.delete_outline, color: muted),
                        onPressed: () async {
                          final ok = await showMiauDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                    title: Text('Excluir medicamento?'),
                                    content: Text(
                                        'Deseja excluir ${m.name} e seu lembrete?'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: Text('Cancelar')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: Text('Excluir')),
                                    ],
                                  ));
                          if (ok == true) await store.delete(m);
                        },
                      ),
                    ]),
                  ),
                )),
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
                    label: const Text('Adicionar')),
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
                    label: const Text('Registrar dose avulsa')),
              ],
            ),
          ],
        ),
      );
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
          const SizedBox(height: 8),
          TextField(
              controller: amount,
              decoration: const InputDecoration(
                  labelText: 'Dose prescrita',
                  hintText: 'Informe a quantidade e a unidade')),
          const SizedBox(height: 8),
          TextField(
              controller: note,
              decoration:
                  const InputDecoration(labelText: 'Observação (opcional)')),
          const SizedBox(height: 16),
          Align(
              alignment: Alignment.centerLeft,
              child: Text('Controle de estoque',
                  style:
                      TextStyle(color: deepPink, fontWeight: FontWeight.w800))),
          const SizedBox(height: 5),
          TextField(
            controller: stockRemaining,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Quantidade restante',
              hintText: 'Ex.: 30 ou 120,5',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: stockUnit,
            textCapitalization: TextCapitalization.sentences,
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
              decoration:
                  const InputDecoration(labelText: 'Avisar quando restarem'),
            )),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
              controller: unitsPerDose,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Unidades por dose'),
            )),
          ]),
          const SizedBox(height: 4),
          Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Ao marcar uma dose como tomada, o estoque será reduzido automaticamente.',
                style: TextStyle(color: muted, fontSize: 12),
              )),
          const SizedBox(height: 12),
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
          ],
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
