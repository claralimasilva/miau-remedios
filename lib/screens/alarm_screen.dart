part of '../main.dart';

final _alarmNavigatorKey = GlobalKey<NavigatorState>();
const _alarmUiChannel = MethodChannel('miau_remedios/alarm_ui');
_AlarmScreenState? _activeAlarmScreen;

/// Alarm route shown for a scheduled reminder or test alarm.
/// Medication name, dose, and scheduled time are displayed only when the
/// scheduled occurrence identity is verified against the local store.
/// Turning off or snoozing an alarm never records a dose automatically.
Medication? verifiedAlarmMedication({
  required Iterable<Medication> items,
  required int medicationId,
  required String time,
  required String dateKey,
  int? occurrenceUtc,
}) {
  if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(time)) return null;
  final date = DateTime.tryParse(dateKey);
  if (date == null) return null;
  final med = items.where((m) => m.id == medicationId).firstOrNull;
  if (med == null) return null;
  if (!med.hasOccurrence(dateKey, time, occurrenceUtc)) return null;
  return med;
}

class _AlarmScreen extends StatefulWidget {
  const _AlarmScreen({
    required this.id,
    required this.medicationId,
    required this.time,
    required this.dateKey,
    this.occurrenceUtc,
  }) : testMode = null;

  const _AlarmScreen.test({required this.id, required ReminderMode mode})
      : testMode = mode,
        medicationId = -1,
        time = '',
        dateKey = '',
        occurrenceUtc = null;
  final ReminderMode? testMode;
  final int id;
  final int medicationId;
  final String time;
  final String dateKey;
  final int? occurrenceUtc;

  @override
  State<_AlarmScreen> createState() => _AlarmScreenState();
}

@visibleForTesting
Widget buildAlarmScreenForTest({
  required int id,
  required int medicationId,
  required String time,
  required String dateKey,
  int? occurrenceUtc,
  ReminderMode? testMode,
}) =>
    testMode != null
        ? _AlarmScreen.test(id: id, mode: testMode)
        : _AlarmScreen(
            id: id,
            medicationId: medicationId,
            time: time,
            dateKey: dateKey,
            occurrenceUtc: occurrenceUtc,
          );

