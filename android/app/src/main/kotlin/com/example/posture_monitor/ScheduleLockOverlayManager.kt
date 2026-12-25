package com.example.posture_monitor

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.security.MessageDigest

object ScheduleLockOverlayManager {
    private const val TAG = "ScheduleLockOverlay"
    private const val MAX_PIN_ATTEMPTS = 5
    private const val PIN_LOCKOUT_COOLDOWN_SECONDS = 30L

    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var overlayView: View? = null

    @Volatile
    var isShowing: Boolean = false
        private set

    @Volatile
    private var currentReason: String = ""

    @Volatile
    private var currentWindowLabel: String = ""

    private enum class OverlayMode {
        LOCK_INFO,
        PIN_KEYPAD,
        UNLOCK_ACTIONS
    }

    private var currentMode: OverlayMode = OverlayMode.LOCK_INFO
    private var enteredPin: String = ""
    private var pinFeedbackMessage: String = ""
    private var pinFeedbackColor: Int = Color.parseColor("#94A3B8")

    fun show(context: Context, reason: String, windowLabel: String) {
        val appCtx = context.applicationContext
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(appCtx)) {
            Log.w(TAG, "Overlay permission not granted; cannot display ScheduleLockOverlay")
            return
        }

        mainHandler.post {
            try {
                // If already showing with the same reason and parent is interacting with keypad/actions, don't disrupt
                if (overlayView != null && currentReason == reason &&
                    (currentMode != OverlayMode.LOCK_INFO || currentWindowLabel == windowLabel)
                ) {
                    return@post
                }

                // Clear any posture or eye-break overlay cleanly so WindowManager views never collide
                PostureMonitoringService.dismissLockoutOverlayIfShowing()
                EyeBreakOverlayManager.dismiss()

                currentReason = reason
                currentWindowLabel = windowLabel
                currentMode = OverlayMode.LOCK_INFO
                enteredPin = ""
                pinFeedbackMessage = ""
                pinFeedbackColor = Color.parseColor("#94A3B8")

                removeExistingViewSync()
                renderOverlaySync(appCtx)
            } catch (e: Exception) {
                Log.e(TAG, "Error showing ScheduleLockOverlay: ${e.message}", e)
            }
        }
    }

    fun dismiss() {
        mainHandler.post {
            try {
                removeExistingViewSync()
                currentReason = ""
                currentWindowLabel = ""
                currentMode = OverlayMode.LOCK_INFO
                enteredPin = ""
                pinFeedbackMessage = ""
            } catch (e: Exception) {
                Log.e(TAG, "Error dismissing ScheduleLockOverlay: ${e.message}", e)
            }
        }
    }

    private fun removeExistingViewSync() {
        try {
            val view = overlayView
            if (view != null && windowManager != null) {
                windowManager?.removeView(view)
            }
        } catch (e: Exception) {
            Log.w(TAG, "removeView warning: ${e.message}")
        } finally {
            overlayView = null
            isShowing = false
        }
    }

    private fun renderOverlaySync(context: Context) {
        if (windowManager == null) {
            windowManager = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
        }
        val wm = windowManager ?: return

        val rootContainer = buildOverlayView(context)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_FULLSCREEN or
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            PixelFormat.TRANSLUCENT
        )

        wm.addView(rootContainer, params)
        overlayView = rootContainer
        isShowing = true
    }

    private fun refreshOverlayContent(context: Context) {
        mainHandler.post {
            if (overlayView == null) return@post
            try {
                removeExistingViewSync()
                renderOverlaySync(context)
            } catch (e: Exception) {
                Log.e(TAG, "Error refreshing overlay content: ${e.message}", e)
            }
        }
    }

    private fun dp(context: Context, value: Int): Int {
        return (value * context.resources.displayMetrics.density).toInt()
    }

    private fun roundedCardBackground(bgColorHex: String, strokeColorHex: String, radiusDp: Float, context: Context): GradientDrawable {
        return GradientDrawable().apply {
            setColor(Color.parseColor(bgColorHex))
            setStroke(dp(context, 2), Color.parseColor(strokeColorHex))
            cornerRadius = radiusDp * context.resources.displayMetrics.density
        }
    }

    private fun buildOverlayView(context: Context): View {
        val scrollView = object : ScrollView(context) {
            override fun dispatchKeyEvent(event: KeyEvent?): Boolean {
                // Swallow Back button so child cannot dismiss the schedule lock overlay
                if (event?.keyCode == KeyEvent.KEYCODE_BACK) {
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }.apply {
            isFillViewport = true
            isFocusableInTouchMode = true
            setBackgroundColor(Color.parseColor("#F50B0F19"))
            requestFocus()
        }

        val outerWrapper = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(context, 20), dp(context, 24), dp(context, 20), dp(context, 24))
        }

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(context, 22), dp(context, 24), dp(context, 22), dp(context, 24))
            background = roundedCardBackground("#151D2A", "#6366F1", 24f, context)
        }

        when (currentMode) {
            OverlayMode.LOCK_INFO -> buildLockInfoContent(context, card)
            OverlayMode.PIN_KEYPAD -> buildPinKeypadContent(context, card)
            OverlayMode.UNLOCK_ACTIONS -> buildUnlockActionsContent(context, card)
        }

        outerWrapper.addView(
            card,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
        scrollView.addView(outerWrapper)
        return scrollView
    }

    private fun buildLockInfoContent(context: Context, card: LinearLayout) {
        val (emoji, title, subtitle) = when (currentReason) {
            ScheduleEvaluator.REASON_SESSION_TIME_UP -> Triple(
                "⏳",
                "Session Time's Up!",
                "Your Child Mode session countdown has ended. Ask a parent to extend or unlock."
            )
            ScheduleEvaluator.REASON_BEDTIME -> Triple(
                "🌙",
                "Bedtime Lock Active",
                "Screen time is paused during scheduled bedtime hours. Time to rest!"
            )
            ScheduleEvaluator.REASON_OUTSIDE_ALLOWED_HOURS -> Triple(
                "🔒",
                "Outside Allowed Screen Hours",
                "This device is outside parent-approved screen hours right now."
            )
            ScheduleEvaluator.REASON_DAILY_TIME_LIMIT,
            ScheduleEvaluator.REASON_TIME_LIMIT -> Triple(
                "⏰",
                "Daily Screen Time Limit Reached!",
                "Today's screen time allowance is complete. Ask a parent to extend or reset today's usage."
            )
            else -> Triple(
                "⏰",
                "Screen Time Limit Reached!",
                "Screen access is paused. Ask a parent to unlock or extend."
            )
        }

        card.addView(TextView(context).apply {
            text = emoji
            textSize = 60f
            gravity = Gravity.CENTER
        })

        card.addView(TextView(context).apply {
            text = title
            textSize = 21f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#FBBF24"))
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 12), 0, dp(context, 8))
        })

        if (currentWindowLabel.isNotEmpty()) {
            card.addView(TextView(context).apply {
                text = currentWindowLabel
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(Color.parseColor("#38BDF8"))
                gravity = Gravity.CENTER
                setPadding(dp(context, 14), dp(context, 8), dp(context, 14), dp(context, 8))
                background = roundedCardBackground("#0B0F19", "#263346", 12f, context)
            })
        }

        card.addView(TextView(context).apply {
            text = subtitle
            textSize = 13f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 14), 0, dp(context, 22))
        })

        val unlockBtn = Button(context).apply {
            text = "🔑 Parent Unlock"
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            background = roundedCardBackground("#6366F1", "#818CF8", 14f, context)
            setPadding(dp(context, 20), dp(context, 14), dp(context, 20), dp(context, 14))
            setOnClickListener {
                currentMode = OverlayMode.PIN_KEYPAD
                enteredPin = ""
                val remaining = getPinLockoutRemainingSeconds(context)
                if (remaining > 0) {
                    pinFeedbackMessage = "PIN locked! Wait $remaining seconds."
                    pinFeedbackColor = Color.parseColor("#EF4444")
                } else {
                    pinFeedbackMessage = "Enter 4-digit Parent PIN"
                    pinFeedbackColor = Color.parseColor("#94A3B8")
                }
                refreshOverlayContent(context)
            }
        }
        card.addView(
            unlockBtn,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
    }

    private fun buildPinKeypadContent(context: Context, card: LinearLayout) {
        card.addView(TextView(context).apply {
            text = "🛡️ Parent PIN Verification"
            textSize = 19f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        })

        card.addView(TextView(context).apply {
            text = if (pinFeedbackMessage.isNotEmpty()) pinFeedbackMessage else "Enter 4-digit Parent PIN"
            textSize = 13f
            setTextColor(pinFeedbackColor)
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 8), 0, dp(context, 14))
        })

        // 4-dot PIN display box
        val dotsText = buildString {
            for (i in 0 until 4) {
                append(if (i < enteredPin.length) "● " else "○ ")
            }
        }.trim()

        card.addView(TextView(context).apply {
            text = dotsText
            textSize = 28f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#2DD4BF"))
            gravity = Gravity.CENTER
            setPadding(dp(context, 20), dp(context, 10), dp(context, 20), dp(context, 10))
            background = roundedCardBackground("#0B0F19", "#263346", 14f, context)
        }, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT
        ).apply {
            bottomMargin = dp(context, 14)
        })

        // Built-in 0-9 Numeric Keypad (No soft keyboard needed inside overlay)
        val rows = listOf(
            listOf("1", "2", "3"),
            listOf("4", "5", "6"),
            listOf("7", "8", "9"),
            listOf("CLR", "0", "⌫")
        )

        for (rowKeys in rows) {
            val rowLayout = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
            }
            for (key in rowKeys) {
                val keyBtn = Button(context).apply {
                    text = key
                    textSize = if (key == "CLR") 13f else 18f
                    typeface = Typeface.DEFAULT_BOLD
                    setTextColor(Color.WHITE)
                    background = roundedCardBackground(
                        if (key == "CLR" || key == "⌫") "#1E293B" else "#0F172A",
                        "#334155",
                        12f,
                        context
                    )
                    setOnClickListener {
                        when (key) {
                            "CLR" -> {
                                enteredPin = ""
                                refreshOverlayContent(context)
                            }
                            "⌫" -> {
                                if (enteredPin.isNotEmpty()) {
                                    enteredPin = enteredPin.dropLast(1)
                                    refreshOverlayContent(context)
                                }
                            }
                            else -> {
                                if (enteredPin.length < 4) {
                                    enteredPin += key
                                    if (enteredPin.length == 4) {
                                        handlePinSubmission(context)
                                    } else {
                                        refreshOverlayContent(context)
                                    }
                                }
                            }
                        }
                    }
                }
                rowLayout.addView(
                    keyBtn,
                    LinearLayout.LayoutParams(0, dp(context, 50), 1f).apply {
                        setMargins(dp(context, 5), dp(context, 5), dp(context, 5), dp(context, 5))
                    }
                )
            }
            card.addView(
                rowLayout,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
        }

        val footerRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 12), 0, 0)
        }

        val backBtn = Button(context).apply {
            text = "Back"
            textSize = 14f
            setTextColor(Color.parseColor("#CBD5E1"))
            background = roundedCardBackground("#1E293B", "#334155", 12f, context)
            setOnClickListener {
                currentMode = OverlayMode.LOCK_INFO
                enteredPin = ""
                refreshOverlayContent(context)
            }
        }
        val verifyBtn = Button(context).apply {
            text = "Verify PIN"
            textSize = 14f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.BLACK)
            background = roundedCardBackground("#2DD4BF", "#10B981", 12f, context)
            setOnClickListener { handlePinSubmission(context) }
        }

        footerRow.addView(backBtn, LinearLayout.LayoutParams(0, dp(context, 46), 1f).apply { rightMargin = dp(context, 6) })
        footerRow.addView(verifyBtn, LinearLayout.LayoutParams(0, dp(context, 46), 1f).apply { leftMargin = dp(context, 6) })
        card.addView(
            footerRow,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
    }

    private fun buildUnlockActionsContent(context: Context, card: LinearLayout) {
        val isSessionTimeUp = currentReason == ScheduleEvaluator.REASON_SESSION_TIME_UP
        val isDailyLimit = currentReason == ScheduleEvaluator.REASON_DAILY_TIME_LIMIT ||
            currentReason == ScheduleEvaluator.REASON_TIME_LIMIT

        card.addView(TextView(context).apply {
            text = "✅ Parent Verified"
            textSize = 21f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#10B981"))
            gravity = Gravity.CENTER
        })

        card.addView(TextView(context).apply {
            text = "Choose how you want to proceed:"
            textSize = 13f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 6), 0, dp(context, 18))
        })

        val extend15Btn = Button(context).apply {
            text = if (isSessionTimeUp) "⏱️ +15 min Session" else "⏱️ +15 min Override"
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.BLACK)
            background = roundedCardBackground("#2DD4BF", "#10B981", 14f, context)
            setOnClickListener {
                if (isSessionTimeUp) {
                    extendChildSession(context, 15)
                } else {
                    grantScheduleOverride(context, 15)
                }
                dismiss()
            }
        }
        card.addView(extend15Btn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            dp(context, 50)
        ).apply { bottomMargin = dp(context, 10) })

        val extend30Btn = Button(context).apply {
            text = if (isSessionTimeUp) "⏱️ +30 min Session" else "⏱️ +30 min Override"
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.BLACK)
            background = roundedCardBackground("#FBBF24", "#F59E0B", 14f, context)
            setOnClickListener {
                if (isSessionTimeUp) {
                    extendChildSession(context, 30)
                } else {
                    grantScheduleOverride(context, 30)
                }
                dismiss()
            }
        }
        card.addView(extend30Btn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            dp(context, 50)
        ).apply { bottomMargin = dp(context, 10) })

        if (isDailyLimit) {
            val resetUsageBtn = Button(context).apply {
                text = "🔄 Reset Today's Usage & Unlock"
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(Color.WHITE)
                background = roundedCardBackground("#0EA5E9", "#38BDF8", 14f, context)
                setOnClickListener {
                    ScreenTimeTracker.resetTodayUsage(context)
                    dismiss()
                }
            }
            card.addView(resetUsageBtn, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(context, 50)
            ).apply { bottomMargin = dp(context, 10) })
        } else if (isSessionTimeUp) {
            val unlockSessionBtn = Button(context).apply {
                text = "🔓 Reset / Unlock Session Timer"
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(Color.WHITE)
                background = roundedCardBackground("#0EA5E9", "#38BDF8", 14f, context)
                setOnClickListener {
                    clearChildSessionTimer(context)
                    dismiss()
                }
            }
            card.addView(unlockSessionBtn, LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                dp(context, 50)
            ).apply { bottomMargin = dp(context, 10) })
        }

        val openParentBtn = Button(context).apply {
            text = "🛡️ Exit Child Mode / Open Parent Dashboard"
            textSize = 14f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            background = roundedCardBackground("#6366F1", "#818CF8", 14f, context)
            setOnClickListener {
                exitChildModeAndOpenParentDashboard(context)
            }
        }
        card.addView(openParentBtn, LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            dp(context, 52)
        ))
    }

    private fun handlePinSubmission(context: Context) {
        val remaining = getPinLockoutRemainingSeconds(context)
        if (remaining > 0) {
            enteredPin = ""
            pinFeedbackMessage = "Too many wrong attempts! Wait $remaining seconds."
            pinFeedbackColor = Color.parseColor("#EF4444")
            refreshOverlayContent(context)
            return
        }

        if (enteredPin.length != 4) {
            pinFeedbackMessage = "Please enter all 4 digits."
            pinFeedbackColor = Color.parseColor("#F59E0B")
            refreshOverlayContent(context)
            return
        }

        if (verifyPinOffline(context, enteredPin)) {
            enteredPin = ""
            currentMode = OverlayMode.UNLOCK_ACTIONS
            refreshOverlayContent(context)
        } else {
            enteredPin = ""
            val newCooldown = getPinLockoutRemainingSeconds(context)
            pinFeedbackMessage = if (newCooldown > 0) {
                "Too many failed attempts! Locked for $newCooldown seconds."
            } else {
                "Incorrect Parent PIN! Try again."
            }
            pinFeedbackColor = Color.parseColor("#EF4444")
            refreshOverlayContent(context)
        }
    }

    private fun getPinLockoutRemainingSeconds(context: Context): Long {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val lockoutUntilMs = ScheduleEvaluator.getLongSafe(prefs, "flutter.pin_lockout_until_ms", 0L)
            val nowMs = System.currentTimeMillis()
            if (lockoutUntilMs > nowMs) {
                ((lockoutUntilMs - nowMs) + 999L) / 1000L
            } else {
                0L
            }
        } catch (_: Exception) {
            0L
        }
    }

    private fun verifyPinOffline(context: Context, inputPin: String): Boolean {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val storedHash = prefs.getString("flutter.parent_pin_hash_sync", null)
            val storedSalt = prefs.getString("flutter.parent_pin_salt_sync", null)
            val isConfigured = prefs.getBoolean("flutter.parent_pin_configured", false)

            val isValid = if (!storedHash.isNullOrEmpty() && !storedSalt.isNullOrEmpty()) {
                computeSaltedSha256(inputPin.trim(), storedSalt) == storedHash
            } else if (!isConfigured) {
                // First-install before PIN setup matches default '1234'
                inputPin.trim() == "1234"
            } else {
                false
            }

            if (isValid) {
                prefs.edit()
                    .putLong("flutter.pin_failed_attempts", 0L)
                    .remove("flutter.pin_lockout_until_ms")
                    .apply()
                true
            } else {
                val attempts = ScheduleEvaluator.getIntSafe(prefs, "flutter.pin_failed_attempts", 0) + 1
                if (attempts >= MAX_PIN_ATTEMPTS) {
                    val lockoutUntil = System.currentTimeMillis() + (PIN_LOCKOUT_COOLDOWN_SECONDS * 1000L)
                    prefs.edit()
                        .putLong("flutter.pin_lockout_until_ms", lockoutUntil)
                        .putLong("flutter.pin_failed_attempts", 0L)
                        .apply()
                } else {
                    prefs.edit()
                        .putLong("flutter.pin_failed_attempts", attempts.toLong())
                        .apply()
                }
                false
            }
        } catch (e: Exception) {
            Log.e(TAG, "Error verifying PIN offline: ${e.message}", e)
            false
        }
    }

    private fun computeSaltedSha256(pin: String, salt: String): String {
        val digest = MessageDigest.getInstance("SHA-256")
        val bytes = digest.digest("$salt:$pin:PostureShield_v2".toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it) }
    }

    private fun grantScheduleOverride(context: Context, minutes: Int) {
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val untilMs = System.currentTimeMillis() + (minutes * 60_000L)
            prefs.edit()
                .putLong("flutter.schedule_override_until_epoch_ms", untilMs)
                .apply()
            Log.i(TAG, "Granted $minutes-minute schedule override until $untilMs")
        } catch (e: Exception) {
            Log.e(TAG, "Error granting schedule override: ${e.message}")
        }
    }

    private fun extendChildSession(context: Context, minutes: Int) {
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val untilMs = System.currentTimeMillis() + (minutes * 60_000L)
            val existingOverride = ScheduleEvaluator.getLongSafe(
                prefs,
                "flutter.schedule_override_until_epoch_ms",
                0L
            )
            val editor = prefs.edit()
                .putLong("flutter.child_session_end_epoch_ms", untilMs)
            if (existingOverride < untilMs) {
                editor.putLong("flutter.schedule_override_until_epoch_ms", untilMs)
            }
            editor.apply()
            Log.i(TAG, "Extended Child Session timer by $minutes mins until $untilMs")
        } catch (e: Exception) {
            Log.e(TAG, "Error extending child session: ${e.message}")
        }
    }

    private fun clearChildSessionTimer(context: Context) {
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putLong("flutter.child_session_end_epoch_ms", 0L)
                .apply()
            Log.i(TAG, "Cleared Child Session timer")
        } catch (e: Exception) {
            Log.e(TAG, "Error clearing child session timer: ${e.message}")
        }
    }

    private fun exitChildModeAndOpenParentDashboard(context: Context) {
        try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.edit()
                .putBoolean("flutter.is_kids_mode_active", false)
                .putLong("flutter.child_session_end_epoch_ms", 0L)
                .putBoolean("flutter.parent_authenticated_session", true)
                .putBoolean("flutter.open_parent_dashboard_pending", true)
                .apply()
            ScreenTimeTracker.onParentSessionChanged(context, true)
        } catch (e: Exception) {
            Log.e(TAG, "Error updating prefs for Parent Dashboard exit: ${e.message}")
        }

        dismiss()

        try {
            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            context.startActivity(intent)
        } catch (e: Exception) {
            Log.e(TAG, "Error launching MainActivity for Parent Dashboard: ${e.message}")
        }
    }
}
