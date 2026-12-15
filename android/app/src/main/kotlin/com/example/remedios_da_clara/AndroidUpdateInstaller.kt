package com.example.remedios_da_clara

import android.content.Intent
import android.app.KeyguardManager
import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MiauUpdateFileProvider : FileProvider()

internal fun configureUpdateChannel(activity: FlutterActivity, engine: FlutterEngine) {
    val folder = File(activity.cacheDir, "miau-updates")
    val apk = File(folder, "update.apk")
    MethodChannel(engine.dartExecutor.binaryMessenger, "miau_remedios/update")
        .setMethodCallHandler { call, result ->
            try {
                if (call.method != "prepare" && call.method != "install") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val locked = (activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager)
                    .isKeyguardLocked
                if (locked) {
                    result.error("LOCKED", "Desbloqueie o aparelho para atualizar.", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= 26 &&
                    !activity.packageManager.canRequestPackageInstalls()) {
                    activity.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + activity.packageName)))
                    result.error("PERMISSION", "Autorize a instalação pelo Miau Remédios e tente novamente.", null)
                    return@setMethodCallHandler
                }
                when (call.method) {
                    "prepare" -> {
                        check(folder.isDirectory || folder.mkdirs())
                        result.success(apk.absolutePath)
                    }
                    "install" -> {
                        check(apk.isFile && apk.length() > 0)
                        val uri = FileProvider.getUriForFile(activity,
                            activity.packageName + ".miauupdates", apk)
                        activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                        result.success(null)
                    }
                }
            } catch (_: Exception) {
                result.error("INSTALL_ERROR", "Não foi possível preparar ou abrir o instalador Android.", null)
            }
        }
}