class _AlarmScreenState extends State<_AlarmScreen>
    with WidgetsBindingObserver {
  bool busy = true;
  String? activeOperation = 'Iniciando som do alarme...';
  bool finished = false;
  String? error;
  bool snoozeUnavailable = false;

  bool get _isTest => widget.testMode != null;

  Medication? get medication =>
      store.items.where((m) => m.id == widget.medicationId).firstOrNull;

  Medication? get verifiedMedication => _isTest
      ? null
      : verifiedAlarmMedication(
          items: store.items,
          medicationId: widget.medicationId,
          time: widget.time,
          dateKey: widget.dateKey,
          occurrenceUtc: widget.occurrenceUtc,
        );

  bool get _identityVerified => verifiedMedication != null;

  String _scheduledTimeLabel(Medication med) {
    final parsedDate = DateTime.tryParse(widget.dateKey);
    final todayKey = doseDateKey(DateTime.now());
    final datePart = parsedDate == null || widget.dateKey == todayKey
        ? ''
        : '${DateFormat('dd/MM', 'pt_BR').format(parsedDate)} · ';
    final showUtc = widget.occurrenceUtc != null &&
        parsedDate != null &&
        med
                .slotsOn(parsedDate)
                .where((slot) => slot.time == widget.time)
                .length >
            1;
    final utcPart = showUtc
        ? ' (${DateTime.fromMillisecondsSinceEpoch(widget.occurrenceUtc!, isUtc: true).toIso8601String().substring(11, 16)} UTC)'
        : '';
    return '${datePart}Horário previsto: ${widget.time}$utcPart';
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeAlarmScreen = this;
    _alarmUiChannel.setMethodCallHandler((call) async {
      if (call.method == 'lockedAction') {
        final minutes = call.arguments as int?;
        final active = _activeAlarmScreen;
        if (active != null &&
            (minutes == null || [5, 10, 15].contains(minutes))) {
          await active._finish(minutes);
        }
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && mounted && !finished) {
      setState(() {
        error = 'O som contínuo é interrompido ao sair desta tela.';
      });
    }
  }

  Future<void> _start() async {
    if (!mounted) return;
    try {
      final mode = widget.testMode ??
          verifiedMedication?.reminderMode ??
          medication?.reminderMode;
      if (mode == null) {
        throw StateError('Não foi possível identificar o modo deste alarme.');
      }
      await _alarmUiChannel.invokeMethod<void>('start', {
        'id': widget.id,
        'mode': mode.name,
        'test': _isTest,
      });
    } catch (_) {
      error =
          'Não foi possível iniciar o som contínuo do alarme. Confira as permissões no Android.';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          activeOperation = null;
          if (!_isTest && !_identityVerified) {
            snoozeUnavailable = true;
          }
        });
      }
    }
  }

  Future<void> _finish([int? minutes]) async {
    if (busy ||
        (minutes != null && (snoozeUnavailable || !_identityVerified))) {
      return;
    }
    setState(() {
      busy = true;
      activeOperation = minutes == null
          ? 'Desligando alarme...'
          : 'Adiando lembrete por $minutes min...';
      error = null;
    });
    var snoozeSaved = false;
    try {
      if (minutes != null && !_isTest) {
        final med = verifiedMedication;
        if (med == null) {
          throw const SnoozeFailure(SnoozeFailureKind.notPending);
        }
        await NotificationService.doseActions.run(() => store.snoozeDose(
            med, widget.time, widget.dateKey, minutes,
            occurrenceUtc: widget.occurrenceUtc));
        snoozeSaved = true;
      }
      if (mounted) {
        setState(() => activeOperation = 'Interrompendo som do alarme...');
      }
      await _alarmUiChannel.invokeMethod<void>('stop');
      // A snooze can reuse this ID; do not dismiss it after scheduling.
      if (minutes == null) {
        if (mounted) {
          setState(() => activeOperation = 'Dispensando aviso do alarme...');
        }
        await _alarmUiChannel.invokeMethod<void>('dismissDisplayed', widget.id);
      }
      finished = true;
      if (mounted) {
        final route = ModalRoute.of(context);
        if (route != null) Navigator.of(context).removeRoute(route);
      }
    } on SnoozeFailure catch (failure) {
      if (mounted) {
        setState(() {
          busy = false;
          activeOperation = null;
          error = failure.message;
          snoozeUnavailable = failure.kind == SnoozeFailureKind.notPending;
        });
      }
      await _showLockedError(failure.message);
    } catch (_) {
      final message = snoozeSaved
          ? 'Lembrete adiado por $minutes min, mas não foi possível parar o som do alarme. Tente desligar o alarme ou feche o aviso.'
          : minutes == null
              ? 'Não foi possível desligar o alarme. Tente novamente ou use os controles do Android.'
              : 'Não foi possível adiar o lembrete. Tente novamente ou desligue o alarme.';
      if (mounted) {
        setState(() {
          busy = false;
          activeOperation = null;
          error = message;
        });
      }
      await _showLockedError(message);
    }
  }

  Future<void> _showLockedError(String message) async {
    try {
      await _alarmUiChannel.invokeMethod<void>('lockedError', {
        'message': message,
        'unavailable': snoozeUnavailable,
      });
    } catch (_) {
      // The Flutter screen still exposes the error after unlocking.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (identical(_activeAlarmScreen, this)) {
      _activeAlarmScreen = null;
      if (!finished) {
        _alarmUiChannel.invokeMethod<void>('stop').catchError((Object _) {
          debugPrint('Não foi possível interromper o som ao fechar a tela.');
        });
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final verified = verifiedMedication;
    final canSnooze = !busy && !snoozeUnavailable && verified != null;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: blush,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CatFace(size: 108),
                  const SizedBox(height: 18),
                  Icon(
                    verified == null && !_isTest
                        ? Icons.help_outline_rounded
                        : Icons.alarm,
                    color: verified == null && !_isTest ? deepPink : pink,
                    size: 44,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _isTest
                        ? 'Teste do despertador'
                        : verified != null
                            ? 'Hora do remédio!'
                            : 'Dose não identificada',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: ink,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (verified != null)
                    Container(
                      key: const ValueKey('alarm-verified-dose'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: surfaceColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: alertBorder),
                      ),
                      child: Column(
                        children: [
                          Text(
                            verified.name,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: ink,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            verified.amount,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: deepPink,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _scheduledTimeLabel(verified),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, fontSize: 14),
                          ),
                        ],
                      ),
                    )
                  else if (!_isTest)
                    Container(
                      key: const ValueKey('alarm-unverified-dose'),
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: alertSurface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: alertBorder),
                      ),
                      child: Text(
                        'Não foi possível confirmar qual medicamento, dose ou horário corresponde a este alarme. Desligue o aviso e confira no aplicativo antes de registrar qualquer tomada.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: ink, fontSize: 14, height: 1.4),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Text(
                    _isTest
                        ? 'Este é apenas um teste. Nenhuma dose será registrada.'
                        : 'Desligar ou adiar o alarme não registra a tomada automaticamente.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted),
                  ),
                  const SizedBox(height: 22),
                  if (busy) ...[
                    const LinearProgressIndicator(),
                    if (activeOperation != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            activeOperation!,
                            key: const ValueKey('alarm-active-operation'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                  FilledButton.icon(
                    onPressed: busy ? null : () => _finish(),
                    icon: const Icon(Icons.alarm_off),
                    label: const Text('Desligar alarme'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                  ),
                  if (!_isTest) ...[
                    const SizedBox(height: 20),
                    Text(
                      'Adiar lembrete',
                      style: TextStyle(color: ink, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    if (verified == null)
                      Text(
                        'Adiamento indisponível enquanto a dose não estiver identificada.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12),
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final minutes in [5, 10, 15])
                            OutlinedButton(
                              onPressed:
                                  canSnooze ? () => _finish(minutes) : null,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(76, 48),
                              ),
                              child: Text('$minutes min'),
                            ),
                        ],
                      ),
                  ],
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          error!,
                          key: const ValueKey('alarm-error'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: deepPink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
