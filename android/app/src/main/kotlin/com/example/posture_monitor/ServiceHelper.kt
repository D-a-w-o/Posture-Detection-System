package com.example.posture_monitor

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat

object ServiceHelper {
    private const val TAG = "ServiceHelper"

    @Volatile
    var monitoringEnabledOverride: Boolean? = null

    fun setMonitoringEnabled(context: Context, enabled: Boolean) {
        monitoringEnabledOverride = enabled
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean("flutter.monitoring_service_enabled", enabled)
                .putBoolean("flutter.flutter.monitoring_service_enabled", enabled)
                .commit()
        } catch (e: Exception) {
            Log.e(TAG, "Error setting monitoring state in ServiceHelper: ${e.message}")
        }
        if (!enabled) {
            cancelPendingRestarts(context)
        }
    }

    fun isMonitoringEnabled(context: Context): Boolean {
        monitoringEnabledOverride?.let { return it }
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val val1 = prefs.getBoolean("flutter.monitoring_service_enabled", true)
            val val2 = prefs.getBoolean("flutter.flutter.monitoring_service_enabled", true)
            val1 && val2
        } catch (e: Exception) {
            true
        }
    }

    fun cancelPendingRestarts(context: Context) {
        try {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? android.app.AlarmManager ?: return
            val intent = android.content.Intent(context.applicationContext, ServiceRestartReceiver::class.java)
            val p1 = android.app.PendingIntent.getBroadcast(
                context.applicationContext,
                1001,
                intent,
                android.app.PendingIntent.FLAG_NO_CREATE or android.app.PendingIntent.FLAG_IMMUTABLE
            )
            if (p1 != null) alarmManager.cancel(p1)

            val p2 = android.app.PendingIntent.getBroadcast(
                context.applicationContext,
                2001,
                intent,
                android.app.PendingIntent.FLAG_NO_CREATE or android.app.PendingIntent.FLAG_IMMUTABLE
            )
            if (p2 != null) alarmManager.cancel(p2)
        } catch (e: Exception) {
            Log.e(TAG, "Error canceling pending restarts: ${e.message}")
        }
    }

    fun hasCameraPermission(context: Context): Boolean {
        return ContextCompat.checkSelfPermission(
            context, Manifest.permission.CAMERA
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun hasNotificationPermission(context: Context): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                context, Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    fun canStartCameraForegroundService(context: Context): Boolean {
        if (!isMonitoringEnabled(context)) {
            Log.i(TAG, "Cannot start camera FGS: Monitoring disabled in settings")
            return false
        }
        if (!hasCameraPermission(context)) {
            Log.w(TAG, "Cannot start camera FGS: CAMERA permission not granted")
            return false
        }
        if (!hasNotificationPermission(context)) {
            Log.w(TAG, "Cannot start camera FGS: POST_NOTIFICATIONS permission not granted")
            return false
        }
        return true
    }

    fun startPostureMonitoringSafely(context: Context) {
        if (!isMonitoringEnabled(context)) {
            Log.i(TAG, "Skipping PostureMonitoringService start: Disabled by user")
            return
        }
        if (!canStartCameraForegroundService(context)) {
            Log.w(TAG, "Deferring PostureMonitoringService start until permissions granted")
            return
        }
        try {
            PostureMonitoringService.startService(context)
        } catch (e: Throwable) {
            Log.e(TAG, "Safely caught error starting PostureMonitoringService: ${e.message}", e)
        }
    }

    fun startSafeguardSafely(context: Context) {
        if (!isMonitoringEnabled(context)) {
            Log.i(TAG, "Skipping SafeguardBackgroundService start: Disabled by user")
            return
        }
        if (!hasNotificationPermission(context)) {
            Log.w(TAG, "Deferring SafeguardBackgroundService start until notification permission granted")
            return
        }
        try {
            SafeguardBackgroundService.startService(context)
        } catch (e: Throwable) {
            Log.e(TAG, "Safely caught error starting SafeguardBackgroundService: ${e.message}", e)
        }
    }

    fun startAllSafely(context: Context) {
        if (!isMonitoringEnabled(context)) {
            Log.i(TAG, "Skipping startAllSafely: Monitoring disabled in settings")
            return
        }
        startPostureMonitoringSafely(context)
        startSafeguardSafely(context)
    }
}
