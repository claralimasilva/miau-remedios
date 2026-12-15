part of '../main.dart';

final _alarmNavigatorKey = GlobalKey<NavigatorState>();
const _alarmUiChannel = MethodChannel('miau_remedios/alarm_ui');
_AlarmScreenState? _activeAlarmScreen;

/// The lock-screen route never reveals medication names or doses.
/// Turning off an alarm is deliberately not a medication record.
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

class _AlarmScreenState extends State<_AlarmScreen>
    with WidgetsBindingObserver {
  bool busy = true;
  bool finished = false;
  String? error;
  bool snoozeUnavailable = false;

  Medication? get medication =>
      store.items.where((m) => m.id == widget.medicationId).firstOrNull;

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
      final med = medication;
      final mode = widget.testMode ?? med?.reminderMode;
      if (mode == null) throw StateError('Lembrete indisponível.');
      await _alarmUiChannel.invokeMethod<void>('start', {
        'id': widget.id,
        'mode': mode.name,
        'test': widget.testMode != null,
      });
    } catch (_) {
      error = 'O Android não iniciou o som contínuo. Confira as permissões.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _finish([int? minutes]) async {
    if (busy || (minutes != null && snoozeUnavailable)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (minutes != null && widget.testMode == null) {
        final med = medication;
        if (med == null) {
          throw const SnoozeFailure(SnoozeFailureKind.notPending);
        }
        await NotificationService.doseActions.run(() => store.snoozeDose(
            med, widget.time, widget.dateKey, minutes,
            occurrenceUtc: widget.occurrenceUtc));
      }
      await _alarmUiChannel.invokeMethod<void>('stop');
      // A snooze can reuse this ID; do not dismiss it after scheduling.
      if (minutes == null) {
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
          error = failure.message;
          snoozeUnavailable = failure.kind == SnoozeFailureKind.notPending;
        });
      }
      await _showLockedError(failure.message);
    } catch (_) {
      const message = 'Não foi possível concluir. Tente desligar o alarme.';
      if (mounted) {
        setState(() {
          busy = false;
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
        _alarmUiChannel.invokeMethod<void>('stop').catchError((Object _) {});
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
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
                    CatFace(size: 120),
                    const SizedBox(height: 24),
                    Icon(Icons.alarm, color: pink, size: 48),
                    const SizedBox(height: 12),
                    Text(
                        widget.testMode == null
                            ? 'Hora do remédio!'
                            : 'Teste do despertador',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: ink,
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                        widget.testMode == null
                            ? 'Desligar o despertador não registra a tomada. Confira o medicamento no aplicativo.'
                            : 'Este é apenas um teste. Nenhuma dose será registrada.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted)),
                    const SizedBox(height: 28),
                    if (busy) const LinearProgressIndicator(),
                    FilledButton.icon(
                      onPressed: busy ? null : () => _finish(),
                      icon: const Icon(Icons.alarm_off),
                      label: const Text('Desligar alarme'),
                    ),
                    if (widget.testMode == null) ...[
                      const SizedBox(height: 24),
                      Text('Adiar lembrete',
                          style: TextStyle(
                              color: ink, fontWeight: FontWeight.bold)),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final minutes in [5, 10, 15])
                            OutlinedButton(
                                onPressed: busy || snoozeUnavailable
                                    ? null
                                    : () => _finish(minutes),
                                child: Text('$minutes min')),
                        ],
                      ),
                    ],
                    if (error != null)
                      Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: deepPink))),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}
