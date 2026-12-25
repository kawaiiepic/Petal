package com.example.petal

import android.os.StatFs
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pendingPermission: MethodChannel.Result? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4923) {
            pendingPermission?.success(grantResults.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED)
            pendingPermission = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petal/release-alerts").setMethodCallHandler { call, result ->
            when (call.method) {
                "authorize" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                        if (pendingPermission == null) {
                            pendingPermission = result
                            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 4923)
                        } else result.success(false)
                    } else result.success(getSystemService(android.app.NotificationManager::class.java).areNotificationsEnabled())
                }
                "schedule" -> {
                    ReleaseAlarm.save(this, call.arguments<List<Map<String, Any>>>() ?: emptyList())
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petal/display").setMethodCallHandler { call, result ->
            if (call.method != "cast") result.notImplemented()
            else try {
                startActivity(android.content.Intent(android.provider.Settings.ACTION_CAST_SETTINGS))
                result.success(true)
            } catch (_: android.content.ActivityNotFoundException) {
                result.success(false)
            } catch (_: SecurityException) {
                result.success(false)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petal/network").setMethodCallHandler { call, result ->
            if (call.method != "wifi") result.notImplemented()
            else {
                val manager = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager
                val capabilities = manager.getNetworkCapabilities(manager.activeNetwork)
                result.success(capabilities?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "petal/storage").setMethodCallHandler { call, result ->
            if (call.method != "freeBytes") { result.notImplemented() }
            else {
                try {
                    val path = call.argument<String>("path") ?: filesDir.path
                    result.success(StatFs(path).availableBytes)
                } catch (error: Exception) { result.error("storage", error.message, null) }
            }
        }
    }
}
