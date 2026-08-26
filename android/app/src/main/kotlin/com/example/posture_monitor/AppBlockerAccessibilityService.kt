package com.example.posture_monitor

import android.accessibilityservice.AccessibilityService
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.text.TextUtils
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import androidx.core.app.NotificationCompat
import java.util.Calendar

class AppBlockerAccessibilityService : AccessibilityService() {

    companion object {
        private const val TAG = "AppBlockerA11y"
        private const val OWN_PACKAGE = "com.example.posture_monitor"
        private const val ALERT_CHANNEL_ID = "accessibility_alert_channel"
        private const val ALERT_NOTIFICATION_ID = 4001

        @Volatile
        var isServiceRunning = false

        val DEFAULT_BLOCKED_PACKAGES = setOf(
            "com.google.android.youtube",
            "com.google.android.apps.youtube.kids",
            "com.facebook.katana",
            "com.instagram.android",
            "com.zhiliaoapp.musically",
            "com.android.chrome",
            "com.roblox.client"
        )

        fun isAccessibilityServiceEnabled(context: Context): Boolean {
            return try {
                val expectedComponent = ComponentName(context, AppBlockerAccessibilityService::class.java)
                val enabledServices = Settings.Secure.getString(
                    context.contentResolver,
                    Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
                ) ?: return false
                val splitter = TextUtils.SimpleStringSplitter(':')
                splitter.setString(enabledServices)
                while (splitter.hasNext()) {
                    val component = ComponentName.unflattenFromString(splitter.next())
                    if (component != null && component == expectedComponent) {
                        return true
                    }
                }
                false
            } catch (_: Exception) {
                false
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var currentForegroundPackage: String? = null

    private val periodicCheckRunnable = object : Runnable {
        override fun run() {
            handler.postDelayed(this, 1000)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isServiceRunning = true
        Log.i(TAG, "AppBlockerAccessibilityService connected")
        handler.post(periodicCheckRunnable)
        if (ServiceHelper.isMonitoringEnabled(this)) {
            ServiceHelper.startAllSafely(this)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        if (!ServiceHelper.isMonitoringEnabled(this)) return

        val packageName = event.packageName?.toString()
        if (!packageName.isNullOrEmpty()) {
            currentForegroundPackage = packageName
        }

        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED
        ) {
            return
        }

        val currentPkg = packageName ?: return

        if (currentPkg == OWN_PACKAGE) {
            return
        }

        if (isKidsModeActive()) {
            if (!isPackageWhitelisted(currentPkg)) {
                launchPostureShieldKidMode()
                return
            }
        }

        if (isPackageTemporarilyUnlocked(packageName)) {
            return
        }

        val blockedPackages = getDynamicBlockedPackages()

        if (blockedPackages.contains(packageName) && shouldBlockNow()) {
            launchBlockerActivity(packageName)
        }
    }

    private fun isKidsModeActive(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.is_kids_mode_active", false)
        } catch (_: Exception) {
            false
        }
    }

    private fun isPackageWhitelisted(packageName: String): Boolean {
        if (packageName == OWN_PACKAGE) return true
        if (packageName.contains("youtube")) return true
        if (packageName == "com.google.android.gms") return true
        if (packageName == "com.android.chrome") return true
        if (isPackageTemporarilyUnlocked(packageName)) return true

        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val whitelistedRaw = prefs.getString("flutter.whitelisted_apps", null)
            if (!whitelistedRaw.isNullOrEmpty()) {
                val list = parseFlutterStringList(whitelistedRaw)
                list.contains(packageName)
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    private fun launchPostureShieldKidMode() {
        try {
            val intent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Error redirecting to PostureShield Kid Mode: ${e.message}")
        }
    }

    private fun isPostureLockoutActive(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.is_locked_out", false)
        } catch (_: Exception) {
            false
        }
    }

    private fun isPackageTemporarilyUnlocked(packageName: String): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val unlockUntilMs = prefs.getLong("flutter.temp_unlocked_until_$packageName", 0L)
            unlockUntilMs > System.currentTimeMillis()
        } catch (_: Exception) {
            false
        }
    }

    private fun getDynamicBlockedPackages(): Set<String> {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            val flutterListRaw = prefs.getString("flutter.blocked_apps_list", null)
            if (!flutterListRaw.isNullOrEmpty()) {
                val parsed = parseFlutterStringList(flutterListRaw)
                if (parsed.isNotEmpty()) return parsed.toSet()
            }

            val jsonSet = prefs.getStringSet("flutter.blocked_apps_list", null)
            if (jsonSet != null && jsonSet.isNotEmpty()) {
                return jsonSet
            }

            DEFAULT_BLOCKED_PACKAGES
        } catch (_: Exception) {
            DEFAULT_BLOCKED_PACKAGES
        }
    }

    private fun parseFlutterStringList(raw: String): List<String> {
        return try {
            if (raw.startsWith("[")) {
                raw.trim('[', ']')
                    .split(",")
                    .map { it.trim().trim('"') }
                    .filter { it.isNotEmpty() }
            } else {
                raw.split(",").map { it.trim() }.filter { it.isNotEmpty() }
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun shouldBlockNow(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

            val isBedtimeEnabled = prefs.getBoolean("flutter.bedtime_enabled", false)
            val isAllowedWindowEnabled = prefs.getBoolean("flutter.allowed_window_enabled", false)

            if (!isBedtimeEnabled && !isAllowedWindowEnabled) {
                return false
            }

            val now = Calendar.getInstance()
            val currentHour = now.get(Calendar.HOUR_OF_DAY)

            if (isBedtimeEnabled) {
                val bedtimeStartH = prefs.getInt("flutter.bedtime_start_hour", 21)
                val bedtimeEndH = prefs.getInt("flutter.bedtime_end_hour", 7)

                if (bedtimeStartH > bedtimeEndH) {
                    if (currentHour >= bedtimeStartH || currentHour < bedtimeEndH) {
                        return true
                    }
                } else {
                    if (currentHour >= bedtimeStartH && currentHour < bedtimeEndH) {
                        return true
                    }
                }
            }

            if (isAllowedWindowEnabled) {
                val allowedStartH = prefs.getInt("flutter.allowed_start_hour", 16)
                val allowedEndH = prefs.getInt("flutter.allowed_end_hour", 20)

                if (allowedStartH < allowedEndH) {
                    if (currentHour < allowedStartH || currentHour >= allowedEndH) {
                        return true
                    }
                } else {
                    if (currentHour < allowedStartH && currentHour >= allowedEndH) {
                        return true
                    }
                }
            }

            false
        } catch (_: Exception) {
            false
        }
    }

    private fun launchBlockerActivity(blockedPackage: String) {
        try {
            val intent = Intent(this, BlockerActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("blocked_package", blockedPackage)
            }
            startActivity(intent)
        } catch (e: Throwable) {
            Log.w(TAG, "Could not start BlockerActivity: ${e.message}")
        }
    }

    override fun onInterrupt() {
        isServiceRunning = false
        Log.w(TAG, "AppBlockerAccessibilityService interrupted")
    }

    override fun onDestroy() {
        isServiceRunning = false
        handler.removeCallbacks(periodicCheckRunnable)
        showReEnableAccessibilityNotification()
        super.onDestroy()
    }

    private fun showReEnableAccessibilityNotification() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    ALERT_CHANNEL_ID,
                    "Accessibility Service Alerts",
                    NotificationManager.IMPORTANCE_HIGH
                )
                val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.createNotificationChannel(channel)
            }

            val settingsIntent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            val pendingIntent = PendingIntent.getActivity(
                this, 0, settingsIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )

            val notification = NotificationCompat.Builder(this, ALERT_CHANNEL_ID)
                .setContentTitle("PostureShield Accessibility Disabled")
                .setContentText("Tap to re-enable app blocking — required for YouTube protection")
                .setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(ALERT_NOTIFICATION_ID, notification)
        } catch (_: Exception) {
        }
    }
}
