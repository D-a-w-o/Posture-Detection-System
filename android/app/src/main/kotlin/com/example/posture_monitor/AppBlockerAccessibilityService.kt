package com.example.posture_monitor

import android.accessibilityservice.AccessibilityService
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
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

        private val TRANSIENT_SYSTEM_PACKAGES = setOf(
            "com.android.systemui",
            "com.google.android.gms",
            "android",
            "com.android.permissioncontroller",
            "com.google.android.permissioncontroller",
            "com.android.packageinstaller",
            "com.google.android.packageinstaller",
            "com.android.biometric",
            "com.samsung.android.biometrics.app.setting",
            "com.samsung.android.app.smartcapture",
            "com.transsion.smartpanel",
            "com.miui.notification",
            "com.coloros.floatassistant",
            "com.vivo.upslide"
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
    private var isScreenReceiverRegistered = false

    private val screenStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            when (intent?.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    ScreenTimeTracker.onScreenOff(this@AppBlockerAccessibilityService)
                    EyeBreakOverlayManager.onScreenOff()
                }
                Intent.ACTION_SCREEN_ON -> {
                    ScreenTimeTracker.onScreenOn(this@AppBlockerAccessibilityService)
                    EyeBreakOverlayManager.onScreenOn()
                }
            }
        }
    }

    private val periodicCheckRunnable = object : Runnable {
        override fun run() {
            try {
                // 1. Wall-clock child screen-time counter (runs independently of posture camera)
                ScreenTimeTracker.onTick(
                    this@AppBlockerAccessibilityService,
                    currentForegroundPackage,
                    getDynamicBlockedPackages()
                )
                // 2. 20-20-20 Eye Break continuous screen-ON timer
                EyeBreakOverlayManager.onTick(this@AppBlockerAccessibilityService)
                // 3. Parental rules, daily limit, session timer & Child Mode enforcement
                enforceParentalRulesForPackage(currentForegroundPackage)
            } catch (_: Exception) {}
            handler.postDelayed(this, 1000)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        isServiceRunning = true
        Log.i(TAG, "AppBlockerAccessibilityService connected")
        if (!isScreenReceiverRegistered) {
            try {
                val filter = IntentFilter().apply {
                    addAction(Intent.ACTION_SCREEN_OFF)
                    addAction(Intent.ACTION_SCREEN_ON)
                }
                registerReceiver(screenStateReceiver, filter)
                isScreenReceiverRegistered = true
            } catch (e: Exception) {
                Log.w(TAG, "Could not register screen receiver: ${e.message}")
            }
        }
        handler.post(periodicCheckRunnable)
        if (ServiceHelper.isMonitoringEnabled(this)) {
            ServiceHelper.startAllSafely(this)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return

        val packageName = event.packageName?.toString()
        if (packageName.isNullOrEmpty()) return

        // Ignore transient system overlays (SystemUI, volume slider, notifications, BiometricPrompt,
        // permission dialogs, GMS, IME keyboards, toasts) so they NEVER overwrite foreground app
        // or false-kick the child back to KidsHubScreen.
        if (isTransientSystemPackage(packageName)) {
            return
        }

        currentForegroundPackage = packageName

        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED &&
            event.eventType != AccessibilityEvent.TYPE_WINDOWS_CHANGED
        ) {
            return
        }

        ScreenTimeTracker.onTick(this, packageName, getDynamicBlockedPackages())
        enforceParentalRulesForPackage(packageName)
    }

    private fun isTransientSystemPackage(packageName: String): Boolean {
        if (TRANSIENT_SYSTEM_PACKAGES.contains(packageName)) return true
        if (isEssentialInputMethodPackage(packageName)) return true
        val lower = packageName.lowercase()
        if (lower.contains("biometric") ||
            lower.contains("volume") ||
            lower.contains("toast") ||
            lower.contains("inputmethod") ||
            lower.contains("keyboard") ||
            lower.contains("permissioncontroller")
        ) {
            return true
        }
        return false
    }

    private fun enforceParentalRulesForPackage(currentPkg: String?) {
        val kidsModeActive = isKidsModeActive()
        val effectivePkg = if (!currentPkg.isNullOrEmpty()) {
            currentPkg
        } else if (kidsModeActive) {
            OWN_PACKAGE
        } else {
            return
        }

        // Never block ParentDashboardScreen / Settings while parent is authenticated inside our app
        if (effectivePkg == OWN_PACKAGE && ScheduleEvaluator.isParentAuthenticatedSession(this)) {
            if (ScheduleLockOverlayManager.isShowing) {
                ScheduleLockOverlayManager.dismiss()
            }
            return
        }

        // 1. Child Mode App Containment (redirect real non-whitelisted user apps back to KidsHubScreen)
        if (kidsModeActive &&
            effectivePkg != OWN_PACKAGE &&
            !isTransientSystemPackage(effectivePkg) &&
            !isPackageWhitelisted(effectivePkg)
        ) {
            launchPostureShieldKidMode()
            return
        }

        // 2. Enforce Minute-Accurate Schedule, Session Timer & Wall-Clock Daily Limit:
        //    - Inside Child Mode (BOTH our own app / KidsHubScreen / 4 offline modules AND YouTube Kids)
        //    - Inside external blocked apps (YouTube, YouTube Kids, Social Media, Games, etc.)
        val shouldCheckSchedule = when {
            kidsModeActive -> true
            effectivePkg == OWN_PACKAGE -> false
            else -> !isPackageTemporarilyUnlocked(effectivePkg) && getDynamicBlockedPackages().contains(effectivePkg)
        }

        if (!shouldCheckSchedule) {
            return
        }

        val blockResult = ScheduleEvaluator.evaluateScheduleBlock(this)
        if (blockResult != null) {
            showReliableScheduleLock(effectivePkg, blockResult)
        } else if (ScheduleLockOverlayManager.isShowing) {
            ScheduleLockOverlayManager.dismiss()
        }
    }

    private fun showReliableScheduleLock(blockedPackage: String, blockResult: ScheduleBlockResult) {
        val canDrawOverlays = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
        if (canDrawOverlays) {
            ScheduleLockOverlayManager.show(this, blockResult.reason, blockResult.windowLabel)
        } else {
            launchBlockerActivity(blockedPackage, blockResult.reason)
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
        if (packageName == "com.google.android.apps.youtube.kids") return true
        if (isEssentialInputMethodPackage(packageName)) return true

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

    private fun isEssentialInputMethodPackage(packageName: String): Boolean {
        // Allow only soft keyboards (IME) so parent can type the 4-digit PIN in the exit dialog
        if (packageName == "com.google.android.inputmethod.latin" ||
            packageName == "com.samsung.android.honeyboard" ||
            packageName == "com.android.inputmethod.latin"
        ) {
            return true
        }
        return try {
            val defaultIme = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
            !defaultIme.isNullOrEmpty() && defaultIme.startsWith("$packageName/")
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

            // 1. Preferred clean CSV list synced via MethodChannel (supports empty selection intentionally)
            if (prefs.contains("flutter.blocked_apps_csv")) {
                val csv = prefs.getString("flutter.blocked_apps_csv", "") ?: ""
                return csv.split(",").map { it.trim() }.filter { it.isNotEmpty() }.toSet()
            }

            // 2. Flutter SharedPreferences string list (supports both raw JSON and Flutter v2 base64 prefix)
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
            val flutterListPrefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBhIGxpc3Qu"
            val cleaned = when {
                raw.startsWith("$flutterListPrefix!") -> raw.removePrefix("$flutterListPrefix!")
                raw.startsWith(flutterListPrefix) -> raw.removePrefix(flutterListPrefix)
                else -> raw
            }.trim()

            if (cleaned.startsWith("[")) {
                cleaned.trim('[', ']')
                    .split(",")
                    .map { it.trim().trim('"') }
                    .filter { it.isNotEmpty() }
            } else if (cleaned.contains(",")) {
                cleaned.split(",").map { it.trim() }.filter { it.isNotEmpty() }
            } else {
                emptyList()
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun shouldBlockNow(): Boolean = ScheduleEvaluator.evaluateScheduleBlock(this) != null

    private fun getBlockReasonNow(): String? = ScheduleEvaluator.evaluateScheduleBlock(this)?.reason

    private fun launchBlockerActivity(blockedPackage: String, blockReason: String = "TIME_LIMIT") {
        try {
            val intent = Intent(this, BlockerActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra("blocked_package", blockedPackage)
                putExtra("block_reason", blockReason)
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
        ScreenTimeTracker.onScreenOff(this)
        EyeBreakOverlayManager.onScreenOff()
        if (isScreenReceiverRegistered) {
            try {
                unregisterReceiver(screenStateReceiver)
            } catch (_: Exception) {}
            isScreenReceiverRegistered = false
        }
        ScheduleLockOverlayManager.dismiss()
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
