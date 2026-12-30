package com.example.remedios_da_clara

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * Replans alarms while the app is closed: after a clock or time-zone change,
 * after boot or an app update, and once a day to extend the window of
 * one-shot alarms. The schedule itself is computed only in Dart
 * (`miauBackgroundReconcile`); this class just starts it headless.
 */
class AlarmReconcileReceiver : BroadcastReceiver() {
    companion object {
        const val ACTION_DAILY_TICK = "com.example.remedios_da_clara.RECONCILE_TICK"
        const val ACTION_WIDGET_DOSE_CHANGED = "com.example.remedios_da_clara.WIDGET_DOSE_CHANGED"
        private const val CHANNEL = "miau_remedios/background"
        private const val ENTRYPOINT = "miauBackgroundReconcile"
        private const val TICK_REQUEST_CODE = 73010
        private const val BROADCAST_TIMEOUT_MS = 9_000L
        private const val ENGINE_TIMEOUT_MS = 30_000L

        @Volatile
        private var running = false

        /** Inexact and battery friendly; one alarm out of Android's 500. */
        fun scheduleDailyTick(context: Context) {
            val manager = context.getSystemService(AlarmManager::class.java) ?: return
            val intent = Intent(context, AlarmReconcileReceiver::class.java)
                .setAction(ACTION_DAILY_TICK)
            val pending = PendingIntent.getBroadcast(
                context,
                TICK_REQUEST_CODE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            manager.setInexactRepeating(
                AlarmManager.RTC,
                System.currentTimeMillis() + AlarmManager.INTERVAL_HALF_DAY,
                AlarmManager.INTERVAL_DAY,
                pending,
            )
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            ACTION_DAILY_TICK,
            ACTION_WIDGET_DOSE_CHANGED -> Unit
            else -> return
        }
        val app = context.applicationContext
        if (intent.action != ACTION_WIDGET_DOSE_CHANGED) scheduleDailyTick(app)
        if (running) return
        running = true
        val broadcast = goAsync()
        val main = Handler(Looper.getMainLooper())
        main.post {
            var engine: FlutterEngine? = null
            var broadcastFinished = false
            var engineFinished = false
            fun finishBroadcast() {
                if (broadcastFinished) return
                broadcastFinished = true
                broadcast.finish()
            }
            fun finishEngine() {
                if (engineFinished) return
                engineFinished = true
                try {
                    engine?.destroy()
                } catch (_: Exception) {
                }
                running = false
                MedicationWidgetProvider.updateAllWidgets(app)
                finishBroadcast()
            }
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                loader.startInitialization(app)
                loader.ensureInitializationComplete(app, null)
                val created = FlutterEngine(app)
                engine = created
                DoseStorageChannel.register(app, created)
                MethodChannel(created.dartExecutor.binaryMessenger, CHANNEL)
                    .setMethodCallHandler { call, result ->
                        if (call.method == "done") {
                            result.success(null)
                            main.post { finishEngine() }
                        } else {
                            result.notImplemented()
                        }
                    }
                main.postDelayed({ finishBroadcast() }, BROADCAST_TIMEOUT_MS)
                main.postDelayed({ finishEngine() }, ENGINE_TIMEOUT_MS)
                created.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRYPOINT)
                )
            } catch (_: Exception) {
                finishEngine()
            }
        }
    }
}
