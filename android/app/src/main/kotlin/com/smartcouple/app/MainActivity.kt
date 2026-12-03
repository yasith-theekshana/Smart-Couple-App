package com.smartcouple.app

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val storage = getSharedPreferences("smartcouple_announcement_preferences", MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smartcouple/administration")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "buildNumber" -> {
                        val info = packageManager.getPackageInfo(packageName, 0)
                        @Suppress("DEPRECATION")
                        val build = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
                        result.success(build)
                    }
                    "dismissed" -> {
                        val group = call.arguments as? String
                        if (group == null) result.error("invalid_group", null, null)
                        else result.success(storage.getStringSet(group, emptySet())?.toList() ?: emptyList<String>())
                    }
                    "dismiss" -> {
                        val group = call.argument<String>("group")
                        val item = call.argument<String>("item")
                        if (group == null || item == null) result.error("invalid_dismissal", null, null)
                        else {
                            val values = storage.getStringSet(group, emptySet()).orEmpty().toMutableList()
                            values.remove(item)
                            values.add(item)
                            storage.edit().putStringSet(group, values.takeLast(128).toSet()).apply()
                            result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
