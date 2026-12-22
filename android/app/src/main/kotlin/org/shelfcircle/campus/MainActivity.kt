package org.shelfcircle.campus

import android.content.Intent
import android.app.NotificationChannel
import android.app.NotificationManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val alerts = getSystemService(NotificationManager::class.java)
            for ((id, title) in mapOf("messages" to "Chat messages", "calls" to "Incoming video calls")) {
                alerts.createNotificationChannel(NotificationChannel(id, title, NotificationManager.IMPORTANCE_HIGH))
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "shelfcircle/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installedBuild" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        result.success(if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong())
                    }
                    "download" -> {
                        val tag = call.argument<String>("tag").orEmpty()
                        if (!Regex("""v\d+\.\d+\.\d+\+\d+""").matches(tag)) {
                            result.error("tag", "Invalid release version", null)
                        } else {
                            val uri = Uri.Builder().scheme("https").authority("github.com")
                                .appendPath("eyadu7010-sys").appendPath("BookSwap").appendPath("releases")
                                .appendPath("download").appendPath(tag).appendPath("ShelfCircle.apk").build()
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, uri))
                                result.success(null)
                            } catch (e: android.content.ActivityNotFoundException) {
                                result.error("browser", "A browser is needed to download the update.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
