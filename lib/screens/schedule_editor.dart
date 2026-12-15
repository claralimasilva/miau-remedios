part of '../main.dart';

const _weekdayLabels = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

String frequencyLabel(MedicationFrequency frequency) => switch (frequency) {
      MedicationFrequency.daily => 'Todos os dias',
      MedicationFrequency.weekdays => 'Dias da semana',
      MedicationFrequency.interval => 'A cada N dias',
      MedicationFrequency.monthly => 'Uma vez por mês',
      MedicationFrequency.cycle => 'Cartela (ciclo com pausa)',
      MedicationFrequency.asNeeded => 'Uso eventual (sem lembretes)',
    };

/// Short description shown in the medication list. It only restates what
/// the user entered; nothing is inferred from the medication type.
String describeSchedule(MedicationSchedule schedule) {
  final base = switch (schedule.frequency) {
    MedicationFrequency.daily => 'Todos os dias',
    MedicationFrequency.weekdays => ([...schedule.weekdays]..sort())
        .map((day) => _weekdayLabels[day - 1])
        .join(', '),
    MedicationFrequency.interval => schedule.intervalDays == 7
        ? 'Semanal'
        : 'A cada ${schedule.intervalDays} dias',
    MedicationFrequency.monthly => 'Todo dia ${schedule.start.day} do mês',
    MedicationFrequency.cycle =>
      'Cartela: ${schedule.activeDays} dias + ${schedule.pauseDays} de pausa',
    MedicationFrequency.asNeeded => 'Uso eventual',
  };
  final end = schedule.end;
  return end == null
      ? base
      : '$base · até ${DateFormat('dd/MM/yyyy').format(end)}';
}

/// Cycle status for today, e.g. "Dia 5 da cartela · próxima em 24/12".
String? cycleStatus(MedicationSchedule schedule, DateTime today) {
  final day = schedule.cycleDay(today);
  if (day == null) return null;
  final next = schedule.nextCycleStart(today);
  final inPause = day > schedule.activeDays;
  final label = inPause
      ? 'Pausa (dia ${day - schedule.activeDays} de ${schedule.pauseDays})'
      : 'Dia $day de ${schedule.activeDays} da cartela';
  return next == null
      ? label
      : '$label · próxima cartela em ${DateFormat('dd/MM').format(next)}';
}

/// Edits the calendar rules of a medication and previews its next doses.
class ScheduleEditor extends StatefulWidget {
  const ScheduleEditor({
    super.key,
    required this.initial,
    required this.times,
    required this.onChanged,
    this.intervalMinutes,
    this.intervalAnchor,
  });

  final MedicationSchedule initial;
  final List<String> times;
  final int? intervalMinutes;
  final DateTime? intervalAnchor;

  /// Valid schedule, or null with the reason it is invalid.
  final void Function(MedicationSchedule? schedule, String? error) onChanged;

  @override
  State<ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<ScheduleEditor> {
  late MedicationFrequency frequency;
  late DateTime start;
  DateTime? end;
  late Set<int> weekdays;
  late final TextEditingController interval;
  late final TextEditingController activeDays;
  late final TextEditingController pauseDays;
  late bool pillsDuringPause;
  bool _startTouched = false;
  MedicationSchedule? _schedule;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = widget.initial;
    frequency = s.frequency;
    // Legacy schedules start in 2000; editing shows today instead.
    final legacy = s.start.isBefore(DateTime.utc(2001));
    final now = DateTime.now();
    start = legacy ? DateTime(now.year, now.month, now.day) : s.start;
    end = s.end;
    weekdays = {...s.weekdays};
    if (weekdays.isEmpty) weekdays = {now.weekday};
    interval = TextEditingController(text: '${s.intervalDays}');
    activeDays = TextEditingController(
        text:
            '${s.frequency == MedicationFrequency.cycle ? s.activeDays : 21}');
    pauseDays = TextEditingController(
        text: '${s.frequency == MedicationFrequency.cycle ? s.pauseDays : 7}');
    pillsDuringPause = s.pillsDuringPause;
    _rebuild(notify: false);
  }

  @override
  void dispose() {
    interval.dispose();
    activeDays.dispose();
    pauseDays.dispose();
    super.dispose();
  }

