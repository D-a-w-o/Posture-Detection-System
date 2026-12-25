package com.example.posture_monitor

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import android.speech.tts.TextToSpeech
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.core.app.NotificationCompat
import java.util.Locale

/**
 * 20-20-20 Eye Break Reminder manager & native WindowManager overlay.
 *
 * Tracks continuous screen-ON duration when `flutter.break_reminders_enabled` is true.
 * After [DEFAULT_BREAK_INTERVAL_SECONDS] (20 minutes, or `flutter.eye_break_interval_seconds`
 * if overridden for testing), displays a friendly 20-second "20-20-20 Eye Break — Look 20 feet away!"
 * overlay with offline TextToSpeech and live countdown, auto-dismissing after 20 seconds.
 * Shows a gentle "Skip Break" button when NOT in Child Mode.
 */
object EyeBreakOverlayManager {
    private const val TAG = "EyeBreakOverlay"
    private const val PREFS_NAME = "FlutterSharedPreferences"
    private const val KEY_BREAK_REMINDERS_ENABLED = "flutter.break_reminders_enabled"
    private const val KEY_BREAK_INTERVAL_OVERRIDE_SECS = "flutter.eye_break_interval_seconds"
    private const val BREAK_CHANNEL_ID = "eye_break_reminder_channel"
    private const val BREAK_NOTIFICATION_ID = 4102

    const val DEFAULT_BREAK_INTERVAL_SECONDS = 20 * 60L // 20 minutes continuous screen-ON
    const val BREAK_COUNTDOWN_SECONDS = 20
    private const val MAX_SINGLE_TICK_MS = 30_000L

    private val lock = Any()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var overlayView: View? = null
    private var countdownTextView: TextView? = null
    private var tts: TextToSpeech? = null
    private var ttsReady = false

    private var continuousScreenOnMs: Long = 0L
    private var lastTickElapsedMs: Long = -1L
    private var countdownRemainingSeconds: Int = BREAK_COUNTDOWN_SECONDS
    private var isCountdownRunning = false

    @Volatile
    var isShowing: Boolean = false
        private set

    @Volatile
    private var isScreenInteractiveCache: Boolean = true

    private val countdownRunnable = object : Runnable {
        override fun run() {
            if (!isShowing || !isCountdownRunning) return
            countdownRemainingSeconds -= 1
            if (countdownRemainingSeconds <= 0) {
                dismiss()
                return
            }
            countdownTextView?.text = "${countdownRemainingSeconds}s remaining"
            mainHandler.postDelayed(this, 1000L)
        }
    }

    fun isEnabled(context: Context): Boolean {
        return try {
            val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.getBoolean(KEY_BREAK_REMINDERS_ENABLED, true)
        } catch (_: Exception) {
            true
        }
    }

    fun getIntervalSeconds(context: Context): Long {
        return try {
            val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val overrideSecs = ScheduleEvaluator.getLongSafe(prefs, KEY_BREAK_INTERVAL_OVERRIDE_SECS, 0L)
            if (overrideSecs > 0L) overrideSecs else DEFAULT_BREAK_INTERVAL_SECONDS
        } catch (_: Exception) {
            DEFAULT_BREAK_INTERVAL_SECONDS
        }
    }

    fun setEnabled(context: Context, enabled: Boolean) {
        try {
            val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit().putBoolean(KEY_BREAK_REMINDERS_ENABLED, enabled).apply()
        } catch (e: Exception) {
            Log.e(TAG, "Error persisting break_reminders_enabled: ${e.message}")
        }
        synchronized(lock) {
            continuousScreenOnMs = 0L
            lastTickElapsedMs = -1L
        }
        if (!enabled) {
            dismiss()
        }
    }

    fun onScreenOff() {
        isScreenInteractiveCache = false
        synchronized(lock) {
            // Eyes rested while screen was OFF -> reset continuous screen-ON counter cleanly
            continuousScreenOnMs = 0L
            lastTickElapsedMs = -1L
        }
        dismiss()
    }

    fun onScreenOn() {
        isScreenInteractiveCache = true
        synchronized(lock) {
            continuousScreenOnMs = 0L
            lastTickElapsedMs = -1L
        }
    }

