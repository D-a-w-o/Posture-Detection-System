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
    private val checkPostureRunnable = object : Runnable {
        override fun run() {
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

        buildAndSetLayout()
        handler.post(checkPostureRunnable)
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        buildAndSetLayout()
    }

    private fun buildAndSetLayout() {
        val isLandscape = resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val isKidsMode = isKidsModeActive()

        val emojiText = if (isKidsMode) "🦁" else "🧘"
        val titleText = if (isKidsMode) "Sit Straight & Hold Screen Away!" else "Sit Up Straight & Maintain Safe Distance"
        val subText = if (isKidsMode)
            "PostureShield AI: Screen access is locked until you sit straight and hold device at a safe distance."
        else
            "PostureShield Ergonomic Protection: Incorrect posture or close screen distance detected. Straighten your posture to resume."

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
            text = if (isKidsMode) "I am Sitting Straight Now" else "I Have Corrected My Posture"
            setBackgroundColor(Color.parseColor("#2DD4BF"))
            setTextColor(Color.BLACK)
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            setOnClickListener {
                try {
                    PostureMonitoringService.resetLockoutState()
                } catch (_: Exception) {}
                finish()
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
