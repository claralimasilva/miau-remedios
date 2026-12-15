part of '../main.dart';

final _alarmNavigatorKey = GlobalKey<NavigatorState>();
const _alarmUiChannel = MethodChannel('miau_remedios/alarm_ui');

/// The lock-screen route never reveals medication names or doses.
/// Turning off an alarm is deliberately not a medication record.
class _AlarmScreen extends StatefulWidget {
  const _AlarmScreen({
    required this.id,
    required this.medicationId,
    required this.time,
    required this.dateKey,
  });
  final int id;
  final int medicationId;
  final String time;
  final String dateKey;

  @override
  State<_AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<_AlarmScreen> {
  bool busy = true;
  bool finished = false;
  String? error;

  Medication? get medication =>
      store.items.where((m) => m.id == widget.medicationId).firstOrNull;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    try {
      final med = medication;
      if (med == null) throw StateError('Lembrete indisponível.');
      await _alarmUiChannel.invokeMethod<void>('start', {
        'id': widget.id,
        'mode': med.reminderMode.name,
      });
    } catch (_) {
      error = 'O Android não iniciou o som contínuo. Confira as permissões.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _finish([int? minutes]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (minutes != null) {
        final med = medication;
        if (med == null) throw StateError('Lembrete indisponível.');
        await store.snoozeDose(med, widget.time, widget.dateKey, minutes);
      }
      await _alarmUiChannel.invokeMethod<void>('stop');
      await _alarmUiChannel.invokeMethod<void>('dismissDisplayed', widget.id);
      finished = true;
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error =
              'Não foi possível concluir. Confira as permissões e tente novamente.';
        });
      }
    }
  }

  @override
  void dispose() {
    if (!finished) {
      _alarmUiChannel.invokeMethod<void>('stop').catchError((Object _) {});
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
                    Text('Hora do remédio!',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: ink,
                            fontSize: 30,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                        'Desligar o despertador não registra a tomada. Confira o medicamento no aplicativo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted)),
                    const SizedBox(height: 28),
                    if (busy) const LinearProgressIndicator(),
                    FilledButton.icon(
                      onPressed: busy ? null : () => _finish(),
                      icon: const Icon(Icons.alarm_off),
                      label: const Text('Desligar alarme'),
                    ),
                    const SizedBox(height: 24),
                    Text('Adiar lembrete',
                        style:
                            TextStyle(color: ink, fontWeight: FontWeight.bold)),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final minutes in [5, 10, 15])
                          OutlinedButton(
                              onPressed: busy ? null : () => _finish(minutes),
                              child: Text('$minutes min')),
                      ],
                    ),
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