    fun onTick(context: Context) {
        val appCtx = context.applicationContext
        if (!isEnabled(appCtx)) {
            synchronized(lock) {
                continuousScreenOnMs = 0L
                lastTickElapsedMs = -1L
            }
            return
        }

        val screenOn = isScreenInteractive(appCtx)
        if (!screenOn) {
            synchronized(lock) {
                continuousScreenOnMs = 0L
                lastTickElapsedMs = -1L
            }
            return
        }

        // Pause counting while an overlay is showing or parent is configuring settings
        if (isShowing || ScheduleLockOverlayManager.isShowing || ScheduleEvaluator.isParentAuthenticatedSession(appCtx)) {
            synchronized(lock) {
                lastTickElapsedMs = -1L
            }
            return
        }

        val shouldTrigger: Boolean
        synchronized(lock) {
            val nowElapsed = SystemClock.elapsedRealtime()
            if (lastTickElapsedMs > 0L) {
                val delta = (nowElapsed - lastTickElapsedMs).coerceIn(0L, MAX_SINGLE_TICK_MS)
                continuousScreenOnMs += delta
            }
            lastTickElapsedMs = nowElapsed

            val targetMs = getIntervalSeconds(appCtx) * 1000L
            if (continuousScreenOnMs >= targetMs) {
                continuousScreenOnMs = 0L
                lastTickElapsedMs = -1L
                shouldTrigger = true
            } else {
                shouldTrigger = false
            }
        }

        if (shouldTrigger) {
            showBreakOverlay(appCtx, forceDemo = false)
        }
    }

    fun showBreakOverlay(context: Context, forceDemo: Boolean = false) {
        val appCtx = context.applicationContext
        if (!forceDemo && ScheduleLockOverlayManager.isShowing) {
            return
        }

        val canDrawOverlays = Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(appCtx)
        if (!canDrawOverlays) {
            postFallbackNotification(appCtx)
            return
        }

        mainHandler.post {
            try {
                if (isShowing) return@post
                if (!forceDemo && ScheduleLockOverlayManager.isShowing) return@post

                // Clear any posture overlay cleanly so overlays never stack
                PostureMonitoringService.dismissLockoutOverlayIfShowing()

                val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val isKidsMode = prefs.getBoolean("flutter.is_kids_mode_active", false) && !forceDemo
                val voiceEnabled = prefs.getBoolean("flutter.sound_alerts_enabled", true)

                countdownRemainingSeconds = BREAK_COUNTDOWN_SECONDS
                isCountdownRunning = true

                if (windowManager == null) {
                    windowManager = appCtx.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
                }
                val wm = windowManager ?: return@post

                val view = buildBreakOverlayView(appCtx, isKidsMode)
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

                wm.addView(view, params)
                overlayView = view
                isShowing = true

                if (voiceEnabled) {
                    speakBreakPromptOffline(appCtx)
                }

                mainHandler.removeCallbacks(countdownRunnable)
                mainHandler.postDelayed(countdownRunnable, 1000L)
            } catch (e: Exception) {
                Log.e(TAG, "Error showing 20-20-20 Eye Break overlay: ${e.message}", e)
            }
        }
    }

    fun dismiss() {
        mainHandler.post {
            try {
                isCountdownRunning = false
                mainHandler.removeCallbacks(countdownRunnable)
                val view = overlayView
                if (view != null && windowManager != null) {
                    windowManager?.removeView(view)
                }
            } catch (e: Exception) {
                Log.w(TAG, "Dismiss warning: ${e.message}")
            } finally {
                overlayView = null
                countdownTextView = null
                isShowing = false
                stopTts()
            }
        }
    }

