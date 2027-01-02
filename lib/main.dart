import 'dart:convert';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'miau_account_panel.dart';
import 'screens/welcome_page.dart';
import 'miau_oauth_return.dart';
import 'health_weekly_sync.dart';
import 'health_snapshot.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;
import 'notifications/alarm_planner.dart';
import 'notifications/android_daily_alarm.dart';
import 'notifications/notification_work_queue.dart';
import 'medication_schedule.dart';
import 'travel_medication_plan.dart';
import 'screens/travel_medication_page.dart';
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
import 'app_update_service.dart';
import 'catalog/medication_catalog.dart';
import 'pens/line_chart.dart';
import 'pens/pen_catalog.dart';
import 'pens/pen_models.dart';
import 'pens/pen_report.dart';
import 'pens/pen_store.dart';
import 'pens/pk_estimate.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models/medication_form_kind.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'reminder_preferences.dart';

part 'notifications/notification_service.dart';
part 'screens/alarm_screen.dart';
part 'models/medication.dart';
part 'store/medication_store.dart';
part 'reports/history_export.dart';
part 'screens/medication_dialog.dart';
part 'screens/ad_hoc_dose_dialog.dart';
part 'screens/schedule_editor.dart';
part 'screens/pens_page.dart';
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
    _darkPalette ? const Color(0xFFBDAAB5) : const Color(0xFF765C69);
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
  MiauOAuthReturn.initialize();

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

