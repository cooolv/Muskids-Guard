package com.ahmed.kids_guard

import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "guard").setMethodCallHandler { call, result ->
            when (call.method) {
                "apps" -> {
                    val main = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                    result.success(packageManager.queryIntentActivities(main, 0)
                        .filter { it.activityInfo.packageName != packageName }
                        .map { it.loadLabel(packageManager).toString().replace("|", " ").replace("\n", " ") + "|" + it.activityInfo.packageName }
                        .distinct().sorted().joinToString("\n"))
                }
                "access" -> { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)); result.success(null) }
                "status" -> {
                    val en = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
                    val pm = getSystemService(android.os.PowerManager::class.java)
                    result.success(mapOf("acc" to en.contains("$packageName/"), "battery" to pm.isIgnoringBatteryOptimizations(packageName)))
                }
                "battery" -> { startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); result.success(null) }
                "appinfo" -> { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, android.net.Uri.parse("package:$packageName"))); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }
}
