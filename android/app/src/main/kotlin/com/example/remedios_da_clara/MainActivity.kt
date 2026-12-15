package com.example.remedios_da_clara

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
    override fun onDestroy() {
        widgetChannel = null
        super.onDestroy()
    }
}
