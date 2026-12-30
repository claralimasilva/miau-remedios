package com.example.remedios_da_clara

import android.app.NotificationManager
import android.app.KeyguardManager
import android.graphics.Color
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import org.json.JSONObject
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
        fun notifyDoseChanged(): Boolean {
            val channel = widgetChannel ?: return false
            channel.invokeMethod("doseChanged", null)
            return true
        }
    }

    private var pendingOAuthCallback: String? = null
    private var oauthChannel: MethodChannel? = null

    private fun captureOAuthCallback(incoming: Intent?) {
        val uri = incoming?.data ?: return
        if (incoming.action == Intent.ACTION_VIEW &&
            uri.scheme == "https" &&
            uri.host == "miau-conta.vercel.app" &&
            uri.port == -1 && uri.userInfo == null &&
            uri.path == "/callback/miau-remedios" &&
            uri.fragment == null) {
            pendingOAuthCallback = uri.toString()
            incoming.data = null
            oauthChannel?.invokeMethod("callbackReady", null)
        }
    }

    private val widgetChannelName = "miau_remedios/widget"
    private val channelName = "miau_remedios/notification_settings"
    private var alarmPlayer: MediaPlayer? = null
    private var alarmChannel: MethodChannel? = null
    private var pendingAlarmId: Int? = null
    private var playingId: Int? = null
    private var playingTest = false
    private var activityVisible = false
    private var lockCover: LinearLayout? = null
    private var previousAccessibility: Int? = null
    private var previousFocusability: Int? = null
    private var coverAddedSecureFlag = false
    private var lockedSnoozeUnavailable = false
    private val handler = Handler(Looper.getMainLooper())

    private fun deviceLocked(): Boolean =
        (getSystemService(KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked

    // The plugin uses SELECT_NOTIFICATION for both full-screen and ordinary
    // notification taps. An exported Activity must not trust extras alone.
    private fun activeLoudNotification(id: Int, mode: String): Boolean {
        if (mode != "alarm" && mode != "both") return false
        if (Build.VERSION.SDK_INT < 23) return false
        val manager = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        return manager.activeNotifications.any { entry ->
            entry.id == id && entry.tag == null &&
                entry.notification.fullScreenIntent != null &&
                (Build.VERSION.SDK_INT < 26 ||
                    entry.notification.channelId == "medication_reminders_${mode}_v1")
        }
    }

    private fun loudIntentId(intent: Intent?): Int? {
        if (intent?.action != "SELECT_NOTIFICATION" ||
            !intent.hasExtra("notificationId")) return null
        return try {
            val id = intent.getIntExtra("notificationId", -1)
            val data = JSONObject(intent.getStringExtra("payload") ?: return null)
            val mode = data.optString("reminderMode")
            val kind = data.optString("kind")
            val valid = when (kind) {
                "test" -> id == 0 && !data.has("medicationId") &&
                    !data.has("scheduledTime") && !data.has("dateKey")
                "daily" -> id in 1..199999999
                "snooze" -> id in 200000000..399999999
                "occurrence" -> id in 400000000..899999999
                else -> false
            }
            if (!valid || (kind != "test" &&
                    (!data.has("medicationId") ||
                        !Regex("^(?:[01][0-9]|2[0-3]):[0-5][0-9]$")
                            .matches(data.optString("scheduledTime"))))) return null
            if (activeLoudNotification(id, mode)) id else null
        } catch (_: Exception) {
            null
        }
    }

    private fun setAlarmWindow(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(enabled)
            setTurnScreenOn(enabled)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (enabled) window.addFlags(flags) else window.clearFlags(flags)
        }
        if (enabled) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    private fun removeCover() {
        val cover = lockCover ?: return
        (cover.parent as? ViewGroup)?.removeView(cover)
        lockCover = null
        this@MainActivity.findViewById<ViewGroup>(android.R.id.content)?.let { content ->
            previousAccessibility?.let { content.importantForAccessibility = it }
            previousFocusability?.let { content.descendantFocusability = it }
        }
        previousAccessibility = null
        previousFocusability = null
        if (coverAddedSecureFlag) window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        coverAddedSecureFlag = false
    }

    private val refreshCover = object : Runnable {
        override fun run() {
            if (!deviceLocked()) {
                // Do not keep showWhenLocked enabled once the user unlocks.
                setAlarmWindow(false)
                removeCover()
            } else if (lockCover != null) {
                handler.postDelayed(this, 250)
            }
        }
    }

    // Keep Flutter (including dialogs, home and loading frames) covered for
    // the entire locked session. Only generic alarm controls are visible.
    private fun renderCover(ready: Boolean) {
        if (!deviceLocked()) {
            removeCover()
            return
        }
        val root = window.decorView as ViewGroup
        val cover = lockCover ?: LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(32, 32, 32, 32)
            setBackgroundColor(Color.rgb(255, 243, 247))
            isClickable = true
            isFocusable = true
            // Prevent keyboard navigation and accessibility services from
            // reading the Flutter surface behind the generic lock screen.
            this@MainActivity.findViewById<ViewGroup>(android.R.id.content)?.let { content ->
                previousAccessibility = content.importantForAccessibility
                previousFocusability = content.descendantFocusability
                content.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
                content.descendantFocusability = ViewGroup.FOCUS_BLOCK_DESCENDANTS
            }
            coverAddedSecureFlag =
                (window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE) == 0
            if (coverAddedSecureFlag) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            root.addView(this, ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
            lockCover = this
            requestFocus()
        }
        cover.bringToFront()
        cover.removeAllViews()
        cover.addView(TextView(this).apply {
            text = if (ready) "Miau Remédios · Despertador" else "Miau Remédios"
            textSize = 24f
            gravity = Gravity.CENTER
            setTextColor(Color.rgb(76, 35, 55))
        })
        if (ready) {
            fun addControl(label: String, minutes: Int?) {
                cover.addView(Button(this).apply {
                    text = label
                    setOnClickListener {
                        alarmChannel?.invokeMethod("lockedAction", minutes)
                    }
                })
            }
            addControl("Desligar alarme", null)
            if (!playingTest && !lockedSnoozeUnavailable) {
                for (minutes in listOf(5, 10, 15)) {
                    addControl("Adiar $minutes min", minutes)
                }
            }
            cover.addView(TextView(this).apply {
                text = "Desligar não registra a tomada."
                gravity = Gravity.CENTER
                setTextColor(Color.rgb(76, 35, 55))
            })
        }
        handler.removeCallbacks(refreshCover)
        handler.post(refreshCover)
    }

    private val pendingTimeout = Runnable {
        if (playingId == null && pendingAlarmId != null) {
            pendingAlarmId = null
            if (lockCover != null) renderCover(false)
            setAlarmWindow(false)
        }
    }

    private fun prepareLockedLaunch(intent: Intent?) {
        val id = loudIntentId(intent) ?: return
        if (playingId != null || !deviceLocked()) return // No lock flags for normal taps.
        pendingAlarmId = id
        renderCover(false)
        setAlarmWindow(true)
        handler.removeCallbacks(pendingTimeout)
        handler.postDelayed(pendingTimeout, 15000)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Before the first Flutter frame is drawn.
        prepareLockedLaunch(intent)
    }

    override fun onNewIntent(intent: Intent) {
        captureOAuthCallback(intent)
        prepareLockedLaunch(intent)
        super.onNewIntent(intent)
    }

    override fun onStart() {
        super.onStart()
        activityVisible = true
        if (!deviceLocked() && lockCover != null) {
            setAlarmWindow(false)
            removeCover()
        }
    }

    private fun stopAlarmUi() {
        alarmPlayer?.release()
        alarmPlayer = null
        playingId = null
        pendingAlarmId = null
        playingTest = false
        lockedSnoozeUnavailable = false
        handler.removeCallbacks(pendingTimeout)
        // Cover the app BEFORE removing the lock-screen window flags.
        if (lockCover != null) renderCover(false)
        setAlarmWindow(false)
    }

    private fun dismissDisplayed(id: Int) {
        // Cancel only the displayed notification, not its repeating schedule.
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).cancel(id)
    }


    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miau_remedios/adhoc_storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "commit") {
                    result.notImplemented()
                } else {
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
                        val medicationKey = "flutter.medications_v1"
                        val historyKey = "flutter.dose_history_v1"
                        val oldMedications = prefs.getString(medicationKey, null)
                        val oldHistory = prefs.getString(historyKey, null)
                        val medications = call.argument<String>("medications") ?: error("Missing medications")
                        val history = call.argument<String>("history") ?: error("Missing history")
                        if (oldMedications != call.argument<String>("expectedMedications") ||
                            oldHistory != call.argument<String>("expectedHistory")) {
                            result.success(false)
                        } else {
                            // Validate both before changing either. The widget uses the same
                            // preferences on the main thread, so this check and the editor
                            // transaction cannot interleave with a widget action.
                            org.json.JSONArray(medications)
                            org.json.JSONArray(history)
                            val committed = prefs.edit()
                                .putString(medicationKey, medications)
                                .putString(historyKey, history)
                                .commit()
                            if (!committed) {
                                // SharedPreferences can update its in-memory map even when
                                // disk commit fails. Restore the exact prior values together.
                                val rollback = prefs.edit()
                                if (oldMedications == null) rollback.remove(medicationKey)
                                else rollback.putString(medicationKey, oldMedications)
                                if (oldHistory == null) rollback.remove(historyKey)
                                else rollback.putString(historyKey, oldHistory)
                                rollback.commit()
                            }
                            result.success(committed)
                        }
                    } catch (error: Exception) {
                        result.error("ADHOC_STORAGE", "Não foi possível confirmar a gravação.", null)
                    }
                }
            }
        oauthChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miau_remedios/oauth")
        oauthChannel?.setMethodCallHandler { call, result ->
            if (call.method == "consumeCallback") {
                result.success(pendingOAuthCallback)
                pendingOAuthCallback = null
            } else {
                result.notImplemented()
            }
        }
        captureOAuthCallback(intent)
        AlarmReconcileReceiver.scheduleDailyTick(applicationContext)
        configureUpdateChannel(this, flutterEngine)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, widgetChannelName)
        widgetChannel?.setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                MedicationWidgetProvider.updateAllWidgets(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        alarmChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "miau_remedios/alarm_ui")
        alarmChannel?.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "start" -> {
                            val id = call.argument<Int>("id") ?: error("Missing notification id")
                            val mode = call.argument<String>("mode") ?: error("Missing mode")
                            check(activityVisible && (mode == "alarm" || mode == "both"))
                            val allowLock = activeLoudNotification(id, mode)
                            check(!deviceLocked() || allowLock)
                            alarmPlayer?.release()
                            alarmPlayer = null
                            val sound = if (mode == "both") "miau_alarme_com_miau" else "miau_alarme"
                            val resource = resources.getIdentifier(sound, "raw", packageName)
                            val attrs = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
                            val player = MediaPlayer.create(this, resource, attrs, 0) ?: error("Alarm sound unavailable")
                            alarmPlayer = player
                            player.isLooping = true
                            player.start()
                            playingId = id
                            lockedSnoozeUnavailable = false
                            playingTest = call.argument<Boolean>("test") == true
                            pendingAlarmId = null
                            handler.removeCallbacks(pendingTimeout)
                            if (allowLock && deviceLocked()) {
                                renderCover(true)
                                setAlarmWindow(true)
                            } else {
                                setAlarmWindow(false)
                            }
                            dismissDisplayed(id)
                            result.success(null)
                        }
                        "stop" -> { stopAlarmUi(); result.success(null) }
                        "lockedError" -> {
                            if (lockCover != null && playingId != null) {
                                lockedSnoozeUnavailable =
                                    call.argument<Boolean>("unavailable") == true
                                renderCover(true)
                                lockCover?.addView(TextView(this).apply {
                                    text = call.argument<String>("message") ?: "Não foi possível adiar."
                                    gravity = Gravity.CENTER
                                    setTextColor(Color.rgb(76, 35, 55))
                                })
                            }
                            result.success(null)
                        }
                        "rejectLaunch" -> {
                            if (playingId == null && pendingAlarmId == (call.arguments as? Int)) {
                                stopAlarmUi()
                            }
                            result.success(null)
                        }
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
        // A loop is only allowed while its stop control is visible.
        activityVisible = false
        stopAlarmUi()
        super.onStop()
    }
    override fun onDestroy() {
        stopAlarmUi()
        handler.removeCallbacksAndMessages(null)
        removeCover()
        alarmChannel = null
        widgetChannel = null
        super.onDestroy()
    }
}