class MiauMedicationNavigationBar extends StatelessWidget {
  const MiauMedicationNavigationBar({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) => NavigationBar(
        selectedIndex: selectedIndex,
        backgroundColor: surfaceColor,
        indicatorColor: softPink,
        onDestinationSelected: onDestinationSelected,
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
      );
}

Future<void> openMedicationAddMenu(
  BuildContext context, {
  required PenStore diary,
  required Future<void> Function() addMedication,
}) async {
  final choice = await showMiauDialog<bool>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('O que deseja adicionar?'),
      children: [
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Medicamento'),
        ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Caneta'),
        ),
      ],
    ),
  );
  if (choice == null || !context.mounted) return;
  if (choice) {
    await openPensPage(context, diary, openCatalog: true);
  } else {
    await addMedication();
  }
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
  final Set<String> _busyDoseKeys = {};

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
    if (state != AppLifecycleState.resumed) return;
    MiauOAuthReturn.consume();
    if (!store.isLoaded) return;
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
          release: release,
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
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => MiauWelcomePage(
          mascot: CatFace(size: 100),
          onFinished: store.setProfileName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        // Build only the active tab: reports can traverse months of doses.
        final page = switch (tab) {
          0 => _home(),
          1 => MedicationList(onAdd: _chooseMedicationKind),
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
          bottomNavigationBar: MiauMedicationNavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (value) => setState(() => tab = value),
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
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Não foi possível abrir as configurações de notificação. Abra Ajustes > Aplicativos > Miau Remédios > Notificações manualmente.',
                            ),
                          ),
                        );
                      }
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
    final skippedToday = scheduleEntries
        .where((entry) =>
            historyIndex
                .recordFor(entry.medication.id, dayKey, entry.time,
                    occurrenceUtc: entry.occurrenceUtc)
                ?.status ==
            'skipped')
        .length;
    final missedToday = scheduleEntries
        .where((entry) =>
            historyIndex
                .recordFor(entry.medication.id, dayKey, entry.time,
                    occurrenceUtc: entry.occurrenceUtc)
                ?.status ==
            'missed')
        .length;
    final totalToday = scheduleEntries.length;
    final next = scheduleEntries
        .where((entry) =>
            historyIndex.recordFor(entry.medication.id, dayKey, entry.time,
                occurrenceUtc: entry.occurrenceUtc) ==
            null)
        .firstOrNull;
    final statusParts = <String>[
      if (skippedToday > 0) '$skippedToday pulada(s)',
      if (missedToday > 0) '$missedToday esquecida(s)',
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            GestureDetector(
              onTap: _showAbout,
              child: Semantics(
                button: true,
                label: 'Sobre o Miau Remédios',
                child: CatFace(size: 52),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Oi, ${store.profileName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: ink,
                    ),
                  ),
                  Text(
                    '${today[0].toUpperCase()}${today.substring(1)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ajustes do aplicativo',
              onPressed: _openSettings,
              icon: Icon(Icons.settings_outlined, color: pink),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ActionChip(
              avatar:
                  Icon(Icons.monetization_on_outlined, color: pink, size: 18),
              backgroundColor: surfaceColor,
              side: BorderSide(color: alertBorder),
              label: Text(
                '${store.coins} moedas · Loja',
                style: TextStyle(color: pink, fontWeight: FontWeight.w700),
              ),
              onPressed: _openCoinShop,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (next != null)
          _nextCard(next.medication, next.time,
              occurrenceUtc: next.occurrenceUtc)
        else
          _emptyNext(store.nextOccurrence(DateTime.now()),
              hasTodaySchedule: totalToday > 0),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
              color: surfaceColor, borderRadius: BorderRadius.circular(22)),
          child: totalToday == 0
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nenhuma dose prevista para hoje',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Dias sem doses programadas permanecem neutros.',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$takenToday de $totalToday doses tomadas hoje',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (statusParts.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          statusParts.join(' · '),
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                      ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: LinearProgressIndicator(
                        minHeight: 10,
                        value: (takenToday / totalToday).clamp(0.0, 1.0),
                        backgroundColor: progressTrack,
                        color: pink,
                      ),
                    ),
                  ],
                ),
        ),
        if (store.lowStockItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          _stockAlertCard(store.lowStockItems),
        ],
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Flexible(
            child: Text('Doses de hoje',
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w800, color: ink)),
          ),
          TextButton(
              onPressed: () => setState(() => tab = 1),
              child: const Text('Ver todas')),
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
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: alertSurface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: alertBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.shopping_bag_outlined, color: deepPink),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Atenção ao estoque',
                  style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  )),
            ),
          ]),
          const SizedBox(height: 6),
          ...lowStock.map((m) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(m.name, style: TextStyle(color: ink)),
                    Text(
                      m.stockRemaining == 0
                          ? 'Acabou'
                          : 'Restam ${m.stockLabel}',
                      style: TextStyle(
                          color: deepPink, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              )),
          const SizedBox(height: 4),
          Text('Considere comprar mais antes de acabar.',
              style: TextStyle(color: muted, fontSize: 12)),
        ]),
      );

  Widget _nextCard(Medication m, String scheduledTime, {int? occurrenceUtc}) {
    final dayKey = doseDateKey(DateTime.now());
    final busy = _busyDoseKeys.contains(
      doseIdentity(m.id, dayKey, scheduledTime, occurrenceUtc),
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration:
          BoxDecoration(color: pink, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            const Text('Próxima dose',
                style: TextStyle(
                  color: Color(0xFFFFE5EF),
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                )),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                scheduledTime,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          scheduledTime,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 40,
            fontWeight: FontWeight.w800,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          m.name,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 23,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          m.amount,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        if (m.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child:
                Text(m.note, style: const TextStyle(color: Color(0xFFFFE5EF))),
          ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: surfaceColor,
              foregroundColor: pink,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            ),
            onPressed: busy
                ? null
                : () => _recordDoseNow(
                      m,
                      scheduledTime,
                      occurrenceUtc: occurrenceUtc,
                    ),
            icon: busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              busy ? 'Registrando...' : 'Tomei agora',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: busy
                ? null
                : () => _recordDoseOtherTime(
                      m,
                      scheduledTime,
                      occurrenceUtc: occurrenceUtc,
                    ),
            icon: const Icon(Icons.schedule, size: 18),
            label: const Text('Registrar outro horário'),
          ),
        ),
      ]),
    );
  }

  Widget _emptyNext(
    ({Medication medication, DateTime day, String time})? upcoming, {
    required bool hasTodaySchedule,
  }) =>
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: hasTodaySchedule ? pink : surfaceColor,
          borderRadius: BorderRadius.circular(26),
          border: hasTodaySchedule ? null : Border.all(color: alertBorder),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            hasTodaySchedule ? 'Doses de hoje concluídas' : 'Sem doses hoje',
            style: TextStyle(
              color: hasTodaySchedule ? Colors.white : ink,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            upcoming == null
                ? 'Nenhuma próxima dose programada no momento.'
                : 'Próxima dose: ${upcoming.medication.name}, '
                    '${DateFormat("EEE, d/MM", 'pt_BR').format(upcoming.day)} às ${upcoming.time}.',
            style: TextStyle(color: hasTodaySchedule ? Colors.white : muted),
          ),
        ]),
      );

  Widget _doseStatusBadge({
    required IconData icon,
    required String label,
    required Color background,
    required Color foreground,
    Color? border,
  }) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
          border: border == null ? null : Border.all(color: border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: foreground),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );

  Widget _doseTile(Medication m, String scheduledTime,
      {int? occurrenceUtc, required DoseRecord? record}) {
    final dayKey = doseDateKey(DateTime.now());
    final doseKey = doseIdentity(m.id, dayKey, scheduledTime, occurrenceUtc);
    final busy = _busyDoseKeys.contains(doseKey);
    final status = record?.status;
    final isTaken = status == 'taken';
    final isSkipped = status == 'skipped';
    final isMissed = status == 'missed';
    final takenBg =
        _darkPalette ? const Color(0xFF213A2B) : const Color(0xFFE7F6EC);
    final takenFg =
        _darkPalette ? const Color(0xFF9BE0B2) : const Color(0xFF1E6A3A);
    final skippedBg =
        _darkPalette ? const Color(0xFF3E3221) : const Color(0xFFFFF4E0);
    final skippedFg =
        _darkPalette ? const Color(0xFFF3C677) : const Color(0xFF8A5600);
    final missedBg =
        _darkPalette ? const Color(0xFF442724) : const Color(0xFFFFEAE6);
    final missedFg =
        _darkPalette ? const Color(0xFFFFAFA6) : const Color(0xFFA62B1F);
    final errorColor = Theme.of(context).colorScheme.error;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isTaken
              ? takenFg.withValues(alpha: 0.35)
              : isSkipped
                  ? skippedFg.withValues(alpha: 0.4)
                  : isMissed
                      ? missedFg.withValues(alpha: 0.45)
                      : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isTaken
                      ? takenBg
                      : isSkipped
                          ? skippedBg
                          : isMissed
                              ? missedBg
                              : blush,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isTaken
                      ? Icons.check_circle_outline
                      : isSkipped
                          ? Icons.fast_forward_rounded
                          : isMissed
                              ? Icons.error_outline_rounded
                              : Icons.medication_outlined,
                  color: isTaken
                      ? takenFg
                      : isSkipped
                          ? skippedFg
                          : isMissed
                              ? missedFg
                              : pink,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.name,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    Text(
                      '${m.amount} · previsto $scheduledTime',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    if (isTaken && record?.takenAt != null)
                      Text(
                        'Tomado às ${DateFormat('HH:mm').format(record!.takenAt!)}',
                        style: TextStyle(
                          color: takenFg,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    if (occurrenceUtc != null &&
                        m
                                .slotsOn(DateTime.now())
                                .where((slot) => slot.time == scheduledTime)
                                .length >
                            1)
                      Text(
                        '${DateTime.fromMillisecondsSinceEpoch(occurrenceUtc, isUtc: true).toIso8601String().substring(11, 16)} UTC',
                        style: TextStyle(color: muted, fontSize: 11),
                      ),
                    if (m.needsRestock)
                      Text(
                        'Estoque baixo: ${m.stockLabel}',
                        style: TextStyle(
                          color: deepPink,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                enabled: !busy,
                tooltip: 'Mais opções para ${m.name} às $scheduledTime',
                icon: Icon(Icons.more_horiz, color: muted),
                onSelected: (value) async {
                  if (value == 'undo' && record != null) {
                    await _confirmUndoDose(record, doseKey);
                  } else if (value == 'edit_time' && record != null) {
                    await _editDoseTime(record);
                  } else if (value == 'other_time') {
                    await _recordDoseOtherTime(m, scheduledTime,
                        occurrenceUtc: occurrenceUtc);
                  } else if (value == 'skipped' || value == 'missed') {
                    await _setDoseStatusWithFeedback(
                      m,
                      scheduledTime,
                      dayKey,
                      value,
                      occurrenceUtc: occurrenceUtc,
                    );
                  } else {
                    await _snoozeDoseWithFeedback(
                      m,
                      scheduledTime,
                      dayKey,
                      int.parse(value),
                      occurrenceUtc: occurrenceUtc,
                    );
                  }
                },
                itemBuilder: (_) => isTaken
                    ? [
                        const PopupMenuItem(
                          value: 'edit_time',
                          child: Text('Corrigir horário da tomada'),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'undo',
                          child: Row(
                            children: [
                              Icon(Icons.undo_rounded, color: errorColor),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'Desfazer tomada',
                                  style: TextStyle(
                                    color: errorColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]
                    : const [
                        PopupMenuItem(
                          value: 'other_time',
                          child: Text('Registrar outro horário'),
                        ),
                        PopupMenuItem(
                          value: 'skipped',
                          child: Text('Marcar como pulada'),
                        ),
                        PopupMenuItem(
                          value: 'missed',
                          child: Text('Marcar como esquecida'),
                        ),
                        PopupMenuDivider(),
                        PopupMenuItem(
                            value: '5', child: Text('Adiar 5 minutos')),
                        PopupMenuItem(
                            value: '10', child: Text('Adiar 10 minutos')),
                        PopupMenuItem(
                            value: '15', child: Text('Adiar 15 minutos')),
                        PopupMenuItem(
                            value: '30', child: Text('Adiar 30 minutos')),
                      ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(left: 56, right: 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (isTaken)
                  _doseStatusBadge(
                    icon: Icons.check_circle,
                    label: 'Tomado',
                    background: takenBg,
                    foreground: takenFg,
                    border: takenFg.withValues(alpha: 0.3),
                  )
                else ...[
                  if (isSkipped)
                    _doseStatusBadge(
                      icon: Icons.fast_forward_rounded,
                      label: 'Pulada',
                      background: skippedBg,
                      foreground: skippedFg,
                      border: skippedFg.withValues(alpha: 0.3),
                    )
                  else if (isMissed)
                    _doseStatusBadge(
                      icon: Icons.error_outline_rounded,
                      label: 'Esquecida',
                      background: missedBg,
                      foreground: missedFg,
                      border: missedFg.withValues(alpha: 0.3),
                    ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: pink,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: busy
                        ? null
                        : () => _recordDoseNow(
                              m,
                              scheduledTime,
                              occurrenceUtc: occurrenceUtc,
                            ),
                    child: Text(busy ? 'Registrando...' : 'Tomei agora'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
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
              title: const Text('Data'),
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
              title: const Text('Horário'),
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
                      style: const TextStyle(color: Colors.red, fontSize: 12))),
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

  Future<void> _recordDoseWithFeedback(
    Medication medication,
    String scheduledTime,
    DateTime takenAt, {
    int? occurrenceUtc,
    String? scheduledDateKey,
  }) async {
    final dayKey = scheduledDateKey ?? doseDateKey(DateTime.now());
    final doseKey =
        doseIdentity(medication.id, dayKey, scheduledTime, occurrenceUtc);
    if (_busyDoseKeys.contains(doseKey)) return;
    setState(() => _busyDoseKeys.add(doseKey));
    try {
      final recorded = await store.recordDose(
        medication,
        takenAt,
        scheduledTime: scheduledTime,
        scheduledDateKey: dayKey,
        occurrenceUtc: occurrenceUtc,
      );
      if (!mounted) return;
      if (!recorded) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Esta dose deste horário já foi registrada nesta data.'),
          ),
        );
        return;
      }
      final takenLabel = DateFormat('HH:mm').format(takenAt);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Tomada de ${medication.name} registrada às $takenLabel (prevista $scheduledTime).',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível salvar a tomada. Nenhum registro foi confirmado; tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyDoseKeys.remove(doseKey));
    }
  }

  Future<void> _recordDoseNow(Medication medication, String scheduledTime,
          {int? occurrenceUtc}) =>
      _recordDoseWithFeedback(
        medication,
        scheduledTime,
        DateTime.now(),
        occurrenceUtc: occurrenceUtc,
      );

  Future<void> _recordDoseOtherTime(Medication medication, String scheduledTime,
      {int? occurrenceUtc}) async {
    final takenAt = await _chooseTakenDateTime();
    if (takenAt == null || !mounted) return;
    await _recordDoseWithFeedback(
      medication,
      scheduledTime,
      takenAt,
      occurrenceUtc: occurrenceUtc,
    );
  }

  Future<void> _confirmUndoDose(DoseRecord record, String doseKey) async {
    if (_busyDoseKeys.contains(doseKey)) return;
    final errorColor = Theme.of(context).colorScheme.error;
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text(
          'Desfazer tomada?',
          style: TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'O registro de ${record.medicationName} (previsto para ${record.scheduledTime}) será removido do histórico.',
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
            child: const Text('Desfazer tomada'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyDoseKeys.add(doseKey));
    try {
      await store.removeDoseRecord(record);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Tomada de ${record.medicationName} desfeita.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível desfazer a tomada. O registro foi mantido.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyDoseKeys.remove(doseKey));
    }
  }

  Future<void> _setDoseStatusWithFeedback(
    Medication medication,
    String scheduledTime,
    String dateKey,
    String status, {
    int? occurrenceUtc,
  }) async {
    final doseKey =
        doseIdentity(medication.id, dateKey, scheduledTime, occurrenceUtc);
    if (_busyDoseKeys.contains(doseKey)) return;
    setState(() => _busyDoseKeys.add(doseKey));
    try {
      final saved = await store.setDoseStatus(
        medication,
        scheduledTime,
        dateKey,
        status,
        occurrenceUtc: occurrenceUtc,
      );
      if (!mounted || saved) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Esta dose já foi marcada como tomada.'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível atualizar o estado da dose. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyDoseKeys.remove(doseKey));
    }
  }

  Future<void> _snoozeDoseWithFeedback(
    Medication medication,
    String scheduledTime,
    String dateKey,
    int minutes, {
    int? occurrenceUtc,
  }) async {
    final doseKey =
        doseIdentity(medication.id, dateKey, scheduledTime, occurrenceUtc);
    if (_busyDoseKeys.contains(doseKey)) return;
    setState(() => _busyDoseKeys.add(doseKey));
    try {
      await store.snoozeDose(
        medication,
        scheduledTime,
        dateKey,
        minutes,
        occurrenceUtc: occurrenceUtc,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lembrete adiado por $minutes minutos.')),
        );
      }
    } on SnoozeFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('Não foi possível adiar o lembrete. Tente novamente.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyDoseKeys.remove(doseKey));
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
    try {
      final recorded = await store.recordDose(medication, takenAt,
          scheduledTime: selectedSlot?.time,
          occurrenceUtc: selectedSlot?.occurrenceUtc,
          scheduledDateKey:
              historicalAsNeeded ? null : doseDateKey(scheduledDay));
      if (!recorded && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Esta dose deste horário já foi registrada nesta data.')),
        );
      } else if (mounted) {
        setState(() => _historyDate = scheduledDay);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Não foi possível salvar o registro. Nenhum dado foi confirmado; tente novamente.')),
        );
      }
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

  Future<void> _confirmDeleteAdHocDose(DoseRecord record) async {
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: blush,
        title: Text('Excluir dose avulsa?',
            style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
        content: Text(
          record.stockConsumed > 0
              ? 'Deseja excluir o registro avulso de ${record.medicationName}? A quantidade descontada do estoque será devolvida.'
              : 'Deseja excluir o registro avulso de ${record.medicationName} do histórico?',
          style: TextStyle(color: muted),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: pink),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Excluir')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await store.removeDoseRecord(record);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Não foi possível excluir a dose avulsa.')),
          );
        }
      }
    }
  }

  Widget _historyRecordTile(DoseRecord record) {
    final isAdHoc = record.isAdHoc;
    final actual = isAdHoc
        ? (record.takenAt == null
            ? 'Dose avulsa'
            : 'Tomada às ${DateFormat('HH:mm').format(record.takenAt!)}')
        : record.status == 'skipped'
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
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: softPink, shape: BoxShape.circle),
            child: Icon(
              isAdHoc ? Icons.post_add_outlined : Icons.medication_outlined,
              color: deepPink,
            )),
        const SizedBox(width: 12),
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(record.medicationName,
                  style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
              if (isAdHoc)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: softPink,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Avulsa',
                    style: TextStyle(
                      color: deepPink,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          Text(record.amount, style: TextStyle(color: muted, fontSize: 12)),
          Text(
            isAdHoc
                ? actual
                : '$actual · Horário previsto ${record.scheduledTime}',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          if (isAdHoc && (record.reason?.trim().isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Motivo: ${record.reason!.trim()}',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
          if (isAdHoc && (record.note?.trim().isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Obs.: ${record.note!.trim()}',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
        ])),
        if (isAdHoc)
          Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              tooltip: 'Corrigir dose avulsa',
              onPressed: () => openAdHocDoseDialog(context, record: record),
              icon: Icon(Icons.edit_outlined, color: pink),
            ),
            IconButton(
              tooltip: 'Excluir dose avulsa',
              onPressed: () => _confirmDeleteAdHocDose(record),
              icon: Icon(Icons.delete_outline, color: muted),
            ),
          ])
        else if (record.status == 'taken')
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
    final punctualityRecords = takenRecords
        .where((record) => !record.isAdHoc && record.takenAt != null)
        .toList();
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
    final dayAdHocCount = dayRecords.where((record) => record.isAdHoc).length;
    final dayTakenCount = dayRecords
        .where((record) => !record.isAdHoc && record.status == 'taken')
        .length;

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
                  '$dayTakenCount tomada(s) · ${dayRecords.where((record) => record.status == 'skipped').length} pulada(s) · ${dayRecords.where((record) => record.status == 'missed').length} esquecida(s)${dayAdHocCount > 0 ? ' · $dayAdHocCount avulsa(s)' : ''}',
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
                totalDue == 0 ? '—' : '${(adherence * 100).round()}%',
                totalDue == 0 ? 'Sem doses previstas' : 'Adesão estimada',
              ),
            ),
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
                              : () => _reviewTimeSuggestion(suggestion),
                          icon: const Icon(Icons.edit_calendar_outlined,
                              size: 18),
                          label: Text(
                            suggestion.conflictsWithExistingTime
                                ? 'Horário já cadastrado'
                                : 'Revisar alteração (${suggestion.averageTakenTime})',
                          ),
                        ),
                      ),
                    ]),
              );
            }),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'Ajustar o alarme não altera a dose nem a prescrição. Toda alteração exige sua revisão e confirmação.',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(_reportDays == 7 ? 'Atividade por dia' : 'Atividade por semana',
              style: TextStyle(
                  color: ink, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _reportLegend(pink, 'Tomadas'),
              _reportLegend(Colors.orange.shade400, 'Puladas'),
              _reportLegend(Colors.deepOrange, 'Esquecidas'),
              _reportLegend(Colors.blueGrey, 'Sem registro'),
            ],
          ),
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
    final bytes = buildHistoryCsv(store.history);
    await SharePlus.instance.share(ShareParams(
      files: [
        XFile.fromData(bytes,
            mimeType: 'text/csv', name: 'miau-remedios-historico.csv')
      ],
      text: 'Histórico do Miau Remédios',
    ));
  }

  Future<void> _exportHistoryPdf() async {
    final bytes = await buildHistoryPdf(
      history: List.of(store.history),
      medications: List.of(store.items),
      now: DateTime.now(),
      reportDays: _reportDays,
    );
    await Printing.sharePdf(
      bytes: bytes,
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
    required Map<String, String> release,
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
      await _downloadAndInstallUpdate(release);
    }
  }

  Future<void> _downloadAndInstallUpdate(Map<String, String> release) async {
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
                        ? 'Preparando o download...'
                        : '${(progress! * 100).round()}%',
                    style: TextStyle(color: muted),
                  ),
                ],
              ),
            );
          },
        ),
      );

      await AppUpdateService.downloadAndInstall(
        release,
        onProgress: (value) {
          if (mounted && downloadingDialogOpen) {
            updateProgressState?.call(() => progress = value);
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
        release: release,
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

  Future<void> _reviewTimeSuggestion(DoseTimeSuggestion suggestion) async {
    final medication = suggestion.medication;
    final proposedTimes = _normalizeMedicationTimes(
      medication.times
          .map((time) => time == suggestion.scheduledTime
              ? suggestion.averageTakenTime
              : time)
          .toList(),
    );
    final confirmed = await showMiauDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: blush,
        title: Text(
          'Revisar alteração de horário',
          style: TextStyle(color: ink, fontWeight: FontWeight.w800),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                medication.name,
                style: TextStyle(
                  color: ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                'Dose atual: ${medication.amount} (não será alterada)',
                style: TextStyle(color: muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: alertBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Horário sugerido: de ${suggestion.scheduledTime} para ${suggestion.averageTakenTime}',
                      style: TextStyle(
                        color: deepPink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Programação atual: ${medication.times.join(', ')}',
                      style: TextStyle(color: muted, fontSize: 13),
                    ),
                    Text(
                      'Nova programação: ${proposedTimes.join(', ')}',
                      style: TextStyle(
                        color: ink,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Baseado na média de ${suggestion.sampleCount} tomadas registradas. A mudança vale a partir de hoje; o histórico anterior e a prescrição permanecem intactos.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                'Confirme somente se o novo horário respeita a orientação do profissional de saúde.',
                style: TextStyle(color: ink, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: pink),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirmar novo horário'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final now = DateTime.now();
    final updated = medication.withSchedules(
      medication.schedules.withVersion(
        ScheduleVersion(
          effectiveFrom: DateTime(now.year, now.month, now.day),
          schedule: medication.schedule,
          times: proposedTimes,
        ),
      ),
    );
    try {
      await store.update(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Horário de ${medication.name} atualizado de ${suggestion.scheduledTime} para ${suggestion.averageTakenTime}.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Horário salvo, mas não foi possível atualizar o alarme: $error',
          ),
        ),
      );
    }
  }

  Widget _settingsCategoryHeader(String title) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            title,
            style: TextStyle(
              color: deepPink,
              fontWeight: FontWeight.w800,
              fontSize: 14,
            ),
          ),
        ),
      );

  Future<void> _openSettings() async {
    final controller = TextEditingController(text: store.profileName);
    var nameFeedback = '';
    var savingName = false;
    await showMiauDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final currentTrimmed = controller.text.trim();
          final nameDirty = currentTrimmed != store.profileName.trim();
          final canSaveName =
              !savingName && currentTrimmed.isNotEmpty && nameDirty;
          return AlertDialog(
            backgroundColor: blush,
            title: Text(
              'Ajustes',
              style: TextStyle(color: ink, fontWeight: FontWeight.w800),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Preferências de tema, lembrete padrão e ações de conta são aplicadas imediatamente.',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  _settingsCategoryHeader('Perfil'),
                  TextField(
                    controller: controller,
                    enabled: !savingName,
                    onChanged: (_) => setDialogState(() => nameFeedback = ''),
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nome da pessoa',
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonal(
                        onPressed: canSaveName
                            ? () async {
                                setDialogState(() {
                                  savingName = true;
                                  nameFeedback = '';
                                });
                                try {
                                  await store.setProfileName(currentTrimmed);
                                  if (dialogContext.mounted) {
                                    setDialogState(() {
                                      savingName = false;
                                      nameFeedback = 'Nome atualizado.';
                                    });
                                  }
                                } catch (_) {
                                  if (dialogContext.mounted) {
                                    setDialogState(() {
                                      savingName = false;
                                      nameFeedback =
                                          'Não foi possível salvar o nome.';
                                    });
                                  }
                                }
                              }
                            : null,
                        child: Text(savingName ? 'Salvando...' : 'Salvar nome'),
                      ),
                      if (nameFeedback.isNotEmpty)
                        Text(
                          nameFeedback,
                          style: TextStyle(color: muted, fontSize: 12),
                        ),
                    ],
                  ),
                  const Divider(height: 22),
                  _settingsCategoryHeader('Aparência'),
                  DropdownButtonFormField<String>(
                    initialValue: store.themePreference,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Tema do aplicativo'),
                    items: const [
                      DropdownMenuItem(
                          value: 'system',
                          child: Text('Automático (seguir celular)')),
                      DropdownMenuItem(value: 'light', child: Text('Claro')),
                      DropdownMenuItem(value: 'dark', child: Text('Escuro')),
                    ],
                    onChanged: (value) async {
                      if (value == null) return;
                      try {
                        await store.setThemePreference(value);
                        if (dialogContext.mounted) setDialogState(() {});
                      } catch (_) {
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text('Não foi possível alterar o tema.'),
                            ),
                          );
                        }
                      }
                    },
                  ),
                  const Divider(height: 22),
                  _settingsCategoryHeader('Lembretes e alarmes'),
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
                      try {
                        await store.setDefaultReminderMode(mode);
                        if (dialogContext.mounted) setDialogState(() {});
                      } catch (_) {
                        if (dialogContext.mounted) {
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'Não foi possível salvar o lembrete padrão.'),
                            ),
                          );
                        }
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _requestNotificationAccess,
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Ativar notificações e alarmes'),
                    ),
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
                                    'Teste agendado para 10 segundos. Você pode bloquear a tela.'),
                              ),
                            );
                          }
                        } catch (_) {
                          if (dialogContext.mounted) {
                            ScaffoldMessenger.of(dialogContext).showSnackBar(
                              const SnackBar(
                                content: Text('Falha ao enviar notificação.'),
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.notification_important_outlined),
                      label: const Text('Testar sons e despertador'),
                    ),
                  ),
                  const Divider(height: 22),
                  MiauAccountPanel(
                    readLocal: store.createBackupData,
                    restoreLocal: (data) => store.restoreBackupData(data,
                        requireAlarmSuccess: true),
                  ),
                  const Divider(height: 22),
                  _settingsCategoryHeader('Viagem'),
                  OutlinedButton(
                    onPressed: store.isLoaded
                        ? () {
                            Navigator.pop(dialogContext);
                            Navigator.of(context).push<void>(
                              MaterialPageRoute<void>(
                                builder: (_) => TravelMedicationPage(
                                  changes: store,
                                  readTreatments: () => [
                                    if (store.isLoaded)
                                      for (final medication in store.items)
                                        PackingTreatment(
                                          id: medication.id,
                                          name: medication.name,
                                          schedules: medication.schedules,
                                        ),
                                  ],
                                ),
                              ),
                            );
                          }
                        : null,
                    child: const Text('Medicamentos para viagem'),
                  ),
                  const Divider(height: 22),
                  _settingsCategoryHeader('Aplicativo'),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(dialogContext);
                        _checkForAppUpdates();
                      },
                      icon: const Icon(Icons.system_update_alt),
                      label: const Text('Verificar atualizações'),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: pink),
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Fechar'),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();
  }

  Future<void> _chooseMedicationKind() => openMedicationAddMenu(
        context,
        diary: penStore,
        addMedication: _addMedication,
      );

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
