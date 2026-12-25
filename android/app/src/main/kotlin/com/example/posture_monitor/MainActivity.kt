package com.example.posture_monitor

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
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
                "resetLockoutState" -> {
                    PostureMonitoringService.resetLockoutState()
                    result.success(true)
                }
                "updatePostureSettings" -> {
                    val delayMs = (call.argument<Number>("warningDelayMs"))?.toLong()
                        ?: (call.argument<Number>("warningDelaySeconds"))?.toLong()?.times(1000L)
                    val vibrate = call.argument<Boolean>("vibrationEnabled")
                    val voice = call.argument<Boolean>("voiceAlertEnabled")
                    val fullScreenLock = call.argument<Boolean>("fullScreenLockoutEnabled")
                    val sensitivity = call.argument<String>("sensitivity")
                    PostureMonitoringService.updateSettings(this, delayMs, vibrate, voice, fullScreenLock, sensitivity)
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
                "showScheduleLockOverlay" -> {
                    val evaluated = ScheduleEvaluator.evaluateScheduleBlock(this)
                    val reason = call.argument<String>("reason") ?: evaluated?.reason ?: ScheduleEvaluator.REASON_OUTSIDE_ALLOWED_HOURS
                    val windowLabel = call.argument<String>("windowLabel") ?: evaluated?.windowLabel ?: ""
                    ScheduleLockOverlayManager.show(this, reason, windowLabel)
                    result.success(true)
                }
                "dismissScheduleLockOverlay" -> {
                    ScheduleLockOverlayManager.dismiss()
                    result.success(true)
                }
                "setParentAuthenticatedSession" -> {
                    val active = call.argument<Boolean>("active") ?: false
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        prefs.edit().putBoolean("flutter.parent_authenticated_session", active).apply()
                    } catch (_: Exception) {}
                    ScreenTimeTracker.onParentSessionChanged(this, active)
                    if (active) {
                        ScheduleLockOverlayManager.dismiss()
                    }
                    result.success(true)
                }
                "getTodayUsedSeconds" -> {
                    result.success(ScreenTimeTracker.getTodayUsedSeconds(this))
                }
                "resetTodayUsage" -> {
                    ScreenTimeTracker.resetTodayUsage(this)
                    result.success(true)
                }
                "setDailyLimitMinutes" -> {
                    val mins = (call.argument<Number>("minutes"))?.toLong() ?: 120L
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        prefs.edit().putLong("flutter.daily_limit_minutes", mins.coerceAtLeast(0L)).apply()
                    } catch (_: Exception) {}
                    if (ScheduleLockOverlayManager.isShowing &&
                        ScheduleEvaluator.evaluateScheduleBlock(this) == null
                    ) {
                        ScheduleLockOverlayManager.dismiss()
                    }
                    result.success(true)
                }
                "setChildSessionTimer" -> {
                    val durationMins = (call.argument<Number>("durationMinutes"))?.toInt() ?: 0
                    val endEpochMs = if (durationMins > 0) {
                        System.currentTimeMillis() + (durationMins.toLong() * 60_000L)
                    } else {
                        0L
                    }
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        prefs.edit().putLong("flutter.child_session_end_epoch_ms", endEpochMs).apply()
                    } catch (_: Exception) {}
                    if (ScheduleLockOverlayManager.isShowing &&
                        ScheduleEvaluator.evaluateScheduleBlock(this) == null
                    ) {
                        ScheduleLockOverlayManager.dismiss()
                    }
                    result.success(endEpochMs)
                }
                "getChildSessionEndEpochMs" -> {
                    val endEpochMs = try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        ScheduleEvaluator.getChildSessionEndEpochMs(prefs)
                    } catch (_: Exception) {
                        0L
                    }
                    result.success(endEpochMs)
                }
                "tickScreenTimeFallback" -> {
                    val secs = if (!AppBlockerAccessibilityService.isServiceRunning) {
                        ScreenTimeTracker.onTick(
                            this,
                            packageName,
                            AppBlockerAccessibilityService.DEFAULT_BLOCKED_PACKAGES
                        )
                    } else {
                        ScreenTimeTracker.getTodayUsedSeconds(this)
                    }
                    result.success(secs)
                }
                "setBreakRemindersEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    EyeBreakOverlayManager.setEnabled(this, enabled)
                    result.success(true)
                }
                "triggerEyeBreakNow" -> {
                    EyeBreakOverlayManager.showBreakOverlay(this, forceDemo = true)
                    result.success(true)
                }
                "setBlockedAppsList" -> {
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val csv = packages.map { it.trim() }.filter { it.isNotEmpty() }.distinct().joinToString(",")
                        prefs.edit().putString("flutter.blocked_apps_csv", csv).apply()
                    } catch (_: Exception) {}
                    result.success(true)
                }
                "getManageableApps" -> {
                    result.success(getManageableAppsList())
                }
                "consumeOpenParentDashboardPending" -> {
                    val pending = try {
                        val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        val flag = prefs.getBoolean("flutter.open_parent_dashboard_pending", false)
                        if (flag) {
                            prefs.edit().putBoolean("flutter.open_parent_dashboard_pending", false).apply()
                        }
                        flag
                    } catch (_: Exception) {
                        false
                    }
                    result.success(pending)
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

    private fun getManageableAppsList(): List<Map<String, Any>> {
        val curated = listOf(
            Triple("YouTube", "com.google.android.youtube", "Video & Streaming"),
            Triple("YouTube Kids", "com.google.android.apps.youtube.kids", "Kids Video"),
            Triple("Google Chrome", "com.android.chrome", "Web Browser"),
            Triple("TikTok", "com.zhiliaoapp.musically", "Social Media"),
            Triple("Instagram", "com.instagram.android", "Social Media"),
            Triple("Facebook", "com.facebook.katana", "Social Media"),
            Triple("Roblox", "com.roblox.client", "Gaming")
        )

        val resultMap = LinkedHashMap<String, Map<String, Any>>()
        for ((name, pkg, category) in curated) {
            val installed = try {
                packageManager.getLaunchIntentForPackage(pkg) != null
            } catch (_: Exception) {
                false
            }
            resultMap[pkg] = mapOf(
                "name" to name,
                "package" to pkg,
                "category" to category,
                "installed" to installed
            )
        }

        // Also include any queryable launchable apps visible without adding QUERY_ALL_PACKAGES
        try {
            val launcherIntent = Intent(Intent.ACTION_MAIN, null).apply {
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
            val resolved = packageManager.queryIntentActivities(launcherIntent, 0)
            for (info in resolved) {
                val pkg = info.activityInfo?.packageName ?: continue
                if (pkg == packageName || resultMap.containsKey(pkg)) continue
                val label = info.loadLabel(packageManager).toString().trim()
                if (label.isNullOrEmpty()) continue
                resultMap[pkg] = mapOf(
                    "name" to label,
                    "package" to pkg,
                    "category" to "Installed App",
                    "installed" to true
                )
            }
        } catch (_: Exception) {}

        return resultMap.values.toList()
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
}
