package com.example.remedios_da_clara

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class MedicationWidgetProvider : AppWidgetProvider() {
    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val ACTION_TAKE_DOSE = "com.example.remedios_da_clara.TAKE_DOSE"
        const val ACTION_REFRESH_WIDGET = "com.example.remedios_da_clara.REFRESH_WIDGET"
        private const val KEY_MEDICATIONS = "flutter.medications_v1"
        private const val KEY_HISTORY = "flutter.dose_history_v1"
        private const val KEY_THEME = "flutter.theme_preference_v1"
        private const val KEY_COINS = "flutter.miau_coins_v1"
        // Written by Flutter: the next days' doses, already computed from the
        // schedules, with the alarm IDs to cancel. Kotlin never computes them.
        private const val KEY_OCCURRENCES = "flutter.widget_occurrences_v1"

        /** Today's doses as computed by the app, or null if not written yet. */
        internal fun occurrencesOn(prefs: android.content.SharedPreferences, dateKey: String): List<JSONObject>? {
            val raw = prefs.getString(KEY_OCCURRENCES, null) ?: return null
            return try {
                val snapshot = JSONObject(raw)
                val zone = snapshot.optString("zone")
                if (zone.isNotEmpty() && zone != java.util.TimeZone.getDefault().id) return null
                val days = snapshot.getJSONObject("days")
                if (!days.has(dateKey)) return null
                val list = days.getJSONArray(dateKey)
                (0 until list.length()).mapNotNull { list.optJSONObject(it) }
            } catch (_: Exception) {
                null
            }
        }

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, MedicationWidgetProvider::class.java))
            if (ids.isNotEmpty()) MedicationWidgetProvider().onUpdate(context, manager, ids)
        }

        private fun utcOf(row: JSONObject): Long? =
            if (row.has("occurrenceUtc") && !row.isNull("occurrenceUtc")) row.getLong("occurrenceUtc") else null

        private fun doseKey(id: Int, dateKey: String, time: String, utc: Long?): String =
            if (utc != null) "$id:utc:$utc" else "$id:$dateKey:$time"

        private fun recordKey(record: JSONObject): String = doseKey(
            record.optInt("medicationId", -1), record.optString("dateKey"),
            record.optString("scheduledTime"), utcOf(record)
        )

        private fun sameDose(record: JSONObject, id: Int, dateKey: String, time: String, utc: Long?): Boolean =
            !record.optBoolean("isAdHoc", false) &&
                record.optInt("medicationId", -1) == id &&
                if (utc != null) utcOf(record) == utc else utcOf(record) == null &&
                    record.optString("dateKey") == dateKey && record.optString("scheduledTime") == time

        fun todayKey(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        private fun cancelScheduledNotification(context: Context, id: Int) {
            val intent = Intent(context, com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver::class.java)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            val pending = PendingIntent.getBroadcast(context, id, intent, flags)
            (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(pending)
            (context.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager).cancel(id)
            pending.cancel()

            // O plugin persiste alarmes para restaurá-los após reinicializações.
            // Remove também o acompanhamento cancelado para não reaparecer no reboot.
            val cache = context.getSharedPreferences("scheduled_notifications", Context.MODE_PRIVATE)
            val raw = cache.getString("scheduled_notifications", null) ?: return
            try {
                val saved = JSONArray(raw)
                val remaining = JSONArray()
                for (index in 0 until saved.length()) {
                    val item = saved.optJSONObject(index) ?: continue
                    if (item.optInt("id", -1) != id) remaining.put(item)
                }
                cache.edit().putString("scheduled_notifications", remaining.toString()).apply()
            } catch (_: Exception) {
                // O cancelamento do AlarmManager já foi executado.
            }
        }

        private fun scheduleWidgetRefresh(context: Context, widgetId: Int, time: String, utc: Long?) {
            val parts = time.split(":")
            if (parts.size != 2) return
            val trigger = utc?.plus(60_000L) ?: java.util.Calendar.getInstance().apply {
                set(java.util.Calendar.HOUR_OF_DAY, parts[0].toInt())
                set(java.util.Calendar.MINUTE, parts[1].toInt())
                set(java.util.Calendar.SECOND, 0)
                set(java.util.Calendar.MILLISECOND, 0)
                add(java.util.Calendar.MINUTE, 1)
            }.timeInMillis
            if (trigger <= System.currentTimeMillis()) return
            val intent = Intent(context, MedicationWidgetActionReceiver::class.java).apply {
                action = ACTION_REFRESH_WIDGET
                data = android.net.Uri.parse("miau://widget-refresh/" + widgetId)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            val pending = PendingIntent.getBroadcast(context, widgetId + 10000, intent, flags)
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            if (Build.VERSION.SDK_INT >= 23) {
                try {
                    // O app já solicita acesso a alarmes exatos para os lembretes.
                    // Usa precisão exata quando permitido e mantém fallback seguro.
                    alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pending)
                } catch (_: SecurityException) {
                    alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, trigger, pending)
                }
            } else {
                alarms.setExact(AlarmManager.RTC_WAKEUP, trigger, pending)
            }
        }

        private fun cancelWidgetRefresh(context: Context, widgetId: Int) {
            val intent = Intent(context, MedicationWidgetActionReceiver::class.java).apply {
                action = ACTION_REFRESH_WIDGET
                data = android.net.Uri.parse("miau://widget-refresh/" + widgetId)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0)
            PendingIntent.getBroadcast(context, widgetId + 10000, intent, flags).also {
                (context.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(it)
                it.cancel()
            }
        }

        private fun isDark(context: Context, prefs: android.content.SharedPreferences): Boolean =
            when (prefs.getString(KEY_THEME, "system")) {
                "dark" -> true
                "light" -> false
                else -> (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
                    Configuration.UI_MODE_NIGHT_YES
            }
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        appWidgetIds.forEach { render(context, manager, it, prefs) }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        appWidgetIds.forEach { cancelWidgetRefresh(context, it) }
        super.onDeleted(context, appWidgetIds)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            Intent.ACTION_CONFIGURATION_CHANGED,
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> updateAllWidgets(context)
        }
    }

    internal fun markDose(context: Context, medicationId: Int, time: String, dateKey: String, utc: Long? = null) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val medications = try { JSONArray(prefs.getString(KEY_MEDICATIONS, "[]")) } catch (_: Exception) { JSONArray() }
        val history = try { JSONArray(prefs.getString(KEY_HISTORY, "[]")) } catch (_: Exception) { JSONArray() }
        var med: JSONObject? = null
        for (i in 0 until medications.length()) {
            val candidate = medications.optJSONObject(i) ?: continue
            if (candidate.optInt("id", -1) == medicationId) { med = candidate; break }
        }
        val medication = med ?: return
        val dayDoses = occurrencesOn(prefs, dateKey)
        val occurrence = dayDoses?.firstOrNull {
            it.optInt("medicationId", -1) == medicationId &&
                if (utc != null) utcOf(it) == utc else utcOf(it) == null && it.optString("time") == time
        }
        if (occurrence == null || (utc != null && utc > System.currentTimeMillis())) {
            // Not an expected dose for that day (or data not written yet).
            updateAllWidgets(context)
            return
        }

        val updated = JSONArray()
        var alreadyTaken = false
        var existingTakenRecord: JSONObject? = null
        for (i in 0 until history.length()) {
            val record = history.optJSONObject(i) ?: continue
            if (utc != null && utcOf(record) == null && sameDose(record, medicationId, dateKey, time, null)) {
                // Legacy row cannot safely be assigned to either repeated instant.
                updateAllWidgets(context)
                return
            }
            val same = sameDose(record, medicationId, dateKey, time, utc)
            if (same && record.optString("status", "taken") == "taken") {
                alreadyTaken = true
                if (existingTakenRecord == null) existingTakenRecord = record
            }
            if (!same) updated.put(record)
        }
        if (alreadyTaken) {
            // Um segundo toque no widget não deve somar moedas nem criar outra
            // dose, mas também aproveita para consolidar cópias já existentes.
            existingTakenRecord?.let { updated.put(it) }
            val normalized = JSONArray()
            updatedToSortedHistory(updated).forEach { normalized.put(it) }
            prefs.edit().putString(KEY_HISTORY, normalized.toString()).apply()
            updateAllWidgets(context)
            return
        }

        val today = todayKey()
        val hasStock = dateKey == today && !medication.isNull("stockRemaining")
        val consumed = if (hasStock) medication.optDouble("unitsPerDose", 1.0) else 0.0
        if (hasStock) medication.put("stockRemaining",
            (medication.optDouble("stockRemaining") - consumed).coerceAtLeast(0.0))
        val takenAt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(Date())
        updated.put(JSONObject().apply {
            put("medicationId", medicationId)
            put("medicationName", medication.optString("name", "Medicamento"))
            put("amount", medication.optString("amount", ""))
            put("scheduledTime", time)
            put("dateKey", dateKey)
            if (utc != null) put("occurrenceUtc", utc)
            put("takenAt", takenAt)
            put("coinsAwarded", true)
            put("stockConsumed", consumed)
            put("status", "taken")
        })
        val orderedHistory = JSONArray()
        updatedToSortedHistory(updated).forEach { orderedHistory.put(it) }

        val times = dayDoses.orEmpty().filter { it.optInt("medicationId", -1) == medicationId }
        val takenKeys = HashSet<String>()
        for (j in 0 until updated.length()) {
            val record = updated.optJSONObject(j) ?: continue
            if (!record.optBoolean("isAdHoc", false) &&
                record.optInt("medicationId", -1) == medicationId &&
                record.optString("status", "taken") == "taken") {
                takenKeys.add(recordKey(record))
            }
        }
        val allTaken = dateKey == today && times.isNotEmpty() && times.all { slot ->
            doseKey(medicationId, today, slot.optString("time"), utcOf(slot)) in takenKeys
        }
        if (dateKey == today) {
            medication.put("taken", allTaken)
            medication.put("takenDate", if (allTaken) today else JSONObject.NULL)
        }

        prefs.edit()
            .putString(KEY_MEDICATIONS, medications.toString())
            .putString(KEY_HISTORY, orderedHistory.toString())
            .putLong(KEY_COINS, ((prefs.all[KEY_COINS] as? Number)?.toLong() ?: 0L) + 5L)
            .apply()

        val cancelIds = occurrence.optJSONArray("cancelIds") ?: JSONArray()
        for (index in 0 until cancelIds.length()) {
            cancelScheduledNotification(context, cancelIds.optInt(index))
        }
        if (!MainActivity.notifyDoseChanged()) {
            // The widget can register a dose while the Flutter UI is closed.
            // Its direct cancels are date-specific; Dart moves any daily alarm.
            context.sendBroadcast(
                Intent(context, AlarmReconcileReceiver::class.java)
                    .setAction(AlarmReconcileReceiver.ACTION_WIDGET_DOSE_CHANGED),
            )
        }
        updateAllWidgets(context)
    }

    private fun updatedToSortedHistory(history: JSONArray): List<JSONObject> =
        (0 until history.length())
            .mapNotNull { history.optJSONObject(it) }
            .sortedWith(
                compareByDescending<JSONObject> { it.optString("dateKey") }
                    .thenByDescending { it.optString("takenAt") }
            )

    private fun render(context: Context, manager: AppWidgetManager, widgetId: Int,
                       prefs: android.content.SharedPreferences) {
        val dark = isDark(context, prefs)
        val primary = if (dark) Color.rgb(229, 138, 178) else Color.rgb(192, 68, 123)
        val text = if (dark) Color.rgb(247, 234, 240) else Color.rgb(52, 35, 45)
        val muted = if (dark) Color.rgb(189, 170, 181) else Color.rgb(146, 121, 133)
        val history = try { JSONArray(prefs.getString(KEY_HISTORY, "[]")) } catch (_: Exception) { JSONArray() }
        val today = todayKey()
        val todayDoses = occurrencesOn(prefs, today)
        val now = java.util.Calendar.getInstance()
        val nowMinutes = now.get(java.util.Calendar.HOUR_OF_DAY) * 60 + now.get(java.util.Calendar.MINUTE)
        data class Slot(val id: Int, val name: String, val amount: String, val time: String, val minutes: Int, val utc: Long?)
        val slots = mutableListOf<Slot>()
        var takenCount = 0
        var total = 0
        val statuses = HashMap<String, String>()
        if (!todayDoses.isNullOrEmpty()) {
            val relevantKeys = todayDoses.mapTo(HashSet<String>()) { dose ->
                doseKey(dose.optInt("medicationId", -1), today, dose.optString("time"), utcOf(dose))
            }
            for (k in 0 until history.length()) {
                val record = history.optJSONObject(k) ?: continue
                if (record.optBoolean("isAdHoc", false)) continue
                val key = recordKey(record)
                if (key in relevantKeys && !statuses.containsKey(key)) {
                    statuses[key] = record.optString("status", "taken")
                }
                if (statuses.size == relevantKeys.size) break
            }
        }

        for (dose in todayDoses.orEmpty()) {
            val medicationId = dose.optInt("medicationId", -1)
            val time = dose.optString("time")
            val utc = utcOf(dose)
            val parts = time.split(":")
            if (medicationId < 0 || parts.size != 2) continue
            val minutes = (parts[0].toIntOrNull() ?: continue) * 60 + (parts[1].toIntOrNull() ?: continue)
            total++
            val status = statuses[doseKey(medicationId, today, time, utc)]
            if (status == "taken") takenCount++
            if (status == null) slots.add(Slot(medicationId,
                dose.optString("name", "Medicamento"), dose.optString("amount", ""), time, minutes, utc))
        }
        slots.sortBy { slot -> slot.utc ?: (java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, slot.minutes / 60)
            set(java.util.Calendar.MINUTE, slot.minutes % 60)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
        }.timeInMillis) }
        val next = slots.firstOrNull()
        val due = next != null && (next.utc?.let { it <= System.currentTimeMillis() } ?: (next.minutes < nowMinutes))
        val views = RemoteViews(context.packageName, R.layout.medication_widget)
        views.setInt(R.id.widget_root, "setBackgroundResource",
            if (dark) R.drawable.widget_background_dark else R.drawable.widget_background_light)
        views.setTextColor(R.id.widget_title, text)
        views.setTextColor(R.id.widget_progress, muted)
        views.setTextColor(R.id.widget_medication, text)
        views.setTextColor(R.id.widget_time, primary)
        views.setTextColor(R.id.widget_caption, muted)
        views.setInt(R.id.widget_take_button, "setBackgroundResource",
            if (due) R.drawable.widget_button else R.drawable.widget_button_disabled)
        views.setTextColor(R.id.widget_take_button, Color.WHITE)
        views.setTextViewText(R.id.widget_progress, "$takenCount de $total doses tomadas")
        views.setProgressBar(R.id.widget_progress_bar, 100, if (total == 0) 0 else takenCount * 100 / total, false)
        if (Build.VERSION.SDK_INT >= 31) {
            views.setColorStateList(R.id.widget_progress_bar, "setProgressTintList", ColorStateList.valueOf(primary))
            views.setColorStateList(R.id.widget_progress_bar, "setProgressBackgroundTintList", ColorStateList.valueOf(
                if (dark) Color.rgb(73, 48, 61) else Color.rgb(247, 220, 231)))
        }

        if (todayDoses == null) {
            // The app has not written today's doses yet (e.g. right after an
            // update): never guess the schedule here.
            cancelWidgetRefresh(context, widgetId)
            views.setTextViewText(R.id.widget_title, "Miau Remédios")
            views.setTextViewText(R.id.widget_medication, "Abra o app para atualizar")
            views.setTextViewText(R.id.widget_time, "🐾")
            views.setTextViewText(R.id.widget_caption, "Toque para abrir")
            views.setViewVisibility(R.id.widget_take_button, View.GONE)
        } else if (next == null) {
            cancelWidgetRefresh(context, widgetId)
            val hasMedications = try {
                JSONArray(prefs.getString(KEY_MEDICATIONS, "[]")).length() > 0
            } catch (_: Exception) { false }
            views.setTextViewText(R.id.widget_title,
                if (!hasMedications) "Vamos começar?" else if (takenCount == total) "Tudo certo por hoje" else "Doses registradas")
            views.setTextViewText(R.id.widget_medication,
                if (!hasMedications) "Cadastre um medicamento no app"
                else if (total == 0) "Nenhuma dose prevista hoje" else "Não há doses pendentes")
            views.setTextViewText(R.id.widget_time, if (!hasMedications) "🐾" else "✓")
            views.setTextViewText(R.id.widget_caption, "Miau Remédios")
            views.setViewVisibility(R.id.widget_take_button, View.GONE)
        } else {
            if (due) cancelWidgetRefresh(context, widgetId) else scheduleWidgetRefresh(context, widgetId, next.time, next.utc)
            views.setTextViewText(R.id.widget_title, if (due) "Hora do medicamento" else "Próxima dose")
            views.setTextViewText(R.id.widget_medication, next.name + " · " + next.amount)
            views.setTextViewText(R.id.widget_time, next.time)
            views.setTextViewText(R.id.widget_caption, if (due) "Já tomou? Registre aqui." else "O botão libera no horário.")
            views.setTextViewText(R.id.widget_take_button, if (due) "Tomei ✓" else "No horário")
            views.setViewVisibility(R.id.widget_take_button, View.VISIBLE)
            views.setBoolean(R.id.widget_take_button, "setEnabled", due)
            if (due) {
                val click = Intent(context, MedicationWidgetActionReceiver::class.java).apply {
                    action = ACTION_TAKE_DOSE
                    putExtra("medicationId", next.id)
                    putExtra("scheduledTime", next.time)
                    putExtra("dateKey", today)
                    next.utc?.let { putExtra("occurrenceUtc", it) }
                    data = android.net.Uri.parse("miau://dose/" + next.id + "/" + (next.utc?.toString() ?: next.time + "/" + today))
                }
                val pending = PendingIntent.getBroadcast(context, widgetId, click,
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0))
                views.setOnClickPendingIntent(R.id.widget_take_button, pending)
            }
        }

        val openApp = Intent(context, MainActivity::class.java)
        val openPending = PendingIntent.getActivity(context, widgetId + 5000, openApp,
            PendingIntent.FLAG_UPDATE_CURRENT or
                (if (Build.VERSION.SDK_INT >= 23) PendingIntent.FLAG_IMMUTABLE else 0))
        views.setOnClickPendingIntent(R.id.widget_root, openPending)
        manager.updateAppWidget(widgetId, views)
    }
}


class MedicationWidgetActionReceiver : android.content.BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == MedicationWidgetProvider.ACTION_REFRESH_WIDGET) {
            MedicationWidgetProvider.updateAllWidgets(context)
            return
        }
        val id = intent.getIntExtra("medicationId", -1)
        val time = intent.getStringExtra("scheduledTime") ?: return
        val date = intent.getStringExtra("dateKey") ?: return
        // Evita registrar a dose de ontem se o widget ficou sem atualizar à meia-noite.
        if (date != MedicationWidgetProvider.todayKey()) {
            MedicationWidgetProvider.updateAllWidgets(context)
            return
        }
        val utc = if (intent.hasExtra("occurrenceUtc")) intent.getLongExtra("occurrenceUtc", 0L) else null
        if (id >= 0) MedicationWidgetProvider().markDose(context, id, time, date, utc)
    }
}