    private fun isScreenInteractive(context: Context): Boolean {
        if (!isScreenInteractiveCache) return false
        return try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isInteractive ?: true
        } catch (_: Exception) {
            isScreenInteractiveCache
        }
    }

    private fun dp(context: Context, value: Int): Int {
        return (value * context.resources.displayMetrics.density).toInt()
    }

    private fun roundedBackground(bgHex: String, strokeHex: String, radiusDp: Float, context: Context): GradientDrawable {
        return GradientDrawable().apply {
            setColor(Color.parseColor(bgHex))
            setStroke(dp(context, 2), Color.parseColor(strokeHex))
            cornerRadius = radiusDp * context.resources.displayMetrics.density
        }
    }

    private fun buildBreakOverlayView(context: Context, isKidsMode: Boolean): View {
        val scrollView = object : ScrollView(context) {
            override fun dispatchKeyEvent(event: KeyEvent?): Boolean {
                if (event?.keyCode == KeyEvent.KEYCODE_BACK) {
                    if (!isKidsMode && event.action == KeyEvent.ACTION_UP) {
                        dismiss()
                    }
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }.apply {
            isFillViewport = true
            isFocusableInTouchMode = true
            setBackgroundColor(Color.parseColor("#F20B1320"))
            requestFocus()
        }

        val outer = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setPadding(dp(context, 22), dp(context, 28), dp(context, 22), dp(context, 28))
        }

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(context, 24), dp(context, 28), dp(context, 24), dp(context, 28))
            background = roundedBackground("#112031", "#10B981", 24f, context)
        }

        card.addView(TextView(context).apply {
            text = "👀"
            textSize = 62f
            gravity = Gravity.CENTER
        })

        card.addView(TextView(context).apply {
            text = "20-20-20 Eye Break"
            textSize = 23f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#2DD4BF"))
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 12), 0, dp(context, 8))
        })

        card.addView(TextView(context).apply {
            text = "Look 20 feet away for 20 seconds!"
            textSize = 16f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.WHITE)
            gravity = Gravity.CENTER
        })

        card.addView(TextView(context).apply {
            text = "Focus on a distant object across the room or outside a window to relax your eye muscles and prevent strain."
            textSize = 13f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = Gravity.CENTER
            setPadding(0, dp(context, 10), 0, dp(context, 20))
        })

        val countdownView = TextView(context).apply {
            text = "${countdownRemainingSeconds}s remaining"
            textSize = 22f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#10B981"))
            gravity = Gravity.CENTER
            setPadding(dp(context, 22), dp(context, 12), dp(context, 22), dp(context, 12))
            background = roundedBackground("#0B0F19", "#10B981", 16f, context)
        }
        countdownTextView = countdownView
        card.addView(
            countdownView,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply {
                bottomMargin = dp(context, 18)
            }
        )

        if (!isKidsMode) {
            val skipBtn = Button(context).apply {
                text = "Skip Break"
                textSize = 14f
                typeface = Typeface.DEFAULT_BOLD
                setTextColor(Color.parseColor("#CBD5E1"))
                background = roundedBackground("#1E293B", "#334155", 14f, context)
                setPadding(dp(context, 20), dp(context, 12), dp(context, 20), dp(context, 12))
                setOnClickListener { dismiss() }
            }
            card.addView(
                skipBtn,
                LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                )
            )
        } else {
            card.addView(TextView(context).apply {
                text = "Auto-resumes when the 20s countdown finishes"
                textSize = 12f
                setTextColor(Color.parseColor("#64748B"))
                gravity = Gravity.CENTER
            })
        }

        outer.addView(
            card,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )
        scrollView.addView(outer)
        return scrollView
    }

    private fun speakBreakPromptOffline(context: Context) {
        try {
            stopTts()
            val message = "Time for a 20 20 20 eye break. Look 20 feet away for 20 seconds to rest your eyes."
            tts = TextToSpeech(context.applicationContext) { status ->
                if (status == TextToSpeech.SUCCESS) {
                    ttsReady = true
                    try {
                        tts?.language = Locale.US
                        tts?.setSpeechRate(0.95f)
                        if (isShowing) {
                            tts?.speak(message, TextToSpeech.QUEUE_FLUSH, null, "eye_break_202020")
                        }
                    } catch (e: Exception) {
                        Log.w(TAG, "TTS speak error: ${e.message}")
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "TTS init error: ${e.message}")
        }
    }

    private fun stopTts() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {}
        tts = null
        ttsReady = false
    }

    private fun postFallbackNotification(context: Context) {
        try {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val channel = NotificationChannel(
                    BREAK_CHANNEL_ID,
                    "20-20-20 Eye Break Reminders",
                    NotificationManager.IMPORTANCE_HIGH
                )
                manager.createNotificationChannel(channel)
            }
            val notification = NotificationCompat.Builder(context, BREAK_CHANNEL_ID)
                .setContentTitle("👀 20-20-20 Eye Break")
                .setContentText("Look 20 feet away for 20 seconds to rest your eyes!")
                .setSmallIcon(android.R.drawable.ic_dialog_info)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .build()
            manager.notify(BREAK_NOTIFICATION_ID, notification)
        } catch (_: Exception) {}
    }
}
