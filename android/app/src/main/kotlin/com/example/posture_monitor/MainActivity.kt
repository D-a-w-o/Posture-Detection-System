package com.example.posture_monitor

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    private val CHANNEL = "com.example.safeguard/app_blocker"
    private val EVENT_CHANNEL = "com.example.safeguard/posture_metrics"

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    PostureMonitoringService.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    PostureMonitoringService.eventSink = null
                }
            }
        )

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkUsagePermission" -> {
                    result.success(hasUsagePermission())
                }
                "requestUsagePermission" -> {
                    openUsageSettings()
                    result.success(true)
                }
                "checkOverlayPermission" -> {
                    result.success(hasOverlayPermission())
                }
                "requestOverlayPermission" -> {
                    openOverlaySettings()
                    result.success(true)
                }
                "checkAccessibilityPermission" -> {
                    result.success(AppBlockerAccessibilityService.isAccessibilityServiceEnabled(this))
                }
                "openAccessibilitySettings" -> {
                    openAccessibilitySettings()
                    result.success(true)
                }
                "startBackgroundService" -> {
                    ServiceHelper.setMonitoringEnabled(this, true)
                    ServiceHelper.startSafeguardSafely(this)
                    result.success(true)
                }
                "stopBackgroundService" -> {
                    ServiceHelper.setMonitoringEnabled(this, false)
                    SafeguardBackgroundService.stopService(this)
                    result.success(true)
                }
                "startPostureMonitoringService" -> {
                    ServiceHelper.setMonitoringEnabled(this, true)
                    ServiceHelper.startPostureMonitoringSafely(this)
                    result.success(true)
                }
                "stopPostureMonitoringService" -> {
                    ServiceHelper.setMonitoringEnabled(this, false)
                    PostureMonitoringService.stopService(this)
                    result.success(true)
                }
                "pauseNativeCamera" -> {
                    PostureMonitoringService.pauseCamera(this)
                    result.success(true)
                }
                "resumeNativeCamera" -> {
                    PostureMonitoringService.resumeCamera(this)
                    result.success(true)
                }
                "triggerCalibration" -> {
                    PostureMonitoringService.triggerManualCalibration(this)
                    result.success(true)
                }
                "isPostureMonitoringServiceRunning" -> {
                    result.success(PostureMonitoringService.isServiceRunning)
                }
                "isBatteryOptimizationIgnored" -> {
                    result.success(BatteryOptimizationHelper.isIgnoringBatteryOptimizations(this))
                }
                "requestIgnoreBatteryOptimizations" -> {
                    BatteryOptimizationHelper.requestIgnoreBatteryOptimizations(this)
                    result.success(true)
                }
                "resetLockoutState" -> {
                    PostureMonitoringService.resetLockoutState()
                    result.success(true)
                }
                "showFloatingBubble" -> {
                    PostureMonitoringService.showFloatingBubble(this)
                    result.success(true)
                }
                "hideFloatingBubble" -> {
                    PostureMonitoringService.hideFloatingBubble(this)
                    result.success(true)
                }
                "getForegroundApp" -> {
                    result.success(getForegroundPackageName())
                }
                "bringAppToFront" -> {
                    bringAppToFront()
                    result.success(true)
                }
                "openApp" -> {
                    val packageName = call.argument<String>("package") ?: "com.google.android.apps.youtube.kids"
                    val fallbackUrl = call.argument<String>("fallbackUrl") ?: "https://www.youtubekids.com"
                    openAppOrFallback(packageName, fallbackUrl)
                    result.success(true)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        ServiceHelper.startAllSafely(this)
    }

    private fun openAppOrFallback(packageName: String, fallbackUrl: String) {
        try {
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent != null) {
                launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(launchIntent)
            } else {
                // App not installed: Open Google Play Store app directly!
                openPlayStore(packageName, fallbackUrl)
            }
        } catch (e: Exception) {
            openPlayStore(packageName, fallbackUrl)
        }
    }

    private fun openPlayStore(packageName: String, fallbackUrl: String) {
        try {
            val playStoreIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName"))
            playStoreIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(playStoreIntent)
        } catch (e: Exception) {
            try {
                val webPlayStoreIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$packageName"))
                webPlayStoreIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(webPlayStoreIntent)
            } catch (e2: Exception) {
                try {
                    val webIntent = Intent(Intent.ACTION_VIEW, Uri.parse(fallbackUrl))
                    webIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(webIntent)
                } catch (_: Exception) {}
            }
        }
    }

    private fun hasUsagePermission(): Boolean {
        return try {
            val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
            val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                appOps.unsafeCheckOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            } else {
                appOps.checkOpNoThrow(
                    AppOpsManager.OPSTR_GET_USAGE_STATS,
                    Process.myUid(),
                    packageName
                )
            }
            mode == AppOpsManager.MODE_ALLOWED
        } catch (e: Exception) {
            false
        }
    }

    private fun openUsageSettings() {
        try {
            val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (e: Exception) {
            val intent = Intent(Settings.ACTION_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        }
    }

    private fun hasOverlayPermission(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            Settings.canDrawOverlays(this)
        } else {
            true
        }
    }

    private fun openOverlaySettings() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
            } catch (e: Exception) {
                val intent = Intent(Settings.ACTION_SETTINGS)
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
            }
        }
    }

    private fun openAccessibilitySettings() {
        try {
            val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        } catch (e: Exception) {
            val intent = Intent(Settings.ACTION_SETTINGS)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
        }
    }

    private fun bringAppToFront() {
        try {
            val intent = Intent(this, MainActivity::class.java)
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            startActivity(intent)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }

    private fun getForegroundPackageName(): String? {
        try {
            val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
            val endTime = System.currentTimeMillis()
            val startTime = endTime - 5000

            val usageEvents = usageStatsManager.queryEvents(startTime, endTime)
            val event = UsageEvents.Event()
            var currentApp: String? = null

            while (usageEvents.hasNextEvent()) {
                usageEvents.getNextEvent(event)
                if (event.eventType == UsageEvents.Event.ACTIVITY_RESUMED ||
                    event.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) {
                    currentApp = event.packageName
                }
            }
            return currentApp
        } catch (e: Exception) {
            return null
        }
    }
}
