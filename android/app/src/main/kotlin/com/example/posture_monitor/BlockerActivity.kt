package com.example.posture_monitor

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

class BlockerActivity : Activity() {

    private val handler = Handler(Looper.getMainLooper())
    private var containerScrollView: ScrollView? = null
    private var blockedPackage: String? = null
    private var blockReason: String? = null

    private val checkPostureRunnable = object : Runnable {
        override fun run() {
            if (isScheduleOrLimitBlock()) {
                return
            }
            if (!isPostureLockoutActive()) {
                finish()
            } else {
                handler.postDelayed(this, 1000)
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        window.addFlags(
            WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_FULLSCREEN
        )

        extractIntentExtras(intent)
        buildAndSetLayout()
        if (!isScheduleOrLimitBlock()) {
            handler.post(checkPostureRunnable)
        }
    }

    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        handler.removeCallbacks(checkPostureRunnable)
        extractIntentExtras(intent)
        buildAndSetLayout()
        if (!isScheduleOrLimitBlock()) {
            handler.post(checkPostureRunnable)
        }
    }

    private fun extractIntentExtras(incomingIntent: Intent?) {
        blockedPackage = incomingIntent?.getStringExtra("blocked_package")
        blockReason = incomingIntent?.getStringExtra("block_reason")
    }

    private fun isScheduleOrLimitBlock(): Boolean {
        return !blockedPackage.isNullOrEmpty() || !blockReason.isNullOrEmpty()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Block back button from returning to the restricted app; route to MainActivity instead
        if (isScheduleOrLimitBlock()) {
            routeToMainActivity()
        }
    }

    private fun routeToMainActivity() {
        try {
            val mainIntent = Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
            }
            startActivity(mainIntent)
            finish()
        } catch (_: Exception) {
            finish()
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        buildAndSetLayout()
    }

    private fun buildAndSetLayout() {
        val isLandscape = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val isKidsMode = isKidsModeActive()
        val isAppBlock = isScheduleOrLimitBlock()

        val emojiText: String
        val titleText: String
        val subText: String
        val buttonText: String
        val buttonColor: String

        if (isAppBlock) {
            when (blockReason) {
                "SESSION_TIME_UP" -> {
                    emojiText = "⏳"
                    titleText = "Session Time's Up!"
                    subText = "PostureShield Parental Control: Your Child Mode session timer has finished. Ask a parent to extend or unlock."
                }
                "BEDTIME" -> {
                    emojiText = "🌙"
                    titleText = "Bedtime Lock Active"
                    subText = "PostureShield Parental Control: Screen time is locked during scheduled bedtime hours. Ask a parent to unlock in PostureShield Settings."
                }
                "ALLOWED_HOURS", "OUTSIDE_ALLOWED_HOURS" -> {
                    emojiText = "🔒"
                    titleText = "Outside Allowed Screen Hours"
                    subText = "PostureShield Parental Control: This app is only accessible during parent-approved hours."
                }
                else -> {
                    emojiText = "⏰"
                    titleText = "Daily Screen Time Limit Reached!"
                    subText = "PostureShield Parental Control: Today's allowed screen-time limit has finished. Ask a parent to unlock or adjust limits."
                }
            }
            buttonText = "Parent Unlock (Open PostureShield)"
            buttonColor = "#6366F1"
        } else {
            emojiText = if (isKidsMode) "🦁" else "🧘"
            titleText = if (isKidsMode) "Sit Straight & Hold Screen Away!" else "Sit Up Straight & Maintain Safe Distance"
            subText = if (isKidsMode)
                "PostureShield AI: Screen access is locked until you sit straight and hold device at a safe distance."
            else
                "PostureShield Ergonomic Protection: Incorrect posture or close screen distance detected. Straighten your posture to resume."
            buttonText = if (isKidsMode) "I am Sitting Straight Now" else "I Have Corrected My Posture"
            buttonColor = "#2DD4BF"
        }

        val emojiView = TextView(this).apply {
            text = emojiText
            textSize = if (isLandscape) 80f else 72f
            gravity = Gravity.CENTER
        }

        val titleView = TextView(this).apply {
            text = titleText
            textSize = if (isLandscape) 20f else 22f
            typeface = Typeface.DEFAULT_BOLD
            setTextColor(Color.parseColor("#FBBF24"))
            gravity = if (isLandscape) Gravity.START else Gravity.CENTER
            setPadding(0, if (isLandscape) 0 else 24, 0, 12)
        }

        val subtitleView = TextView(this).apply {
            text = subText
            textSize = 13f
            setTextColor(Color.parseColor("#94A3B8"))
            gravity = if (isLandscape) Gravity.START else Gravity.CENTER
            setPadding(0, 0, 0, 24)
        }

        val actionBtn = Button(this).apply {
            text = buttonText
            setBackgroundColor(Color.parseColor(buttonColor))
            setTextColor(if (isAppBlock) Color.WHITE else Color.BLACK)
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            visibility = if (!isAppBlock && isKidsMode) android.view.View.GONE else android.view.View.VISIBLE
            setOnClickListener {
                if (isAppBlock) {
                    routeToMainActivity()
                } else {
                    try {
                        PostureMonitoringService.resetLockoutState()
                    } catch (_: Exception) {}
                    finish()
                }
            }
        }

        val mainLayout = LinearLayout(this).apply {
            setBackgroundColor(Color.parseColor("#0F172A"))
            if (isLandscape) {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                setPadding(48, 32, 48, 32)

                addView(emojiView, LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply {
                    rightMargin = 48
                })

                val rightColumn = LinearLayout(this@BlockerActivity).apply {
                    orientation = LinearLayout.VERTICAL
                    gravity = Gravity.CENTER_VERTICAL
                    addView(titleView)
                    addView(subtitleView)
                    addView(actionBtn)
                }
                addView(rightColumn, LinearLayout.LayoutParams(
                    0,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    1.0f
                ))
            } else {
                orientation = LinearLayout.VERTICAL
                gravity = Gravity.CENTER
                setPadding(48, 48, 48, 48)

                addView(emojiView)
                addView(titleView)
                addView(subtitleView)
                addView(actionBtn)
            }
        }

        val scrollView = ScrollView(this).apply {
            isFillViewport = true
            setBackgroundColor(Color.parseColor("#0F172A"))
            addView(mainLayout)
        }

        containerScrollView = scrollView
        setContentView(scrollView)
    }

    private fun isPostureLockoutActive(): Boolean {
        return try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.is_locked_out", false)
        } catch (e: Exception) {
            false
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

    override fun onDestroy() {
        super.onDestroy()
        handler.removeCallbacks(checkPostureRunnable)
    }
}
