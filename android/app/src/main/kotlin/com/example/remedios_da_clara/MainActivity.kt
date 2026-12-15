package com.example.remedios_da_clara

import android.app.NotificationManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.view.WindowManager
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private var widgetChannel: MethodChannel? = null
        fun notifyDoseChanged() {
            widgetChannel?.invokeMethod("doseChanged", null)
        }
    }

    private val widgetChannelName = "miau_remedios/widget"
    private val channelName = "miau_remedios/notification_settings"
    private var alarmPlayer: MediaPlayer? = null
    private var testPlayback = false

    private fun stopAlarmUi() {
        alarmPlayer?.release()
        alarmPlayer = null
        testPlayback = false
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        } else {
            @Suppress("DEPRECATION")
            window.clearFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun dismissDisplayed(id: Int) {
        // Cancel only the displayed notification, not its repeating schedule.
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
    }


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AlarmReconcileReceiver.scheduleDailyTick(applicationContext)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannelName)
        widgetChannel?.setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                MedicationWidgetProvider.updateAllWidgets(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miau_remedios/alarm_ui")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start" -> {
                            stopAlarmUi()
                            val id = call.argument<Int>("id") ?: error("Missing notification id")
                            val sound = if (call.argument<String>("mode") == "both") "miau_alarme_com_miau" else "miau_alarme"
                            val resource = resources.getIdentifier(sound, "raw", packageName)
                            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
                            val player = MediaPlayer.create(this, resource, attrs, 0) ?: error("Alarm sound unavailable")
                            alarmPlayer = player
                            testPlayback = call.argument<Boolean>("test") == true
                            player.isLooping = true
                            player.start()
                            dismissDisplayed(id)
                            if (Build.VERSION.SDK_INT >= 27) {
                                setShowWhenLocked(true)
                                setTurnScreenOn(true)
                            } else {
                                @Suppress("DEPRECATION")
                                window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
                            }
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            result.success(null)
                        }
                        "stop" -> { stopAlarmUi(); result.success(null) }
                        "dismissDisplayed" -> { dismissDisplayed(call.arguments as Int); result.success(null) }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    stopAlarmUi()
                    result.error("ALARM_UI", error.message, null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "openNotificationSettings") {
                    try {
                        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        }
                        startActivity(intent)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("SETTINGS_ERROR", error.message, null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
    override fun onStop() {
        // A test must never leave an inaccessible looping sound.
        if (testPlayback) stopAlarmUi()
        super.onStop()
    }
    override fun onDestroy() {
        stopAlarmUi()
        widgetChannel = null
        super.onDestroy()
    }
}
