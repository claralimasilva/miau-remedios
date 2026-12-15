import 'dart:convert';
import 'miau_account_panel.dart';
import 'health_weekly_sync.dart';
import 'health_snapshot.dart';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;
import 'notifications/alarm_planner.dart';
import 'notifications/notification_work_queue.dart';
import 'medication_schedule.dart';
import 'notifications/timezone.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' as pdf;
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_ota_update/flutter_ota_update.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder_preferences.dart';

part 'notifications/notification_service.dart';
part 'screens/alarm_screen.dart';
part 'app_update_service.dart';
part 'models/medication.dart';
part 'store/medication_store.dart';
part 'screens/medication_dialog.dart';
part 'screens/schedule_editor.dart';
part 'mascot/cat_painter.dart';
part 'mascot/shop.dart';

bool get _darkPalette =>
    store.themePreference == 'dark' ||
    (store.themePreference == 'system' &&
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark);
Color get blush =>
    _darkPalette ? const Color(0xFF191419) : const Color(0xFFFFF3F7);
Color get pink =>
    _darkPalette ? const Color(0xFFE58AB2) : const Color(0xFFC0447B);
Color get deepPink =>
    _darkPalette ? const Color(0xFFF0A5C5) : const Color(0xFFAD356B);
Color get ink =>
    _darkPalette ? const Color(0xFFF7EAF0) : const Color(0xFF34232D);
Color get muted =>
    _darkPalette ? const Color(0xFFBDAAB5) : const Color(0xFF927985);
Color get surfaceColor => _darkPalette ? const Color(0xFF29212A) : Colors.white;
Color get softPink =>
    _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF8D7E5);
Color get progressTrack =>
    _darkPalette ? const Color(0xFF49303D) : const Color(0xFFF7DCE7);
Color get alertSurface =>
    _darkPalette ? const Color(0xFF422936) : const Color(0xFFFFE8EF);
Color get alertBorder =>
    _darkPalette ? const Color(0xFF704459) : const Color(0xFFF5C9D8);
Color get disabledSurface =>
    _darkPalette ? const Color(0xFF403640) : const Color(0xFFE9E2E6);

Future<T?> showMiauDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Color barrierColor = Colors.black54,
  String? barrierLabel,
  bool useRootNavigator = true,
  RouteSettings? routeSettings,
  Offset? anchorPoint,
  bool? requestFocus,
}) {
  return showGeneralDialog<T>(
    context: context,
    pageBuilder: (dialogContext, animation, secondaryAnimation) =>
        builder(dialogContext),
    barrierDismissible: barrierDismissible,
    barrierLabel: barrierLabel ??
        (barrierDismissible
            ? MaterialLocalizations.of(context).modalBarrierDismissLabel
            : null),
    barrierColor: barrierColor,
    transitionDuration: const Duration(milliseconds: 230),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final pop = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInBack,
      );
      final tilt = Tween<double>(begin: -0.004, end: 0).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        ),
      );
      return FadeTransition(
        opacity: animation,
        child: RotationTransition(
          turns: tilt,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.78, end: 1).animate(pop),
            child: child,
          ),
        ),
      );
    },
    useRootNavigator: useRootNavigator,
    routeSettings: routeSettings,
    anchorPoint: anchorPoint,
    requestFocus: requestFocus,
  );
}

/// Headless entry point started by AlarmReconcileReceiver (Android) after a
/// clock, zone, boot or update event and once a day: loads the saved data
/// and reconciles alarms with the device zone, then reports back.
@pragma('vm:entry-point')
Future<void> miauBackgroundReconcile() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await configureLocalTimezone();
  const channel = MethodChannel('miau_remedios/background');
  try {
    await store.load();
  } catch (_) {
    debugPrint('Não foi possível atualizar os lembretes em segundo plano.');
  } finally {
    try {
      await channel.invokeMethod<void>('done');
    } catch (_) {
      debugPrint('Fim da atualização em segundo plano não informado.');
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _widgetChannel.setMethodCallHandler((call) async {
    if (call.method == 'doseChanged') await store.load();
  });

  // Evita que uma exceção de construção produza apenas uma tela cinza.
  ErrorWidget.builder = (details) {
    debugPrint('Erro ao construir a interface.');
    return Material(
      color: blush,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Não foi possível carregar esta tela. Feche e abra o aplicativo novamente.',
            textAlign: TextAlign.center,
            style: TextStyle(color: ink, fontSize: 16),
          ),
        ),
      ),
    );
  };

  // DateFormat com locale pt_BR precisa que os dados locais sejam carregados.
  try {
    await initializeDateFormatting('pt_BR', null);
  } catch (_) {
    debugPrint('Não foi possível carregar os dados de data pt_BR.');
  }
  await configureLocalTimezone();
  runApp(const RemediosApp());

  // As notificações são opcionais para a interface funcionar. Se o plugin
  // falhar em algum aparelho, o app continua abrindo normalmente.
  NotificationService.initialize().then((_) async {
    final details = await notifications.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details?.didNotificationLaunchApp == true && response != null) {
      NotificationService.handleNotificationResponse(response);
    }
  }).catchError((Object error, StackTrace stack) {
    debugPrint('Não foi possível inicializar as notificações.');
  });
}

const _miauTypography = TextTheme(
  displayLarge: TextStyle(fontFamily: 'Quicksand'),
  displayMedium: TextStyle(fontFamily: 'Quicksand'),
  displaySmall: TextStyle(fontFamily: 'Quicksand'),
  headlineLarge: TextStyle(fontFamily: 'Quicksand'),
  headlineMedium: TextStyle(fontFamily: 'Quicksand'),
  headlineSmall:
      TextStyle(fontFamily: 'Quicksand', fontWeight: FontWeight.w700),
  titleLarge: TextStyle(fontFamily: 'Quicksand', fontWeight: FontWeight.w700),
);

class RemediosApp extends StatelessWidget {
  const RemediosApp({super.key});

