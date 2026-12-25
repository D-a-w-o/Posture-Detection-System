package com.example.posture_monitor

import android.content.Context
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Wall-clock daily active child screen-time tracker.
 *
 * Counts elapsed seconds via [SystemClock.elapsedRealtime] (completely independent of ML Kit face
 * detection or camera lighting) whenever:
 *  a) Screen is ON ([PowerManager.isInteractive] == true and not screen-off), AND
 *  b) Parent is NOT authenticated inside ParentDashboardScreen / SettingsScreen, AND
 *  c) ScheduleLockOverlayManager is NOT currently blocking the screen, AND
 *  d) Either Child Mode is active (`is_kids_mode_active == true`) OR a monitored/blocked app is foreground.
 *
 * Persists `flutter.child_used_seconds_<YYYY-MM-DD>` every 15 seconds, on pause transitions,
 * on ACTION_SCREEN_OFF, and resets cleanly on calendar date rollover.
 */
object ScreenTimeTracker {
    private const val TAG = "ScreenTimeTracker"
    private const val PREFS_NAME = "FlutterSharedPreferences"
    private const val OWN_PACKAGE = "com.example.posture_monitor"
    private const val KEY_USED_SECONDS_PREFIX = "flutter.child_used_seconds_"
    private const val PERSIST_INTERVAL_MS = 15_000L
    private const val MAX_SINGLE_TICK_MS = 30_000L

    private val lock = Any()
    private var initializedDate: String? = null
    private var accumulatedSecondsToday: Long = 0L
    private var remainderMs: Long = 0L
    private var lastElapsedMs: Long = -1L
    private var lastPersistElapsedMs: Long = -1L
    private var wasCounting: Boolean = false

    @Volatile
    private var isScreenInteractiveCache: Boolean = true