  void _rebuild({bool notify = true}) {
    MedicationSchedule? schedule;
    String? error;
    int? parse(TextEditingController c) => int.tryParse(c.text.trim());
    final n = parse(interval);
    final active = parse(activeDays);
    final pause = parse(pauseDays);
    if (frequency == MedicationFrequency.weekdays && weekdays.isEmpty) {
      error = 'Escolha pelo menos um dia da semana.';
    } else if (frequency == MedicationFrequency.interval &&
        (n == null || n < 1 || n > 365)) {
      error = 'Informe um intervalo entre 1 e 365 dias.';
    } else if (frequency == MedicationFrequency.cycle &&
        (active == null ||
            active < 1 ||
            active > 365 ||
            pause == null ||
            pause < 0 ||
            pause > 365)) {
      error = 'Informe os dias de uso (1 a 365) e de pausa (0 a 365).';
    } else if (end != null && civilDay(end!).isBefore(civilDay(start))) {
      error = 'O término precisa ser depois do início.';
    } else {
      // Untouched start with the same frequency keeps the original anchor,
      // so saving without changes does not create a new version.
      final keepStart = !_startTouched && frequency == widget.initial.frequency;
      schedule = MedicationSchedule(
        frequency: frequency,
        start: keepStart ? widget.initial.start : start,
        end: end,
        weekdays:
            frequency == MedicationFrequency.weekdays ? weekdays : const [],
        intervalDays: frequency == MedicationFrequency.interval ? n! : 1,
        activeDays: frequency == MedicationFrequency.cycle ? active! : 1,
        pauseDays: frequency == MedicationFrequency.cycle ? pause! : 0,
        pillsDuringPause:
            frequency == MedicationFrequency.cycle && pillsDuringPause,
      );
    }
    _schedule = schedule;
    _error = error;
    if (notify) {
      setState(() {});
      widget.onChanged(schedule, error);
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onChanged(schedule, error);
      });
    }
  }

  Future<DateTime?> _pickDate(DateTime initial, {DateTime? first}) =>
      showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: first ?? DateTime(2000),
        lastDate: DateTime(2100),
      );

  Widget _numberField(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        onChanged: (_) => _rebuild(),
      );

  Widget _preview() {
    final schedule = _schedule;
    if (schedule == null) return const SizedBox.shrink();
    final now = DateTime.now();
    if (schedule.isAsNeeded) {
      return Text(
          'Sem lembretes nem doses previstas: registre cada uso quando acontecer. '
          'Usos eventuais não contam na adesão nem rendem moedas.',
          style: TextStyle(color: muted, fontSize: 12));
    }
    if (widget.intervalMinutes != null && widget.intervalAnchor != null) {
      final version = ScheduleVersion(
        effectiveFrom: now,
        schedule: schedule,
        times: widget.times,
        intervalMinutes: widget.intervalMinutes,
        intervalAnchor: widget.intervalAnchor,
      );
      final localNow = tz.TZDateTime.now(localAlarmLocation);
      final from = civilDay(localNow).isAfter(schedule.start)
          ? civilDay(localNow)
          : schedule.start;
      final lines = <String>[];
      for (var offset = 0; offset <= 14 && lines.length < 12; offset++) {
        final day = from.add(Duration(days: offset));
        if (schedule.end != null && day.isAfter(schedule.end!)) break;
        for (final at
            in version.occurrencesOn(day, location: localAlarmLocation)) {
          if (!at.isAfter(localNow)) continue;
          lines.add(DateFormat('dd/MM/yyyy HH:mm').format(at));
          if (lines.length == 12) break;
        }
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Próximas doses',
            style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
        if (lines.isEmpty)
          Text('Nenhuma dose prevista nos próximos 15 dias.',
              style: TextStyle(color: muted, fontSize: 12)),
        ...lines.map(
            (line) => Text(line, style: TextStyle(color: ink, fontSize: 12))),
      ]);
    }
    final from = civilDay(now).isAfter(schedule.start) ? now : schedule.start;
    final nowTime = formatTimeOfDay(TimeOfDay.fromDateTime(now));
    final lines = <String>[];
    for (final day in schedule.nextDays(from, limit: 6)) {
      final isToday = civilDay(day) == civilDay(now);
      final times = widget.times
          .where((time) => !isToday || time.compareTo(nowTime) > 0)
          .toList();
      if (times.isEmpty) continue; // Today's times already passed.
      lines.add('${DateFormat("EEE, dd/MM", 'pt_BR').format(day)} · '
          '${times.join(', ')}');
      if (lines.length == 5) break;
    }
    final cycle = cycleStatus(schedule, now);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Próximas doses',
          style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      if (lines.isEmpty)
        Text('Nenhuma dose prevista no próximo ano com estas regras.',
            style: TextStyle(color: deepPink, fontSize: 12))
      else
        ...lines.map(
            (line) => Text(line, style: TextStyle(color: ink, fontSize: 12))),
      if (cycle != null) ...[
        const SizedBox(height: 4),
        Text(cycle, style: TextStyle(color: muted, fontSize: 12)),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('dd/MM/yyyy');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Frequência',
            style: TextStyle(color: deepPink, fontWeight: FontWeight.w800)),
        DropdownButtonFormField<MedicationFrequency>(
          initialValue: frequency,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Como você toma'),
          items: [
            for (final f in MedicationFrequency.values)
              DropdownMenuItem(value: f, child: Text(frequencyLabel(f))),
          ],
          onChanged: widget.intervalMinutes != null
              ? null
              : (value) {
                  if (value == null) return;
                  frequency = value;
                  _rebuild();
                },
        ),
        if (frequency == MedicationFrequency.weekdays) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (var day = 1; day <= 7; day++)
              FilterChip(
                label: Text(_weekdayLabels[day - 1]),
                selected: weekdays.contains(day),
                onSelected: (selected) {
                  selected ? weekdays.add(day) : weekdays.remove(day);
                  _rebuild();
                },
              ),
          ]),
        ],
        if (frequency == MedicationFrequency.interval) ...[
          _numberField(interval, 'Repetir a cada quantos dias'),
          Wrap(spacing: 6, children: [
            ActionChip(
              label: const Text('Semanal (7 dias)'),
              onPressed: () {
                interval.text = '7';
                _rebuild();
              },
            ),
          ]),
          Text(
              'Use também para troca de adesivo ou aplicação: informe o intervalo indicado na sua prescrição.',
              style: TextStyle(color: muted, fontSize: 12)),
        ],
        if (frequency == MedicationFrequency.monthly)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
                'Todo dia ${start.day}. Em meses mais curtos, no último dia do mês.',
                style: TextStyle(color: muted, fontSize: 12)),
          ),
        if (frequency == MedicationFrequency.cycle) ...[
          Row(children: [
            Expanded(child: _numberField(activeDays, 'Dias de uso')),
            const SizedBox(width: 12),
            Expanded(child: _numberField(pauseDays, 'Dias de pausa')),
          ]),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: pillsDuringPause,
            title: const Text('Tomo comprimido na pausa'),
            subtitle: Text(
                'Os lembretes continuam, mas a pausa não conta na adesão.',
                style: TextStyle(color: muted, fontSize: 12)),
            onChanged: (value) {
              pillsDuringPause = value;
              _rebuild();
            },
          ),
        ],
        if (frequency != MedicationFrequency.asNeeded) ...[
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(
                    frequency == MedicationFrequency.cycle
                        ? 'Início da cartela: ${dateFormat.format(start)}'
                        : 'Início: ${dateFormat.format(start)}',
                    overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final picked = await _pickDate(start);
                  if (!mounted || picked == null) return;
                  start = picked;
                  _startTouched = true;
                  _rebuild();
                },
              ),
            ),
          ]),
          Row(children: [
            Expanded(
              child: TextButton.icon(
                icon: const Icon(Icons.event_busy, size: 18),
                label: Text(
                    end == null
                        ? 'Sem data de término'
                        : 'Término: ${dateFormat.format(end!)}',
                    overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final initialEnd =
                      end != null && !civilDay(end!).isBefore(civilDay(start))
                          ? end!
                          : start;
                  final picked = await _pickDate(initialEnd, first: start);
                  if (!mounted || picked == null) return;
                  end = picked;
                  _rebuild();
                },
              ),
            ),
            if (end != null)
              IconButton(
                tooltip: 'Remover término',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () {
                  end = null;
                  _rebuild();
                },
              ),
          ]),
        ],
        if (_error != null)
          Text(_error!,
              style: const TextStyle(color: Colors.red, fontSize: 12)),
        const SizedBox(height: 8),
        _preview(),
      ],
    );
  }
}