  static final _lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFFFF3F7),
    colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFC0447B),
        brightness: Brightness.light,
        surface: const Color(0xFFFFF3F7)),
    fontFamily: 'Nunito',
    textTheme: _miauTypography,
    appBarTheme: AppBarTheme(
        backgroundColor: Color(0xFFFFF3F7),
        foregroundColor: Color(0xFF34232D),
        elevation: 0),
    cardTheme: const CardThemeData(color: Colors.white),
  );
  static final _darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: const Color(0xFF191419),
    colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFE58AB2),
        brightness: Brightness.dark,
        surface: const Color(0xFF29212A)),
    fontFamily: 'Nunito',
    textTheme: _miauTypography,
    appBarTheme: AppBarTheme(
        backgroundColor: Color(0xFF191419),
        foregroundColor: Color(0xFFF7EAF0),
        elevation: 0),
    cardTheme: const CardThemeData(color: Color(0xFF29212A)),
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        child: const HomeScreen(),
        builder: (context, child) => MaterialApp(
          navigatorKey: _alarmNavigatorKey,
          title: 'Miau Remédios',
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          debugShowCheckedModeBanner: false,
          themeMode: store.themePreference == 'dark'
              ? ThemeMode.dark
              : store.themePreference == 'light'
                  ? ThemeMode.light
                  : ThemeMode.system,
          theme: _lightTheme,
          darkTheme: _darkTheme,
          home: child,
        ),
      );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int tab = 0;
  DateTime _historyDate = DateTime.now();
  int _reportDays = 7;
  bool _notificationsEnabled = true;
  bool _exactAlarmsEnabled = true;
  bool _notificationPromptShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAndRequestName();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Date, time or zone may have changed while the app was in background:
  /// re-read the zone and reconcile. Unchanged alarms are not rescheduled.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !store.isLoaded) return;
    () async {
      try {
        await NotificationService.refreshTimezone();
      } catch (_) {
        debugPrint('Não foi possível reler o fuso horário.');
      }
      await store.reconcileAlarms();
      if (mounted) setState(() {});
    }();
  }

  Future<void> _loadAndRequestName() async {
    await store.load();
    if (!mounted) return;
    if (!store.hasProfileName) {
      await _showFirstLaunchNameDialog();
    }
    if (!mounted) return;
    await _refreshNotificationAccess();
    if (mounted && (!_notificationsEnabled || !_exactAlarmsEnabled)) {
      _showNotificationAccessDialog();
    }

    // A consulta automática acontece em silêncio; somente uma versão nova
    // gera o diálogo de atualização. Falhas de rede não afetam a abertura.
    if (mounted) {
      _checkForUpdatesSilently();
      _checkWeeklyHealthBackup();
    }
  }

  Future<void> _checkWeeklyHealthBackup() async {
    if (!store.isLoaded) return;
    // Blocked in release until approval; never applies remote changes
    // silently (conflicts become a review in the account panel).
    await runWeeklyHealthSyncOnOpen(
      readLocal: store.createBackupData,
      restoreLocal: (data) =>
          store.restoreBackupData(data, requireAlarmSuccess: true),
    );
  }

  Future<void> _checkForUpdatesSilently() async {
    try {
      final release = await AppUpdateService.check();
      if (!mounted || release == null) return;

      // Aguarda o primeiro frame e eventuais diálogos de permissões/nome.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showAvailableUpdateDialog(
          version: release['version']!,
          notes: release['notes'] ?? '',
        );
      });
    } catch (_) {
      // A verificação automática é propositalmente silenciosa.
      debugPrint('Verificação automática de atualização ignorada.');
    }
  }

  Future<void> _refreshNotificationAccess() async {
    try {
      final notificationsAllowed =
          await NotificationAccess.notificationsEnabled();
      final exactAllowed = await NotificationAccess.exactAlarmsEnabled();
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = notificationsAllowed;
        _exactAlarmsEnabled = exactAllowed;
      });
    } catch (_) {
      debugPrint('Não foi possível consultar as permissões de notificação.');
    }
  }

  void _showNotificationAccessDialog() {
    if (_notificationPromptShown || !mounted) return;
    _notificationPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || (_notificationsEnabled && _exactAlarmsEnabled)) return;
      showMiauDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: blush,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
          title: Text('Ative os lembretes',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Text(
            'O Miau Remédios precisa de autorização para avisar quando chegar a hora dos medicamentos. Ative as notificações e os alarmes para não perder nenhum horário.',
            style: TextStyle(color: ink),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text('Depois', style: TextStyle(color: muted)),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _requestNotificationAccess();
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Ativar agora'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> _showFirstLaunchNameDialog() async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    await showMiauDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Text('Como podemos chamar você?'),
        content: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            CatFace(size: 84),
            const SizedBox(height: 12),
            Text('Vamos personalizar seu Miau Remédios!',
                textAlign: TextAlign.center, style: TextStyle(color: muted)),
            const SizedBox(height: 16),
            TextFormField(
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Seu nome', hintText: 'Ex.: Clara'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Digite seu nome para continuar.'
                  : null,
              onFieldSubmitted: (_) async {
                if (formKey.currentState?.validate() ?? false) {
                  await store.setProfileName(controller.text);
                  if (dialogContext.mounted) Navigator.pop(dialogContext);
                }
              },
            ),
          ]),
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () async {
              if (!(formKey.currentState?.validate() ?? false)) return;
              await store.setProfileName(controller.text);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: Text('Começar'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        // Build only the active tab: reports can traverse months of doses.
        final page = switch (tab) {
          0 => _home(),
          1 => MedicationList(onAdd: _addMedication),
          _ => _history(),
        };
        return Scaffold(
          body: SafeArea(
              child: Column(
            children: [
              if (!_notificationsEnabled || !_exactAlarmsEnabled)
                _notificationWarningBanner(),
              if (store.hasLegacyContinuousHistory)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Text(
                      'Existem registros antigos de intervalo sem fuso confirmado. Revise o histórico antes de registrar novamente uma dose; o app não associa esses registros a um instante por adivinhação.',
                      style: TextStyle(color: deepPink, fontSize: 12)),
                ),
              ValueListenableBuilder<AlarmPlan?>(
                valueListenable: NotificationService.lastPlan,
                builder: (context, plan, _) =>
                    plan == null || plan.complete || !_exactAlarmsEnabled
                        ? const SizedBox.shrink()
                        : _alarmLimitBanner(plan),
              ),
              Expanded(child: page),
            ],
          )),
          floatingActionButton: tab == 1
              ? FloatingActionButton(
                  backgroundColor: pink,
                  foregroundColor: Colors.white,
                  onPressed: _addMedication,
                  child: const Icon(Icons.add),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            backgroundColor: surfaceColor,
            indicatorColor: softPink,
            onDestinationSelected: (value) => setState(() => tab = value),
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'Início'),
              NavigationDestination(
                  icon: Icon(Icons.medication_outlined),
                  selectedIcon: Icon(Icons.medication),
                  label: 'Remédios'),
              NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(Icons.calendar_month),
                  label: 'Histórico'),
            ],
          ),
        );
      },
    );
  }

  /// Shown when Android's alarm limit kept some reminders from being
  /// scheduled: they are never dropped silently.
  Widget _alarmLimitBanner(AlarmPlan plan) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: alertSurface,
          border: Border.all(color: alertBorder),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.alarm_off, color: deepPink),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${plan.droppedMain} lembrete(s) dos próximos dias não couberam no limite de alarmes do Android. '
                'Algumas doses podem ficar sem aviso. Abra o app para tentar renovar a agenda e utilize um lembrete alternativo. Não altere sua prescrição para caber no limite.',
                style: TextStyle(color: ink, fontSize: 12),
              ),
            ),
          ],
        ),
      );

  Widget _notificationWarningBanner() {
    final missingNotifications = !_notificationsEnabled;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: alertSurface,
        border: Border.all(color: alertBorder),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.notifications_off_outlined, color: deepPink),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lembretes desativados',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text(
                missingNotifications
                    ? 'Ative as notificações em Configurações > Aplicativos > Miau Remédios > Notificações.'
                    : 'Ative “Alarmes e lembretes” em Configurações > Aplicativos > Miau Remédios para receber avisos no horário certo.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 4, children: [
                TextButton(
                  onPressed: _requestNotificationAccess,
                  child: const Text('Tentar ativar'),
                ),
                TextButton(
                  onPressed: () async {
                    try {
                      await NotificationAccess.openSettings();
                    } catch (_) {
                      debugPrint('Não foi possível abrir configurações.');
                    }
                  },
                  child: const Text('Abrir configurações'),
                ),
              ]),
            ],
          )),
        ],
      ),
    );
  }

  Widget _home() {
    final today =
        DateFormat("EEEE, d 'de' MMMM", 'pt_BR').format(DateTime.now());
    final sorted = [...store.items]..sort((a, b) => a.time.compareTo(b.time));
    // Only doses expected today per each schedule (pauses and other days
    // do not appear and never become pending).
    final scheduleDay = DateTime.now();
    final dayKey = doseDateKey(scheduleDay);
    final historyIndex = DoseHistoryIndex(store.history);
    final scheduleEntries = store.dosesOn(scheduleDay)
      ..sort((a, b) => scheduledInstant(scheduleDay, a.time, a.occurrenceUtc)
          .compareTo(scheduledInstant(scheduleDay, b.time, b.occurrenceUtc)));
    final takenToday = scheduleEntries
        .where((entry) => historyIndex.isTaken(
            entry.medication.id, dayKey, entry.time,
            occurrenceUtc: entry.occurrenceUtc))
        .length;
    final totalToday = scheduleEntries.length;
    final next = scheduleEntries
        .where((entry) =>
            historyIndex.recordFor(entry.medication.id, dayKey, entry.time,
                occurrenceUtc: entry.occurrenceUtc) ==
            null)
        .firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 28),
      children: [
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Oi, ${store.profileName} 🌸',
                    style: TextStyle(
                        fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 5),
                Text('${today[0].toUpperCase()}${today.substring(1)}',
                    style: TextStyle(fontSize: 16, color: muted)),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: _openCoinShop,
                  icon: Icon(Icons.monetization_on_outlined, color: pink),
                  label: Text('${store.coins} moedas · Loja',
                      style:
                          TextStyle(color: pink, fontWeight: FontWeight.w700)),
                  style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft),
                ),
              ])),
          IconButton(
            tooltip: 'Personalizar nome e alarmes',
            onPressed: _openSettings,
            icon: Icon(Icons.settings_outlined, color: pink),
          ),
          GestureDetector(onTap: _showAbout, child: CatFace(size: 72)),
        ]),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: surfaceColor, borderRadius: BorderRadius.circular(28)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${takenToday} de ${totalToday} doses tomadas hoje',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700, color: ink)),
            const SizedBox(height: 14),
            ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  minHeight: 11,
                  value: totalToday == 0
                      ? 0
                      : (takenToday / totalToday).clamp(0.0, 1.0),
                  backgroundColor: progressTrack,
                  color: pink,
                )),
          ]),
        ),
        const SizedBox(height: 20),
        if (store.lowStockItems.isNotEmpty) ...[
          _stockAlertCard(store.lowStockItems),
          const SizedBox(height: 20),
        ],
        if (next != null)
          _nextCard(next.medication, next.time,
              occurrenceUtc: next.occurrenceUtc)
        else
          _emptyNext(store.nextOccurrence(DateTime.now())),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Doses de hoje 🐾',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: ink)),
          TextButton(
              onPressed: () => setState(() => tab = 1),
              child: Text('Ver todas')),
        ]),
        if (sorted.isEmpty)
          const EmptyState(text: 'Nenhum medicamento cadastrado ainda.')
        else if (scheduleEntries.isEmpty)
          const EmptyState(text: 'Nenhuma dose prevista para hoje.')
        else
          ...scheduleEntries.map((entry) => _doseTile(
              entry.medication, entry.time,
              occurrenceUtc: entry.occurrenceUtc,
              record: historyIndex.recordFor(
                  entry.medication.id, dayKey, entry.time,
                  occurrenceUtc: entry.occurrenceUtc))),
      ],
    );
  }

  Widget _stockAlertCard(List<Medication> lowStock) => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: alertSurface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: alertBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.shopping_bag_outlined, color: deepPink),
            SizedBox(width: 8),
            Text('Atenção ao estoque',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 17,
                )),
          ]),
          const SizedBox(height: 8),
          ...lowStock.map((m) => Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  Expanded(child: Text(m.name, style: TextStyle(color: ink))),
                  Text(
                    m.stockRemaining == 0 ? 'Acabou' : 'Restam ${m.stockLabel}',
                    style:
                        TextStyle(color: deepPink, fontWeight: FontWeight.w700),
                  ),
                ]),
              )),
          const SizedBox(height: 5),
          Text('Considere comprar mais antes de acabar.',
              style: TextStyle(color: muted, fontSize: 12)),
        ]),
      );

  Widget _nextCard(Medication m, String scheduledTime, {int? occurrenceUtc}) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration:
            BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Próximo remédio',
                style: TextStyle(color: Color(0xFFFFE5EF), fontSize: 16)),
            CatFace(size: 66),
          ]),
          Text(scheduledTime,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 38,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(m.name,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800)),
          Text(m.amount,
              style: const TextStyle(color: Colors.white, fontSize: 17)),
          if (m.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Text(m.note, style: TextStyle(color: Color(0xFFFFE5EF))),
            ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
                child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: surfaceColor,
                  foregroundColor: pink,
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: () => _handleDoseAction(m, scheduledTime,
                  occurrenceUtc: occurrenceUtc),
              child: Text('Registrar tomada',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            )),
          ]),
        ]),
      );

  Widget _emptyNext(
          ({Medication medication, DateTime day, String time})? upcoming) =>
      Container(
        padding: const EdgeInsets.all(22),
        decoration:
            BoxDecoration(color: pink, borderRadius: BorderRadius.circular(30)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Tudo em dia! 🌷',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 25,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              upcoming == null
                  ? 'Cadastre um medicamento ou aproveite seu descanso.'
                  : 'Próxima dose: ${upcoming.medication.name}, '
                      '${DateFormat("EEE, d/MM", 'pt_BR').format(upcoming.day)} às ${upcoming.time}.',
              style: const TextStyle(color: Colors.white)),
        ]),
      );

  Widget _doseTile(Medication m, String scheduledTime,
      {int? occurrenceUtc, required DoseRecord? record}) {
    final isTaken = record?.status == 'taken';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
          color: surfaceColor, borderRadius: BorderRadius.circular(24)),
      child: Row(children: [
        Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: blush, shape: BoxShape.circle),
            child: Icon(Icons.medication_outlined, color: pink, size: 27)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.name,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
          Text('${m.amount} · $scheduledTime', style: TextStyle(color: muted)),
          if (occurrenceUtc != null &&
              m
                      .slotsOn(DateTime.now())
                      .where((slot) => slot.time == scheduledTime)
                      .length >
                  1)
            Text(
                '${DateTime.fromMillisecondsSinceEpoch(occurrenceUtc, isUtc: true).toIso8601String().substring(11, 16)} UTC',
                style: TextStyle(color: muted, fontSize: 11)),
          if (m.stockRemaining != null)
            Text(
              'Estoque: ${m.stockLabel}',
              style: TextStyle(
                color: m.needsRestock ? deepPink : muted,
                fontSize: 12,
                fontWeight:
                    m.needsRestock ? FontWeight.w700 : FontWeight.normal,
              ),
            ),
        ])),
        Column(mainAxisSize: MainAxisSize.min, children: [
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: isTaken ? disabledSurface : pink,
                foregroundColor: isTaken ? muted : Colors.white),
            onPressed: () => _handleDoseAction(m, scheduledTime,
                occurrenceUtc: occurrenceUtc),
            child: Text(isTaken
                ? 'Tomado'
                : record?.status == 'skipped'
                    ? 'Pulei'
                    : record?.status == 'missed'
                        ? 'Esquecida'
                        : 'Tomei'),
          ),
          PopupMenuButton<String>(
            enabled: !isTaken,
            tooltip: 'Mais opções para esta dose',
            icon: Icon(Icons.more_horiz, color: muted),
            onSelected: (value) async {
              final dateKey = doseDateKey(DateTime.now());
              if (value == 'skipped' || value == 'missed') {
                await store.setDoseStatus(m, scheduledTime, dateKey, value,
                    occurrenceUtc: occurrenceUtc);
              } else {
                try {
                  await store.snoozeDose(
                      m, scheduledTime, dateKey, int.parse(value),
                      occurrenceUtc: occurrenceUtc);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('Lembrete adiado por $value minutos.')),
                    );
                  }
                } catch (error) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(
                              'Não foi possível adiar o lembrete: $error')),
                    );
                  }
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                  value: 'skipped', child: Text('Marcar como pulada')),
              PopupMenuItem(
                  value: 'missed', child: Text('Marcar como esquecida')),
              PopupMenuDivider(),
              PopupMenuItem(value: '5', child: Text('Adiar 5 minutos')),
              PopupMenuItem(value: '10', child: Text('Adiar 10 minutos')),
              PopupMenuItem(value: '15', child: Text('Adiar 15 minutos')),
              PopupMenuItem(value: '30', child: Text('Adiar 30 minutos')),
            ],
          ),
        ]),
      ]),
    );
  }

  Future<DateTime?> _chooseTakenDateTime({DateTime? initial}) async {
    final now = DateTime.now();
    var selectedDate = DateTime(
        (initial ?? now).year, (initial ?? now).month, (initial ?? now).day);
    var selectedTime = TimeOfDay.fromDateTime(initial ?? now);
    String? validationMessage;

    return showMiauDialog<DateTime>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          backgroundColor: blush,
          title: Text('Quando você tomou?',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Registre a data e o horário reais da dose.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.calendar_today_outlined, color: pink),
              title: Text('Data'),
              subtitle: Text(DateFormat('dd/MM/yyyy').format(selectedDate),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showDatePicker(
                  context: dialogContext,
                  initialDate: selectedDate,
                  firstDate: DateTime(now.year - 3),
                  lastDate: DateTime(now.year, now.month, now.day),
                  locale: const Locale('pt', 'BR'),
                );
                if (picked != null) {
                  setDialogState(() {
                    selectedDate = picked;
                    validationMessage = null;
                  });
                }
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.access_time, color: pink),
              title: Text('Horário'),
              subtitle: Text(selectedTime.format(dialogContext),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              onTap: () async {
                final picked = await showTimePicker(
                    context: dialogContext, initialTime: selectedTime);
                if (picked != null) {
                  setDialogState(() {
                    selectedTime = picked;
                    validationMessage = null;
                  });
                }
              },
            ),
            if (validationMessage != null)
              Align(
                  alignment: Alignment.centerLeft,
                  child: Text(validationMessage!,
                      style: TextStyle(color: Colors.red, fontSize: 12))),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () {
                final result = DateTime(selectedDate.year, selectedDate.month,
                    selectedDate.day, selectedTime.hour, selectedTime.minute);
                if (result.isAfter(DateTime.now())) {
                  setDialogState(() => validationMessage =
                      'A data e o horário não podem estar no futuro.');
                  return;
                }
                Navigator.pop(dialogContext, result);
              },
              child: const Text('Salvar registro'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleDoseAction(Medication medication, String scheduledTime,
      {int? occurrenceUtc}) async {
    final scheduledDay = DateTime.now();
    final existing = store.recordFor(medication, scheduledDay, scheduledTime,
        occurrenceUtc: occurrenceUtc);
    if (existing?.status == 'taken') {
      await store.removeDoseRecord(existing!);
      return;
    }
    final takenAt = await _chooseTakenDateTime();
    if (takenAt == null || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt,
        scheduledTime: scheduledTime,
        scheduledDateKey: doseDateKey(scheduledDay),
        occurrenceUtc: occurrenceUtc);
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    }
  }

  Future<void> _addHistoricalDose() async {
    if (store.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Cadastre um medicamento antes de registrar uma tomada.')),
      );
      return;
    }
    final medication = await showMiauDialog<Medication>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        title: Text('Qual medicamento você tomou?',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: store.items
                .map((item) => ListTile(
                      leading: Icon(Icons.medication_outlined, color: pink),
                      title: Text(item.name),
                      subtitle: Text(
                          '${item.amount} · ${item.isAsNeeded ? 'uso eventual' : item.isContinuous ? 'intervalo de ${item.currentVersion.intervalMinutes} min' : item.times.join(' / ')}'),
                      onTap: () => Navigator.pop(dialogContext, item),
                    ))
                .toList(),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'))
        ],
      ),
    );
    if (medication == null || !mounted) return;
    final takenAt = await _chooseTakenDateTime(initial: _historyDate);
    if (takenAt == null || !mounted) return;
    final historicalAsNeeded =
        medication.schedules.versionOn(takenAt)?.schedule.isAsNeeded ??
            medication.isAsNeeded;
    var scheduledDay = takenAt;
    if (!historicalAsNeeded) {
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime(takenAt.year, takenAt.month, takenAt.day),
        firstDate: DateTime(1900),
        lastDate: DateTime(takenAt.year, takenAt.month, takenAt.day),
        helpText: 'Data prevista da dose',
      );
      if (picked == null || !mounted) return;
      scheduledDay = picked;
    }
    final slots = medication.slotsOn(scheduledDay);
    if (!historicalAsNeeded && slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não há uma dose prevista nessa data.')),
      );
      return;
    }
    final selectedSlot = historicalAsNeeded
        ? null
        : await showMiauDialog<({String time, int? occurrenceUtc})>(
            context: context,
            builder: (dialogContext) => SimpleDialog(
              title: const Text('Qual horário da dose?'),
              children: slots
                  .map((slot) => SimpleDialogOption(
                        onPressed: () => Navigator.pop(dialogContext, slot),
                        child: Text(slot.occurrenceUtc == null
                            ? slot.time
                            : '${slot.time} · ${DateTime.fromMillisecondsSinceEpoch(slot.occurrenceUtc!, isUtc: true).toIso8601String().substring(11, 16)} UTC'),
                      ))
                  .toList(),
            ),
          );
    if ((selectedSlot == null && !historicalAsNeeded) || !mounted) return;
    final recorded = await store.recordDose(medication, takenAt,
        scheduledTime: selectedSlot?.time,
        occurrenceUtc: selectedSlot?.occurrenceUtc,
        scheduledDateKey:
            historicalAsNeeded ? null : doseDateKey(scheduledDay));
    if (!recorded && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('Esta dose deste horário já foi registrada nesta data.')),
      );
    } else if (mounted) {
      setState(() => _historyDate = scheduledDay);
    }
  }

  Future<void> _editDoseTime(DoseRecord record) async {
    final parsedDate = DateTime.tryParse(record.dateKey) ?? DateTime.now();
    final baseline = record.takenAt ?? parsedDate;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(baseline),
      helpText: 'Horário real da tomada',
      confirmText: 'Salvar',
      cancelText: 'Cancelar',
    );
    if (picked == null || !mounted) return;
    final updated = DateTime(baseline.year, baseline.month, baseline.day,
        picked.hour, picked.minute);
    if (updated.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('O horário não pode estar no futuro.')),
      );
      return;
    }
    await store.updateDoseTime(record, updated);
  }

  Future<void> _selectHistoryDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _historyDate.isAfter(today)
          ? DateTime(today.year, today.month, today.day)
          : DateTime(_historyDate.year, _historyDate.month, _historyDate.day),
      firstDate: DateTime(today.year - 3),
      lastDate: DateTime(today.year, today.month, today.day),
      locale: const Locale('pt', 'BR'),
    );
    if (selected != null) setState(() => _historyDate = selected);
  }

  Widget _historyRecordTile(DoseRecord record) {
    final actual = record.status == 'skipped'
        ? 'Dose pulada'
        : record.status == 'missed'
            ? 'Dose esquecida'
            : record.takenAt == null
                ? 'Horário não registrado na versão anterior'
                : 'Tomado às ${DateFormat('HH:mm').format(record.takenAt!)}';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
          color: surfaceColor, borderRadius: BorderRadius.circular(20)),
      child: Row(children: [
        Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: softPink, shape: BoxShape.circle),
            child: Icon(Icons.medication_outlined, color: deepPink)),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(record.medicationName,
              style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
          Text(record.amount, style: TextStyle(color: muted, fontSize: 12)),
          Text('$actual · Horário previsto ${record.scheduledTime}',
              style: TextStyle(color: muted, fontSize: 12)),
        ])),
        if (record.status == 'taken')
          IconButton(
            tooltip: 'Corrigir horário da tomada',
            onPressed: () => _editDoseTime(record),
            icon: Icon(Icons.edit_outlined, color: pink),
          ),
      ]),
    );
  }

  Widget _history() {
    final selectedKey = doseDateKey(_historyDate);
    final dayRecords = store.history
        .where((record) => record.dateKey == selectedKey)
        .toList()
      ..sort((a, b) =>
          (a.takenAt ?? DateTime(1970)).compareTo(b.takenAt ?? DateTime(1970)));

    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final periodStart = todayDate.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(periodStart);
    final endKey = doseDateKey(todayDate);
    final periodRecords = store.history
        .where((record) =>
            record.dateKey.compareTo(startKey) >= 0 &&
            record.dateKey.compareTo(endKey) <= 0)
        .toList();
    final takenRecords =
        periodRecords.where((record) => record.status == 'taken').toList();
    final skippedRecords =
        periodRecords.where((record) => record.status == 'skipped').toList();
    final missedRecords =
        periodRecords.where((record) => record.status == 'missed').toList();
    final activeDays =
        takenRecords.map((record) => record.dateKey).toSet().length;
    final average = takenRecords.length / _reportDays;
    final byMedicationTaken = <String, int>{};
    final byMedicationSkipped = <String, int>{};
    final byMedicationMissed = <String, int>{};
    final byMedicationUnrecorded = <String, int>{};
    final byDayTaken = <String, int>{};
    final byDaySkipped = <String, int>{};
    final byDayMissed = <String, int>{};
    final byDayUnrecorded = <String, int>{};

    for (final record in takenRecords) {
      byMedicationTaken.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDayTaken.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }
    for (final record in skippedRecords) {
      byMedicationSkipped.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDaySkipped.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }

    for (final record in missedRecords) {
      byMedicationMissed.update(record.medicationName, (value) => value + 1,
          ifAbsent: () => 1);
      byDayMissed.update(record.dateKey, (value) => value + 1,
          ifAbsent: () => 1);
    }

    final historyIndex = DoseHistoryIndex(store.history);
    // Estima doses vencidas sem registro apenas a partir do primeiro registro
    // conhecido de cada medicamento, para evitar presumir horários anteriores.
    for (final medication in store.items) {
      final firstDate = historyIndex.firstDateFor(medication.id);
      final trackingStart =
          firstDate == null ? todayDate : DateTime.parse(firstDate);
      final start =
          trackingStart.isAfter(periodStart) ? trackingStart : periodStart;
      for (var day = start;
          !day.isAfter(todayDate);
          day = day.add(const Duration(days: 1))) {
        final key = doseDateKey(day);
        if (hasHistoricalScheduleMismatchForDay(
          medication: medication,
          records: historyIndex.recordsOn(medication.id, key),
          dateKey: key,
        )) {
          // Há registros feitos na agenda antiga; não inventamos pendências
          // usando os horários atuais para esse dia.
          continue;
        }
        // Pauses, days off and as-needed use never become pending doses.
        for (final slot in medication.schedules.countsOn(day)
            ? medication.slotsOn(day)
            : <({String time, int? occurrenceUtc})>[]) {
          final parts = slot.time.split(':');
          final due = slot.occurrenceUtc == null
              ? DateTime(day.year, day.month, day.day, int.parse(parts[0]),
                  int.parse(parts[1]))
              : DateTime.fromMillisecondsSinceEpoch(slot.occurrenceUtc!,
                  isUtc: true);
          if (!due.isBefore(today)) continue;
          final record = historyIndex.recordFor(medication.id, key, slot.time,
              occurrenceUtc: slot.occurrenceUtc);
          if (record != null) continue;
          byMedicationUnrecorded.update(medication.name, (value) => value + 1,
              ifAbsent: () => 1);
          byDayUnrecorded.update(key, (value) => value + 1, ifAbsent: () => 1);
        }
      }
    }

    final medicationNames = <String>{
      ...byMedicationTaken.keys,
      ...byMedicationSkipped.keys,
      ...byMedicationMissed.keys,
      ...byMedicationUnrecorded.keys,
    }.toList();
    medicationNames.sort((a, b) {
      final aTotal = (byMedicationTaken[a] ?? 0) +
          (byMedicationSkipped[a] ?? 0) +
          (byMedicationMissed[a] ?? 0) +
          (byMedicationUnrecorded[a] ?? 0);
      final bTotal = (byMedicationTaken[b] ?? 0) +
          (byMedicationSkipped[b] ?? 0) +
          (byMedicationMissed[b] ?? 0) +
          (byMedicationUnrecorded[b] ?? 0);
      return bTotal.compareTo(aTotal);
    });

    final activityBuckets = <({
      String label,
      int taken,
      int skipped,
      int missed,
      int unrecorded
    })>[];
    if (_reportDays == 7) {
      for (var offset = 0; offset < 7; offset++) {
        final date = periodStart.add(Duration(days: offset));
        final key = doseDateKey(date);
        activityBuckets.add((
          label: DateFormat('dd/MM').format(date),
          taken: byDayTaken[key] ?? 0,
          skipped: byDaySkipped[key] ?? 0,
          missed: byDayMissed[key] ?? 0,
          unrecorded: byDayUnrecorded[key] ?? 0,
        ));
      }
    } else {
      final bucketCount = (_reportDays / 7).ceil();
      for (var bucket = 0; bucket < bucketCount; bucket++) {
        final start = periodStart.add(Duration(days: bucket * 7));
        final endCandidate = start.add(const Duration(days: 6));
        final end = endCandidate.isAfter(todayDate) ? todayDate : endCandidate;
        var taken = 0, skipped = 0, missed = 0, unrecorded = 0;
        for (var day = start;
            !day.isAfter(end);
            day = day.add(const Duration(days: 1))) {
          final key = doseDateKey(day);
          taken += byDayTaken[key] ?? 0;
          skipped += byDaySkipped[key] ?? 0;
          missed += byDayMissed[key] ?? 0;
          unrecorded += byDayUnrecorded[key] ?? 0;
        }
        activityBuckets.add((
          label:
              "${DateFormat('dd/MM').format(start)}–${DateFormat('dd/MM').format(end)}",
          taken: taken,
          skipped: skipped,
          missed: missed,
          unrecorded: unrecorded,
        ));
      }
    }
    final totalSkipped = skippedRecords.length;
    final totalMissed = missedRecords.length;
    final totalUnrecorded =
        byDayUnrecorded.values.fold<int>(0, (sum, value) => sum + value);
    // Adherence counts only doses expected by the schedule in force that
    // day: as-needed use and cycle pauses neither help nor hurt it.
    final adherenceLookup = DoseAdherenceLookup(store.items);
    int counted(List<DoseRecord> records) =>
        records.where(adherenceLookup.counts).length;
    final countedTaken = counted(takenRecords);
    final totalDue = countedTaken +
        counted(skippedRecords) +
        counted(missedRecords) +
        totalUnrecorded;
    final adherence = totalDue == 0 ? 0.0 : countedTaken / totalDue;
    final timeSuggestions = buildDoseTimeSuggestions(
      medications: store.items,
      records: takenRecords,
    );
    final punctualityRecords =
        takenRecords.where((record) => record.takenAt != null).toList();
    var earlyCount = 0,
        onTimeCount = 0,
        lateUnderHourCount = 0,
        lateOverHourCount = 0;
    for (final record in punctualityRecords) {
      final scheduled = record.occurrenceUtc == null
          ? DateTime.tryParse('${record.dateKey}T${record.scheduledTime}:00')
          : DateTime.fromMillisecondsSinceEpoch(record.occurrenceUtc!,
              isUtc: true);
      if (scheduled == null) continue;
      final difference = record.takenAt!.difference(scheduled).inMinutes;
      if (difference < -15) {
        earlyCount++;
      } else if (difference <= 15) {
        onTimeCount++;
      } else if (difference <= 60) {
        lateUnderHourCount++;
      } else {
        lateOverHourCount++;
      }
    }
    final medicationRanking = medicationNames;

    return ListView(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 96),
        children: [
          Text('Histórico',
              style: TextStyle(
                  fontSize: 29, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 5),
          Text('Consulte as doses por dia e acompanhe seus registros.',
              style: TextStyle(color: muted)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
                color: surfaceColor, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              IconButton(
                  onPressed: () => setState(() => _historyDate =
                      _historyDate.subtract(const Duration(days: 1))),
                  icon: Icon(Icons.chevron_left, color: pink)),
              Expanded(
                  child: TextButton.icon(
                onPressed: _selectHistoryDate,
                icon: Icon(Icons.calendar_month, color: pink),
                label: Text(
                    DateFormat("EEEE, d 'de' MMMM 'de' yyyy", 'pt_BR')
                        .format(_historyDate),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
              )),
              IconButton(
                onPressed: doseDateKey(_historyDate) == endKey
                    ? null
                    : () => setState(() => _historyDate =
                        _historyDate.add(const Duration(days: 1))),
                icon: Icon(Icons.chevron_right, color: pink),
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _addHistoricalDose,
                icon: Icon(Icons.add_circle_outline, color: pink),
                label: Text('Registrar uma dose',
                    style: TextStyle(color: pink, fontWeight: FontWeight.w700)),
              )),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: surfaceColor, borderRadius: BorderRadius.circular(22)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  '${dayRecords.where((record) => record.status == 'taken').length} tomada(s) · ${dayRecords.where((record) => record.status == 'skipped').length} pulada(s) · ${dayRecords.where((record) => record.status == 'missed').length} esquecida(s)',
                  style: TextStyle(
                      color: ink, fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(
                  dayRecords.isEmpty
                      ? 'Nenhuma dose registrada nesta data.'
                      : 'Tomadas, doses puladas e esquecidas registradas neste dia.',
                  style: TextStyle(color: muted, fontSize: 12)),
            ]),
          ),
          const SizedBox(height: 14),
          if (dayRecords.isEmpty)
            const EmptyState(
                text:
                    'Nenhum registro neste dia. Quando você registrar uma tomada, ela aparecerá aqui com o horário real.')
          else
            ...dayRecords.map(_historyRecordTile),
          const SizedBox(height: 18),
          Text('Relatórios',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800, color: ink)),
          const SizedBox(height: 5),
          Text('Resumo dos registros de doses neste aparelho.',
              style: TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, children: [
            OutlinedButton.icon(
                onPressed: _exportHistoryCsv,
                icon: const Icon(Icons.table_chart_outlined),
                label: const Text('CSV')),
            OutlinedButton.icon(
                onPressed: _exportHistoryPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('PDF')),
            OutlinedButton.icon(
                onPressed: _exportBackup,
                icon: const Icon(Icons.backup_outlined),
                label: const Text('Backup')),
            OutlinedButton.icon(
                onPressed: _restoreBackup,
                icon: const Icon(Icons.restore),
                label: const Text('Restaurar')),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            ChoiceChip(
                label: const Text('7 dias'),
                selected: _reportDays == 7,
                onSelected: (_) => setState(() => _reportDays = 7)),
            ChoiceChip(
                label: const Text('30 dias'),
                selected: _reportDays == 30,
                onSelected: (_) => setState(() => _reportDays = 30)),
            ChoiceChip(
                label: const Text('90 dias'),
                selected: _reportDays == 90,
                onSelected: (_) => setState(() => _reportDays = 90)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _reportMetric('${takenRecords.length}', 'Tomadas')),
            const SizedBox(width: 8),
            Expanded(child: _reportMetric('$totalSkipped', 'Puladas')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _reportMetric('$totalMissed', 'Esquecidas')),
            const SizedBox(width: 8),
            Expanded(child: _reportMetric('$totalUnrecorded', 'Sem registro')),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _reportMetric(
                    '${(adherence * 100).round()}%', 'Adesão estimada')),
            const SizedBox(width: 7),
            Expanded(child: _reportMetric('$activeDays', 'Dias com tomadas')),
            const SizedBox(width: 7),
            Expanded(
                child: _reportMetric(
                    average.toStringAsFixed(1).replaceAll('.', ','),
                    'Tomadas/dia')),
          ]),
          const SizedBox(height: 16),
          Text('Pontualidade das tomadas registradas',
              style: TextStyle(
                  color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(
              'Considera o horário previsto e o horário real salvo. Até 15 minutos de diferença é classificado como no horário.',
              style: TextStyle(color: muted, fontSize: 11)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _reportMetric('$onTimeCount', 'No horário'),
            _reportMetric('$earlyCount', 'Antecipadas'),
            _reportMetric('$lateUnderHourCount', 'Atraso até 1h'),
            _reportMetric('$lateOverHourCount', 'Atraso acima de 1h'),
          ]),
          if (timeSuggestions.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Sugestões de horário',
                style: TextStyle(
                  color: ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                )),
            const SizedBox(height: 4),
            Text(
              'Média dos horários reais das últimas $_reportDays dias. A sugestão aparece após pelo menos 3 tomadas registradas e quando a diferença passa de 1 hora.',
              style: TextStyle(color: muted, fontSize: 11),
            ),
            const SizedBox(height: 8),
            ...timeSuggestions.map((suggestion) {
              final medication = suggestion.medication;
              final differenceHours = suggestion.differenceMinutes ~/ 60;
              final differenceRemainder = suggestion.differenceMinutes % 60;
              final differenceLabel = differenceHours > 0
                  ? '${differenceHours}h${differenceRemainder == 0 ? '' : ' ${differenceRemainder}min'}'
                  : '${differenceRemainder}min';
              return Container(
                margin: const EdgeInsets.only(bottom: 9),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: alertBorder),
                ),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(Icons.schedule_rounded, color: deepPink),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(medication.name,
                                style: TextStyle(
                                  color: ink,
                                  fontWeight: FontWeight.w800,
                                ))),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                        'Previsto às ${suggestion.scheduledTime}, mas você costuma tomar às ${suggestion.averageTakenTime}.',
                        style: TextStyle(color: ink, fontSize: 13),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Média de ${suggestion.sampleCount} tomadas · diferença de $differenceLabel.',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                      const SizedBox(height: 8),
                      Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton.tonalIcon(
                            onPressed: suggestion.conflictsWithExistingTime
                                ? null
                                : () async {
                                    final newTimes = medication.times
                                        .map((time) =>
                                            time == suggestion.scheduledTime
                                                ? suggestion.averageTakenTime
                                                : time)
                                        .toList();
                                    // A new version from today keeps the
                                    // schedule and the past untouched.
                                    final now = DateTime.now();
                                    final updated = medication.withSchedules(
                                      medication.schedules.withVersion(
                                        ScheduleVersion(
                                          effectiveFrom: DateTime(
                                              now.year, now.month, now.day),
                                          schedule: medication.schedule,
                                          times: _normalizeMedicationTimes(
                                              newTimes),
                                        ),
                                      ),
                                    );
                                    await store.update(updated);
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(SnackBar(
                                        content: Text(
                                            'Horário de ${medication.name} alterado para ${suggestion.averageTakenTime}.'),
                                      ));
                                    }
                                  },
                            icon: const Icon(Icons.edit_calendar_outlined,
                                size: 18),
                            label: Text(suggestion.conflictsWithExistingTime
                                ? 'Horário já cadastrado'
                                : 'Ajustar para ${suggestion.averageTakenTime}'),
                          )),
                    ]),
              );
            }),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Ajustar o alarme não altera a dose. Confirme se o novo horário respeita a orientação da prescrição ou de um profissional de saúde.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(_reportDays == 7 ? 'Atividade por dia' : 'Atividade por semana',
              style: TextStyle(
                  color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Row(children: [
            _reportLegend(pink, 'Tomadas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.orange.shade400, 'Puladas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.deepOrange, 'Esquecidas'),
            const SizedBox(width: 12),
            _reportLegend(Colors.blueGrey, 'Sem registro'),
          ]),
          const SizedBox(height: 12),
          if (totalDue == 0)
            Text('Ainda não há doses previstas ou registradas neste período.',
                style: TextStyle(color: muted))
          else
            ...activityBuckets.map((entry) {
              final total =
                  entry.taken + entry.skipped + entry.missed + entry.unrecorded;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  SizedBox(
                      width: _reportDays == 7 ? 55 : 100,
                      child: Text(entry.label,
                          style: TextStyle(color: muted, fontSize: 11))),
                  Expanded(
                      child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                        height: 12,
                        child: Row(children: [
                          if (entry.taken > 0)
                            Expanded(
                                flex: entry.taken,
                                child: Container(color: pink)),
                          if (entry.skipped > 0)
                            Expanded(
                                flex: entry.skipped,
                                child:
                                    Container(color: Colors.orange.shade400)),
                          if (entry.missed > 0)
                            Expanded(
                                flex: entry.missed,
                                child: Container(color: Colors.deepOrange)),
                          if (entry.unrecorded > 0)
                            Expanded(
                                flex: entry.unrecorded,
                                child: Container(color: Colors.blueGrey)),
                          if (total == 0)
                            Expanded(child: Container(color: progressTrack)),
                        ])),
                  )),
                  const SizedBox(width: 8),
                  SizedBox(
                      width: 28,
                      child: Text('$total',
                          textAlign: TextAlign.end,
                          style: TextStyle(
                              color: ink, fontWeight: FontWeight.w700))),
                ]),
              );
            }),
          if (medicationRanking.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Por medicamento',
                style: TextStyle(
                    color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            ...medicationRanking.map((name) {
              final taken = byMedicationTaken[name] ?? 0;
              final skipped = byMedicationSkipped[name] ?? 0;
              final missed = byMedicationMissed[name] ?? 0;
              final unrecorded = byMedicationUnrecorded[name] ?? 0;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(name, style: TextStyle(color: ink)),
                subtitle: Text(
                    '$taken tomada(s) · $skipped pulada(s) · $missed esquecida(s) · $unrecorded sem registro',
                    style: TextStyle(color: muted, fontSize: 11)),
                trailing: Text('${taken + skipped + unrecorded}',
                    style: TextStyle(
                        color: deepPink, fontWeight: FontWeight.w800)),
              );
            }),
          ],
          const SizedBox(height: 12),
          Text(
              '“Sem registro” é uma estimativa: o horário já passou e não existe tomada, dose pulada ou esquecida salva. O cálculo histórico começa no primeiro registro conhecido de cada medicamento; se ele não tiver histórico, considera apenas hoje, e usa os horários atualmente cadastrados. Alterações antigas de horários podem afetar a estimativa. Isso não confirma que a dose foi esquecida.',
              style: TextStyle(color: muted, fontSize: 11)),
        ]);
  }

  Widget _reportLegend(Color color, String label) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(color: muted, fontSize: 10)),
      ]);

  Widget _reportMetric(String value, String label) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: surfaceColor, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              style: TextStyle(
                  color: deepPink, fontWeight: FontWeight.w800, fontSize: 21)),
          Text(label, style: TextStyle(color: muted, fontSize: 10)),
        ]),
      );

  Future<void> _exportHistoryCsv() async {
    final rows = <List<String>>[
      [
        'Data',
        'Medicamento',
        'Dose',
        'Horário previsto',
        'Horário real',
        'Status'
      ],
      ...store.history.map((record) => [
            record.dateKey,
            record.medicationName,
            record.amount,
            record.scheduledTime,
            record.takenAt == null
                ? ''
                : DateFormat('HH:mm').format(record.takenAt!),
            record.status == 'taken'
                ? 'Tomada'
                : record.status == 'skipped'
                    ? 'Pulada'
                    : 'Esquecida',
          ]),
    ];
    String quote(String value) => '"${value.replaceAll('"', '""')}"';
    final csv = rows.map((row) => row.map(quote).join(';')).join('\r\n');
    final bytes = Uint8List.fromList(utf8.encode('\uFEFF$csv'));
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(bytes,
            mimeType: 'text/csv', name: 'miau-remedios-historico.csv')
      ],
      text: 'Histórico do Miau Remédios',
    ));
  }

  Future<void> _exportHistoryPdf() async {
    final document = pw.Document();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final reportStart = today.subtract(Duration(days: _reportDays - 1));
    final startKey = doseDateKey(reportStart);
    final endKey = doseDateKey(today);
    final normalizedHistory = deduplicateDoseRecords(store.history);
    final periodRecords = normalizedHistory
        .where((record) =>
            record.dateKey.compareTo(startKey) >= 0 &&
            record.dateKey.compareTo(endKey) <= 0)
        .toList()
      ..sort((a, b) {
        final dateOrder = b.dateKey.compareTo(a.dateKey);
        if (dateOrder != 0) return dateOrder;
        return a.scheduledTime.compareTo(b.scheduledTime);
      });

    final adherenceLookup = DoseAdherenceLookup(store.items);
    final takenRecords = <DoseRecord>[];
    var skipped = 0, missed = 0, total = 0, countedTaken = 0;
    for (final record in periodRecords) {
      final counts = adherenceLookup.counts(record);
      if (counts) total++;
      switch (record.status) {
        case 'taken':
          takenRecords.add(record);
          if (counts) countedTaken++;
        case 'skipped':
          skipped++;
        case 'missed':
          missed++;
      }
    }
    final taken = takenRecords.length;
    final adherence = total == 0 ? 0.0 : countedTaken / total * 100;
    final suggestions = buildDoseTimeSuggestions(
      medications: store.items,
      records: takenRecords,
    );

    const blush = pdf.PdfColor.fromInt(0xFFFFF3F7);
    const deepPink = pdf.PdfColor.fromInt(0xFFAD356B);
    const ink = pdf.PdfColor.fromInt(0xFF34232D);
    const muted = pdf.PdfColor.fromInt(0xFF927985);
    const white = pdf.PdfColor.fromInt(0xFFFFFFFF);
    const softPink = pdf.PdfColor.fromInt(0xFFF8D7E5);
    const borderRose = pdf.PdfColor.fromInt(0xFFF1D1DE);
    const paleGreen = pdf.PdfColor.fromInt(0xFFEAF5EE);
    const green = pdf.PdfColor.fromInt(0xFF397A55);
    const paleAmber = pdf.PdfColor.fromInt(0xFFFFF3DB);
    const amber = pdf.PdfColor.fromInt(0xFF93631C);
    const paleRed = pdf.PdfColor.fromInt(0xFFFFE9E9);
    const red = pdf.PdfColor.fromInt(0xFFAC4545);

    pw.Widget metricCard(String label, String value, String detail,
        pdf.PdfColor background, pdf.PdfColor accent) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: background,
            borderRadius: pw.BorderRadius.circular(13),
            border: pw.Border.all(color: borderRose, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label,
                  style: pw.TextStyle(
                    color: muted,
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 5),
              pw.Text(value,
                  style: pw.TextStyle(
                    color: accent,
                    fontSize: 19,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 3),
              pw.Text(detail,
                  style: const pw.TextStyle(color: muted, fontSize: 6.5)),
            ],
          ),
        ),
      );
    }

    pw.Widget sectionTitle(String title, String subtitle) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 8),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(title,
                  style: pw.TextStyle(
                    color: deepPink,
                    fontSize: 12,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 2),
              pw.Text(subtitle,
                  style: const pw.TextStyle(color: muted, fontSize: 7.5)),
            ],
          ),
        );

    final dateFormat = DateFormat('dd/MM/yy');
    final timeFormat = DateFormat('HH:mm');
    final formattedDates = <String, String>{};
    final historyRows = periodRecords.map((record) {
      final dateLabel = formattedDates.putIfAbsent(record.dateKey, () {
        final date = DateTime.tryParse(record.dateKey);
        return date == null ? record.dateKey : dateFormat.format(date);
      });
      final status = switch (record.status) {
        'taken' => 'Tomada',
        'skipped' => 'Pulada',
        'missed' => 'Esquecida',
        _ => 'Sem confirmação',
      };
      return [
        dateLabel,
        record.medicationName,
        record.amount.isEmpty ? '—' : record.amount,
        record.scheduledTime,
        record.takenAt == null ? '—' : timeFormat.format(record.takenAt!),
        status,
      ];
    }).toList();

    document.addPage(pw.MultiPage(
      pageFormat: pdf.PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 34, 32, 42),
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
      header: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 9),
        decoration: const pw.BoxDecoration(
          border:
              pw.Border(bottom: pw.BorderSide(color: borderRose, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('MIAU REMÉDIOS',
                style: pw.TextStyle(
                  color: deepPink,
                  fontSize: 9,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1.2,
                )),
            pw.Text('RELATÓRIO DE ACOMPANHAMENTO',
                style: const pw.TextStyle(color: muted, fontSize: 7)),
          ],
        ),
      ),
      footer: (context) => pw.Container(
        alignment: pw.Alignment.centerRight,
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: borderRose, width: 0.6)),
        ),
        child: pw.Text(
          'Página ${context.pageNumber} de ${context.pagesCount}',
          style: const pw.TextStyle(color: muted, fontSize: 7),
        ),
      ),
      build: (context) => [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(19),
          decoration: pw.BoxDecoration(
            color: blush,
            borderRadius: pw.BorderRadius.circular(18),
            border: pw.Border.all(color: borderRose, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: softPink,
                  borderRadius: pw.BorderRadius.circular(20),
                ),
                child: pw.Text('RESUMO DE SAÚDE',
                    style: pw.TextStyle(
                      color: deepPink,
                      fontSize: 7,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.8,
                    )),
              ),
              pw.SizedBox(height: 10),
              pw.Text('Seu tratamento, em perspectiva',
                  style: pw.TextStyle(
                      color: ink,
                      fontSize: 19,
                      fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 5),
              pw.Text(
                '${DateFormat('dd/MM/yyyy').format(reportStart)} a ${DateFormat('dd/MM/yyyy').format(today)}  •  $_reportDays dias',
                style: const pw.TextStyle(color: muted, fontSize: 8),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Gerado em ${DateFormat('dd/MM/yyyy às HH:mm').format(now)}',
                style: const pw.TextStyle(color: muted, fontSize: 7.5),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 15),
        sectionTitle('Visão geral',
            'Resumo dos registros encontrados no período selecionado'),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            metricCard('ADESÃO REGISTRADA', '${adherence.toStringAsFixed(0)}%',
                '$taken de $total doses', blush, deepPink),
            pw.SizedBox(width: 7),
            metricCard(
                'TOMADAS', '$taken', 'Doses confirmadas', paleGreen, green),
            pw.SizedBox(width: 7),
            metricCard('PULADAS', '$skipped', 'Marcadas como puladas',
                paleAmber, amber),
            pw.SizedBox(width: 7),
            metricCard('ESQUECIDAS', '$missed', 'Marcadas como esquecidas',
                paleRed, red),
          ],
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: pw.BoxDecoration(
            color: white,
            borderRadius: pw.BorderRadius.circular(11),
            border: pw.Border.all(color: borderRose, width: 0.7),
          ),
          child: pw.Row(children: [
            pw.Expanded(
                child: pw.Text('Total de doses com registro',
                    style: const pw.TextStyle(color: muted, fontSize: 8))),
            pw.Text('$total',
                style: pw.TextStyle(
                  color: ink,
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                )),
          ]),
        ),
        pw.SizedBox(height: 17),
        sectionTitle('Medicamentos cadastrados',
            'Posologia e informações registradas no aplicativo'),
        if (store.items.isEmpty)
          pw.Text('Nenhum medicamento cadastrado.',
              style: const pw.TextStyle(color: muted, fontSize: 9))
        else
          ...store.items.map((medication) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 7),
                padding: const pw.EdgeInsets.all(11),
                decoration: pw.BoxDecoration(
                  color: white,
                  borderRadius: pw.BorderRadius.circular(13),
                  border: pw.Border.all(color: borderRose, width: 0.7),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(medication.name,
                        style: pw.TextStyle(
                          color: deepPink,
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        )),
                    pw.SizedBox(height: 5),
                    pw.Wrap(spacing: 5, runSpacing: 4, children: [
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: pw.BoxDecoration(
                            color: blush,
                            borderRadius: pw.BorderRadius.circular(8)),
                        child: pw.Text('Dose: ${medication.amount}',
                            style:
                                const pw.TextStyle(color: ink, fontSize: 7.5)),
                      ),
                      pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                            horizontal: 7, vertical: 4),
                        decoration: pw.BoxDecoration(
                            color: blush,
                            borderRadius: pw.BorderRadius.circular(8)),
                        child: pw.Text(
                            medication.isContinuous
                                ? 'Intervalo contínuo: ${medication.currentVersion.intervalMinutes} min'
                                : 'Horários: ${medication.times.join(' • ')}',
                            style:
                                const pw.TextStyle(color: ink, fontSize: 7.5)),
                      ),
                      if (medication.stockRemaining != null)
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: pw.BoxDecoration(
                              color: blush,
                              borderRadius: pw.BorderRadius.circular(8)),
                          child: pw.Text(
                              'Estoque: ${formatQuantity(medication.stockRemaining!)} ${medication.stockUnit}',
                              style: const pw.TextStyle(
                                  color: ink, fontSize: 7.5)),
                        ),
                    ]),
                    if (medication.note.trim().isNotEmpty) ...[
                      pw.SizedBox(height: 6),
                      pw.Text('Observações: ${medication.note}',
                          style:
                              const pw.TextStyle(color: muted, fontSize: 7.5)),
                    ],
                  ],
                ),
              )),
        if (suggestions.isNotEmpty) ...[
          pw.SizedBox(height: 9),
          sectionTitle('Padrões de horário observados',
              'Médias calculadas a partir de pelo menos 3 doses tomadas e registradas'),
          ...suggestions.map((suggestion) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 6),
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: blush,
                  borderRadius: pw.BorderRadius.circular(12),
                  border: pw.Border.all(color: borderRose, width: 0.7),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(suggestion.medication.name,
                        style: pw.TextStyle(
                          color: deepPink,
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                        )),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Programado: ${suggestion.scheduledTime}  •  Média registrada: ${suggestion.averageTakenTime}',
                      style: const pw.TextStyle(color: ink, fontSize: 7.5),
                    ),
                    pw.Text('${suggestion.sampleCount} registros considerados',
                        style: const pw.TextStyle(color: muted, fontSize: 7)),
                    if (suggestion.conflictsWithExistingTime)
                      pw.Text(
                          'A média coincide com outro horário já cadastrado.',
                          style: const pw.TextStyle(color: amber, fontSize: 7)),
                  ],
                ),
              )),
        ],
        pw.SizedBox(height: 15),
        sectionTitle('Histórico de doses',
            'Data, dose prevista, horário registrado e situação'),
        if (historyRows.isEmpty)
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
                color: blush, borderRadius: pw.BorderRadius.circular(12)),
            child: pw.Text('Não há doses registradas neste período.',
                style: const pw.TextStyle(color: muted, fontSize: 9)),
          )
        else
          pw.Table(
            border: pw.TableBorder(
              horizontalInside:
                  const pw.BorderSide(color: borderRose, width: 0.45),
              bottom: const pw.BorderSide(color: borderRose, width: 0.7),
            ),
            columnWidths: const {
              0: pw.FlexColumnWidth(1.05),
              1: pw.FlexColumnWidth(1.8),
              2: pw.FlexColumnWidth(1.25),
              3: pw.FlexColumnWidth(0.72),
              4: pw.FlexColumnWidth(0.72),
              5: pw.FlexColumnWidth(0.9),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: softPink),
                children:
                    ['DATA', 'MEDICAMENTO', 'DOSE', 'PREV.', 'REAL', 'STATUS']
                        .map((label) => pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 8),
                              child: pw.Text(label,
                                  style: pw.TextStyle(
                                    color: deepPink,
                                    fontSize: 6.5,
                                    fontWeight: pw.FontWeight.bold,
                                  )),
                            ))
                        .toList(),
              ),
              ...historyRows.asMap().entries.map((entry) => pw.TableRow(
                    decoration: pw.BoxDecoration(
                        color: entry.key.isEven ? white : blush),
                    children: entry.value
                        .map((value) => pw.Padding(
                              padding: const pw.EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 7),
                              child: pw.Text(value,
                                  style: const pw.TextStyle(
                                      color: ink, fontSize: 7)),
                            ))
                        .toList(),
                  )),
            ],
          ),
        pw.SizedBox(height: 15),
        pw.Container(
          padding: const pw.EdgeInsets.all(11),
          decoration: pw.BoxDecoration(
            color: blush,
            borderRadius: pw.BorderRadius.circular(12),
            border: pw.Border.all(color: borderRose, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text('Nota importante',
                  style: pw.TextStyle(
                    color: deepPink,
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  )),
              pw.SizedBox(height: 4),
              pw.Text(
                'Este documento reúne informações registradas pelo usuário no Miau Remédios. Não substitui receita, prontuário ou avaliação profissional. A porcentagem considera apenas doses com registro no período; doses sem registro não são classificadas automaticamente como esquecidas.',
                style: const pw.TextStyle(
                    color: muted, fontSize: 7, lineSpacing: 2),
              ),
            ],
          ),
        ),
      ],
    ));

    await Printing.sharePdf(
      bytes: await document.save(),
      filename: 'miau-remedios-relatorio.pdf',
    );
  }

  Future<void> _exportBackup() async {
    final json =
        const JsonEncoder.withIndent('  ').convert(store.createBackupData());
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(
          Uint8List.fromList(utf8.encode(json)),
          mimeType: 'application/json',
          name: 'miau-remedios-backup.json',
        )
      ],
      text: 'Backup dos dados do Miau Remédios',
    ));
  }

  Future<void> _restoreBackup() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );
    if (picked == null || picked.files.single.bytes == null || !mounted) return;
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(utf8.decode(picked.files.single.bytes!));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
            'O arquivo selecionado não contém um objeto JSON válido.');
      }
      data = decoded;
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Arquivo de backup inválido.')),
      );
      return;
    }
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text('Restaurar backup?',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: Text(
          'Os medicamentos, histórico, moedas e personalizações atuais serão substituídos pelos dados do arquivo selecionado.',
          style: TextStyle(color: ink),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await store.restoreBackupData(data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text(
                'Backup restaurado. Os dados e lembretes foram atualizados.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não foi possível restaurar o backup.')),
      );
    }
  }

  Future<void> _showAbout() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (!mounted) return;
    showMiauDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          CatFace(size: 88),
          const SizedBox(height: 12),
          Text('Miau Remédios',
              style: TextStyle(
                  color: ink, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('Desenvolvido por: Clara Cavalcante',
              textAlign: TextAlign.center, style: TextStyle(color: ink)),
          const SizedBox(height: 4),
          Text('Versão ${packageInfo.version}',
              style: TextStyle(color: muted, fontSize: 12)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fechar'))
        ],
      ),
    );
  }

  Future<void> _openCoinShop() => openCoinShop(context);

  List<Widget> _releaseNoteWidgets(String notes) {
    final lines = notes
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .where((line) => !line.toLowerCase().contains('full changelog'))
        .where((line) => !line.toLowerCase().contains('comparação completa'))
        .where((line) => !line.startsWith('http'))
        .toList();
    if (lines.isEmpty) {
      return [
        Text(
          'Esta versão traz melhorias e ajustes para o Miau Remédios.',
          style: TextStyle(color: ink, height: 1.4),
        ),
      ];
    }

    return lines.map((line) {
      final isBullet = line.startsWith('- ') || line.startsWith('* ');
      final isHeading = line.startsWith('#');
      final clean = line
          .replaceFirst(RegExp(r'^#{1,4}\s*'), '')
          .replaceFirst(RegExp(r'^[-*]\s*'), '')
          .trim();
      if (clean.isEmpty) return const SizedBox.shrink();
      if (isHeading) {
        return Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 5),
          child: Text(clean,
              style: TextStyle(
                color: ink,
                fontWeight: FontWeight.w800,
                fontSize: 13,
              )),
        );
      }
      if (isBullet) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child:
                    Icon(Icons.check_circle_rounded, size: 15, color: deepPink),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(clean,
                      style:
                          TextStyle(color: ink, height: 1.35, fontSize: 13))),
            ],
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(clean,
            style: TextStyle(color: ink, height: 1.35, fontSize: 13)),
      );
    }).toList();
  }

  Future<void> _showAvailableUpdateDialog({
    required String version,
    required String notes,
  }) async {
    if (!mounted) return;

    final accepted = await showMiauDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        titlePadding: const EdgeInsets.fromLTRB(24, 22, 24, 8),
        contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
        actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: softPink,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(Icons.system_update_alt_rounded, color: deepPink),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Uma novidade chegou!',
                      style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w800,
                          fontSize: 18)),
                  Text('Miau Remédios · versão $version',
                      style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: alertBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.auto_awesome_rounded,
                          color: deepPink, size: 18),
                      const SizedBox(width: 7),
                      Text('O que mudou',
                          style: TextStyle(
                            color: deepPink,
                            fontWeight: FontWeight.w800,
                          )),
                    ]),
                    const SizedBox(height: 10),
                    ..._releaseNoteWidgets(notes),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, color: muted, size: 16),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'A atualização será baixada no aplicativo. Depois, o Android pedirá sua confirmação para instalar.',
                      style:
                          TextStyle(color: muted, fontSize: 12, height: 1.35),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Baixar atualização'),
          ),
        ],
      ),
    );

    if (accepted == true && mounted) {
      await _downloadAndInstallUpdate();
    }
  }

  Future<void> _downloadAndInstallUpdate() async {
    const owner = 'claralimasilva';
    const repository = 'miau-remedios';
    final updater = FlutterOtaUpdate(
      owner: owner,
      repo: repository,
      assetPattern: RegExp(r'^miau-remedios-[0-9]+\.[0-9]+\.[0-9]+\.apk$'),
    );

    var downloadingDialogOpen = false;
    StateSetter? updateProgressState;
    double? progress;

    try {
      downloadingDialogOpen = true;
      showMiauDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            updateProgressState = setDialogState;
            return AlertDialog(
              backgroundColor: blush,
              title: Text('Baixando atualização',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(value: progress, color: pink),
                  const SizedBox(height: 12),
                  Text(
                    progress == null
                        ? 'Conectando ao GitHub...'
                        : '${(progress! * 100).round()}%',
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            );
          },
        ),
      );

      // O mesmo mecanismo nativo do botão manual baixa o APK e inicia
      // o instalador do Android, sem encaminhar o usuário ao navegador.
      final release = await updater.checkForUpdate();
      if (release == null) {
        if (mounted && downloadingDialogOpen) {
          Navigator.of(context, rootNavigator: true).pop();
          downloadingDialogOpen = false;
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('A atualização não está mais disponível.')),
          );
        }
        return;
      }

      await updater.downloadAndInstall(
        release,
        onProgress: (received, total) {
          if (total > 0) {
            final newProgress = (received / total).clamp(0.0, 1.0).toDouble();
            updateProgressState?.call(() => progress = newProgress);
          }
        },
      );

      // downloadAndInstall termina quando o instalador do Android abre.
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
    } catch (error) {
      if (mounted && downloadingDialogOpen) {
        Navigator.of(context, rootNavigator: true).pop();
        downloadingDialogOpen = false;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível atualizar: $error')),
      );
    }
  }

  Future<void> _showLatestVersionDialog() async {
    if (!mounted) return;
    await showMiauDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        title: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: softPink, borderRadius: BorderRadius.circular(15)),
              child:
                  Icon(Icons.check_circle_rounded, color: deepPink, size: 25),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Text('Tudo atualizado!',
                    style: TextStyle(
                        color: ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 18))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CatFace(size: 82),
            const SizedBox(height: 12),
            Text(
              'Você já está usando a versão mais recente do Miau Remédios.',
              textAlign: TextAlign.center,
              style: TextStyle(color: ink, height: 1.4),
            ),
          ],
        ),
        actions: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Entendi'),
          ),
        ],
      ),
    );
  }

  Future<void> _checkForAppUpdates() async {
    // Fluxo manual: mantém o aviso de verificação e informa quando já está atualizada.
    try {
      final release = await AppUpdateService.check();
      if (!mounted) return;
      if (release == null) {
        await _showLatestVersionDialog();
        return;
      }
      await _showAvailableUpdateDialog(
        version: release['version']!,
        notes: release['notes'] ?? '',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Não foi possível verificar atualizações: $error')),
      );
    }
  }

  Future<void> _requestNotificationAccess() async {
    try {
      final androidPlugin = notifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final notificationsGranted =
          await androidPlugin?.requestNotificationsPermission();
      var exactGranted = await androidPlugin?.canScheduleExactNotifications();
      if (exactGranted != true) {
        await androidPlugin?.requestExactAlarmsPermission();
        exactGranted = await androidPlugin?.canScheduleExactNotifications();
      }

      var scheduledCount = 0;
      if (notificationsGranted == true && exactGranted == true) {
        try {
          final plan =
              await NotificationService.reconcile(store.items, store.history);
          scheduledCount = plan?.alarms
                  .where((alarm) =>
                      alarm.kind == AlarmKind.daily ||
                      alarm.kind == AlarmKind.occurrence)
                  .length ??
              0;
        } catch (_) {
          debugPrint('Falha na operação de lembrete.');
        }
      }
      if (!mounted) return;
      final allPermissions =
          notificationsGranted == true && exactGranted == true;
      showMiauDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: blush,
          title: Text(
              allPermissions ? 'Alarmes autorizados' : 'Falta uma autorização'),
          content: Text(
            allPermissions
                ? 'Permissões liberadas. $scheduledCount de ${store.totalDoseCount} horários foram programados. Teste cada modo de lembrete pelo botão de teste.'
                : 'Para os lembretes funcionarem pontualmente, habilite as duas permissões: notificações e “Alarmes e lembretes”. Se o Android abriu a tela especial, ative o acesso, volte ao Miau Remédios e toque novamente em “Ativar notificações e alarmes” para reprogramar os horários.',
            style: TextStyle(color: ink),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Fechar'))
          ],
        ),
      );
      await _refreshNotificationAccess();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Não foi possível configurar os alarmes: $error')),
      );
    }
  }

  Future<void> _openSettings() async {
    final controller = TextEditingController(text: store.profileName);
    await showMiauDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
                backgroundColor: blush,
                title: Text('Personalizar aplicativo'),
                content: SingleChildScrollView(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                  MiauAccountPanel(
                    readLocal: store.createBackupData,
                    restoreLocal: (data) => store.restoreBackupData(data,
                        requireAlarmSuccess: true),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    textCapitalization: TextCapitalization.words,
                    decoration:
                        const InputDecoration(labelText: 'Nome da pessoa'),
                  ),
                  const SizedBox(height: 18),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Aparência',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: ink))),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: store.themePreference,
                    decoration:
                        const InputDecoration(labelText: 'Tema do aplicativo'),
                    items: const [
                      DropdownMenuItem(
                          value: 'system',
                          child: Text('Automático (seguir celular)')),
                      DropdownMenuItem(value: 'light', child: Text('Claro')),
                      DropdownMenuItem(value: 'dark', child: Text('Escuro')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        store.setThemePreference(value);
                        setDialogState(() {});
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(dialogContext);
                          _checkForAppUpdates();
                        },
                        icon: const Icon(Icons.system_update_alt),
                        label: const Text('Verificar atualizações'),
                      )),
                  const SizedBox(height: 8),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: _requestNotificationAccess,
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: const Text('Ativar notificações e alarmes'),
                      )),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<ReminderMode>(
                    initialValue: store.defaultReminderMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Lembrete padrão para novos remédios'),
                    items: [
                      for (final mode in ReminderMode.values)
                        DropdownMenuItem(value: mode, child: Text(mode.label)),
                    ],
                    onChanged: (mode) async {
                      if (mode == null) return;
                      await store.setDefaultReminderMode(mode);
                      if (dialogContext.mounted) setDialogState(() {});
                    },
                  ),
                  const SizedBox(height: 6),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          try {
                            final mode = await showMiauDialog<ReminderMode>(
                              context: dialogContext,
                              builder: (testContext) => SimpleDialog(
                                title: const Text('Testar lembrete'),
                                children: [
                                  for (final mode in ReminderMode.values)
                                    SimpleDialogOption(
                                      onPressed: () =>
                                          Navigator.pop(testContext, mode),
                                      child: Text(mode.label),
                                    ),
                                ],
                              ),
                            );
                            if (mode == null || !dialogContext.mounted) return;
                            await NotificationService.showTestNotification(
                                mode: mode);
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Teste agendado para 10 segundos. Você pode bloquear a tela.')),
                              );
                            }
                          } catch (_) {
                            if (dialogContext.mounted) {
                              ScaffoldMessenger.of(dialogContext).showSnackBar(
                                const SnackBar(
                                    content:
                                        Text('Falha ao enviar notificação.')),
                              );
                            }
                          }
                        },
                        icon: const Icon(Icons.notification_important_outlined),
                        label: const Text('Testar sons e despertador'),
                      )),
                  const SizedBox(height: 12),
                ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text('Cancelar')),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: pink),
                    onPressed: () async {
                      if (controller.text.trim().isEmpty) return;
                      await store.setProfileName(controller.text);
                      if (dialogContext.mounted) Navigator.pop(dialogContext);
                    },
                    child: Text('Salvar'),
                  ),
                ],
              )),
    );
    controller.dispose();
  }

  Future<void> _addMedication() async {
    final result = await showMiauDialog<Medication>(
      context: context,
      builder: (_) => const MedicationDialog(),
    );
    if (result != null) {
      try {
        await store.add(result);
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(
                    'Medicamento salvo, mas o alarme não foi programado: $error')),
          );
        }
      }
    }
  }
}