    fun todayDateKey(nowMs: Long = System.currentTimeMillis()): String {
        return SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(nowMs))
    }

    fun usedSecondsKeyForDate(dateKey: String): String = "$KEY_USED_SECONDS_PREFIX$dateKey"

    private fun isScreenInteractive(context: Context): Boolean {
        if (!isScreenInteractiveCache) return false
        return try {
            val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            pm?.isInteractive ?: true
        } catch (_: Exception) {
            isScreenInteractiveCache
        }
    }

    private fun ensureLoadedForTodayLocked(context: Context) {
        val today = todayDateKey()
        if (initializedDate == today) return

        val appCtx = context.applicationContext
        val prefs = appCtx.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

        // Flush previous day's total before rolling over to a new calendar date
        val prevDate = initializedDate
        if (prevDate != null) {
            try {
                prefs.edit()
                    .putLong(usedSecondsKeyForDate(prevDate), accumulatedSecondsToday)
                    .apply()
            } catch (e: Exception) {
                Log.w(TAG, "Failed flushing previous day's usage ($prevDate): ${e.message}")
            }
        }

        accumulatedSecondsToday = ScheduleEvaluator.getLongSafe(
            prefs,
            usedSecondsKeyForDate(today),
            0L
        ).coerceAtLeast(0L)
        remainderMs = 0L
        initializedDate = today
        lastPersistElapsedMs = SystemClock.elapsedRealtime()
        Log.i(TAG, "Loaded child screen-time for $today: ${accumulatedSecondsToday}s")
    }

    private fun advanceElapsedLocked(nowElapsed: Long) {
        if (lastElapsedMs <= 0L) return
        val deltaMs = (nowElapsed - lastElapsedMs).coerceIn(0L, MAX_SINGLE_TICK_MS)
        if (deltaMs > 0L) {
            remainderMs += deltaMs
            val wholeSecs = remainderMs / 1000L
            if (wholeSecs > 0L) {
                accumulatedSecondsToday += wholeSecs
                remainderMs %= 1000L
            }
        }
        lastElapsedMs = nowElapsed
    }

    private fun persistLocked(context: Context, nowElapsed: Long) {
        val date = initializedDate ?: todayDateKey()
        try {
            val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            prefs.edit()
                .putLong(usedSecondsKeyForDate(date), accumulatedSecondsToday)
                .apply()
            lastPersistElapsedMs = nowElapsed
        } catch (e: Exception) {
            Log.e(TAG, "Error persisting child_used_seconds_$date: ${e.message}")
        }
    }

    private fun shouldCountNow(
        context: Context,
        foregroundPackage: String?,
        blockedPackages: Set<String>
    ): Boolean {
        if (!isScreenInteractive(context)) return false
        if (ScheduleEvaluator.isParentAuthenticatedSession(context)) return false
        if (ScheduleLockOverlayManager.isShowing) return false

        val prefs = context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val isKidsMode = prefs.getBoolean("flutter.is_kids_mode_active", false)
        if (isKidsMode) return true

        if (!foregroundPackage.isNullOrEmpty() && foregroundPackage != OWN_PACKAGE) {
            return blockedPackages.contains(foregroundPackage)
        }
        return false
    }

    fun onTick(
        context: Context,
        foregroundPackage: String?,
        blockedPackages: Set<String>
    ): Long {
        synchronized(lock) {
            ensureLoadedForTodayLocked(context)
            val nowElapsed = SystemClock.elapsedRealtime()
            val shouldCount = shouldCountNow(context, foregroundPackage, blockedPackages)

            if (wasCounting) {
                advanceElapsedLocked(nowElapsed)
            }

            if (shouldCount) {
                if (!wasCounting) {
                    lastElapsedMs = nowElapsed
                }
                wasCounting = true
                if (lastPersistElapsedMs < 0L || (nowElapsed - lastPersistElapsedMs) >= PERSIST_INTERVAL_MS) {
                    persistLocked(context, nowElapsed)
                }
            } else {
                if (wasCounting) {
                    persistLocked(context, nowElapsed)
                }
                wasCounting = false
                lastElapsedMs = -1L
            }

            return accumulatedSecondsToday
        }
    }

    fun onScreenOff(context: Context) {
        isScreenInteractiveCache = false
        synchronized(lock) {
            ensureLoadedForTodayLocked(context)
            val nowElapsed = SystemClock.elapsedRealtime()
            if (wasCounting) {
                advanceElapsedLocked(nowElapsed)
            }
            wasCounting = false
            lastElapsedMs = -1L
            persistLocked(context, nowElapsed)
            Log.i(TAG, "Screen OFF: paused and persisted ${accumulatedSecondsToday}s for $initializedDate")
        }
    }

    fun onScreenOn(context: Context) {
        isScreenInteractiveCache = true
        synchronized(lock) {
            ensureLoadedForTodayLocked(context)
            // Keep wasCounting = false so next tick starts fresh without counting screen-off duration
            wasCounting = false
            lastElapsedMs = -1L
        }
    }

    fun onParentSessionChanged(context: Context, active: Boolean) {
        synchronized(lock) {
            ensureLoadedForTodayLocked(context)
            val nowElapsed = SystemClock.elapsedRealtime()
            if (active) {
                if (wasCounting) {
                    advanceElapsedLocked(nowElapsed)
                    persistLocked(context, nowElapsed)
                }
                wasCounting = false
                lastElapsedMs = -1L
            }
        }
    }

    fun getTodayUsedSeconds(context: Context): Long {
        synchronized(lock) {
            ensureLoadedForTodayLocked(context)
            if (wasCounting && lastElapsedMs > 0L && isScreenInteractive(context) &&
                !ScheduleEvaluator.isParentAuthenticatedSession(context) &&
                !ScheduleLockOverlayManager.isShowing
            ) {
                advanceElapsedLocked(SystemClock.elapsedRealtime())
            }
            return accumulatedSecondsToday
        }
    }

    fun resetTodayUsage(context: Context) {
        synchronized(lock) {
            val today = todayDateKey()
            initializedDate = today
            accumulatedSecondsToday = 0L
            remainderMs = 0L
            val nowElapsed = SystemClock.elapsedRealtime()
            lastElapsedMs = if (wasCounting) nowElapsed else -1L
            persistLocked(context, nowElapsed)
            Log.i(TAG, "Reset today's child screen-time usage ($today) to 0s")
        }

        // Immediately clear any active daily-limit lock if no other restriction applies
        if (ScheduleLockOverlayManager.isShowing &&
            ScheduleEvaluator.evaluateScheduleBlock(context) == null
        ) {
            ScheduleLockOverlayManager.dismiss()
        }
    }
}
