package com.example.remedios_da_clara

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/** The same preference owner used by the Android widget; all callbacks run
 * on the main thread, so CAS and the editor transaction cannot interleave
 * with the widget's markDose callback. */
internal object DoseStorageChannel {
    private val core = setOf("medications_v1", "dose_history_v1", "miau_coins_v1")
    private val keys = core + "widget_occurrences_v1"

    fun register(context: Context, engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, "miau_remedios/dose_storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "commit") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val expected = call.argument<Map<String, Any?>>("expected") ?: error("Missing expected")
                    val candidate = call.argument<Map<String, Any?>>("candidate") ?: error("Missing candidate")
                    check(expected.keys == core && candidate.keys == keys)
                    val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                    val stored = prefs.all
                    val old = keys.associateWith { key -> stored["flutter.$key"] }
                    // Flutter's legacy plugin stores Dart int values as Long.
                    // Older native widget writes may instead have used Int.
                    fun normalized(value: Any?): Any? =
                        if (value is Number) value.toLong() else value
                    if (core.any { normalized(old[it]) != normalized(expected[it]) }) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    JSONArray(candidate["medications_v1"] as String)
                    JSONArray(candidate["dose_history_v1"] as String)
                    JSONObject(candidate["widget_occurrences_v1"] as String)
                    val editor = prefs.edit()
                    for (key in keys) {
                        if (key == "miau_coins_v1") editor.putLong("flutter.$key", (candidate[key] as Number).toLong())
                        else editor.putString("flutter.$key", candidate[key] as String)
                    }
                    val saved = editor.commit()
                    if (!saved) {
                        // commit can change the process cache even on disk failure.
                        val rollback = prefs.edit()
                        for ((key, value) in old) {
                            when (value) {
                                null -> rollback.remove("flutter.$key")
                                is Int -> rollback.putInt("flutter.$key", value)
                                is Long -> rollback.putLong("flutter.$key", value)
                                is String -> rollback.putString("flutter.$key", value)
                            }
                        }
                        rollback.commit()
                    }
                    result.success(saved)
                } catch (_: Exception) {
                    result.error("DOSE_STORAGE", "Não foi possível confirmar a gravação.", null)
                }
            }
    }
}
