package com.example.posture_monitor

import android.content.Context
import android.content.SharedPreferences
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

data class ScheduleBlockResult(
    val reason: String,
    val windowLabel: String
)

object ScheduleEvaluator {

    const val REASON_DAILY_TIME_LIMIT = "DAILY_TIME_LIMIT"
    const val REASON_TIME_LIMIT = "TIME_LIMIT"
    const val REASON_SESSION_TIME_UP = "SESSION_TIME_UP"
    const val REASON_BEDTIME = "BEDTIME"
    const val REASON_OUTSIDE_ALLOWED_HOURS = "OUTSIDE_ALLOWED_HOURS"

    fun isTimeInRange(currentTotalMins: Int, startTotalMins: Int, endTotalMins: Int): Boolean {
        if (startTotalMins == endTotalMins) return false
        return if (startTotalMins < endTotalMins) {
            currentTotalMins in startTotalMins until endTotalMins
        } else {
            // Overnight wrap-around (e.g., 21:30 -> 07:00)
            currentTotalMins >= startTotalMins || currentTotalMins < endTotalMins
        }
    }

    fun isOutsideAllowedWindow(currentTotalMins: Int, startTotalMins: Int, endTotalMins: Int): Boolean {
        if (startTotalMins == endTotalMins) return false
        return !isTimeInRange(currentTotalMins, startTotalMins, endTotalMins)
    }

    fun formatTotalMinutes(totalMins: Int): String {
        val normalized = ((totalMins % 1440) + 1440) % 1440
        val hour24 = normalized / 60
        val minute = normalized % 60
        val period = if (hour24 >= 12) "PM" else "AM"
        val hour12 = when {
            hour24 == 0 -> 12
            hour24 > 12 -> hour24 - 12
            else -> hour24
        }
        val minStr = minute.toString().padLeftZero(2)
        return "$hour12:$minStr $period"
    }

    private fun String.padLeftZero(length: Int): String = padStart(length, '0')

    fun getIntSafe(prefs: SharedPreferences, key: String, defaultVal: Int): Int {
        return try {
            (prefs.all[key] as? Number)?.toInt() ?: defaultVal
        } catch (_: Exception) {
            defaultVal
        }
    }

    fun getLongSafe(prefs: SharedPreferences, key: String, defaultVal: Long): Long {
        return try {
            (prefs.all[key] as? Number)?.toLong() ?: defaultVal
        } catch (_: Exception) {
            defaultVal
        }
    }

    fun hasActiveOverride(prefs: SharedPreferences, nowMs: Long = System.currentTimeMillis()): Boolean {
        val overrideUntilMs = getLongSafe(prefs, "flutter.schedule_override_until_epoch_ms", 0L)
        return overrideUntilMs > nowMs
    }

    fun isParentAuthenticatedSession(context: Context): Boolean {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            prefs.getBoolean("flutter.parent_authenticated_session", false)
        } catch (_: Exception) {
            false
        }
    }

    fun getBedtimeStartTotalMins(prefs: SharedPreferences): Int {
        val total = getIntSafe(prefs, "flutter.bedtime_start_total_mins", -1)
        if (total in 0..1439) return total
        val legacyHour = getIntSafe(prefs, "flutter.bedtime_start_hour", 21).coerceIn(0, 23)
        return legacyHour * 60
    }

    fun getBedtimeEndTotalMins(prefs: SharedPreferences): Int {
        val total = getIntSafe(prefs, "flutter.bedtime_end_total_mins", -1)
        if (total in 0..1439) return total
        val legacyHour = getIntSafe(prefs, "flutter.bedtime_end_hour", 7).coerceIn(0, 23)
        return legacyHour * 60
    }

    fun getAllowedStartTotalMins(prefs: SharedPreferences): Int {
        val total = getIntSafe(prefs, "flutter.allowed_start_total_mins", -1)
        if (total in 0..1439) return total
        val legacyHour = getIntSafe(prefs, "flutter.allowed_start_hour", 8).coerceIn(0, 23)
        return legacyHour * 60
    }

    fun getAllowedEndTotalMins(prefs: SharedPreferences): Int {
        val total = getIntSafe(prefs, "flutter.allowed_end_total_mins", -1)
        if (total in 0..1439) return total
        val legacyHour = getIntSafe(prefs, "flutter.allowed_end_hour", 20).coerceIn(0, 23)
        return legacyHour * 60
    }

    fun getChildSessionEndEpochMs(prefs: SharedPreferences): Long {
        return getLongSafe(prefs, "flutter.child_session_end_epoch_ms", 0L).coerceAtLeast(0L)
    }

    fun evaluateScheduleBlock(
        context: Context,
        nowCal: Calendar = Calendar.getInstance()
    ): ScheduleBlockResult? {
        return try {
            val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val nowMs = nowCal.timeInMillis

            // 1. Dedicated Child Session Countdown Timer (wall-clock epoch timestamp)
            val sessionEndMs = getChildSessionEndEpochMs(prefs)
            if (sessionEndMs > 0L && nowMs >= sessionEndMs) {
                return ScheduleBlockResult(
                    reason = REASON_SESSION_TIME_UP,
                    windowLabel = "Child Session Timer Finished"
                )
            }

            // Respect temporary parent override (+15 / +30 min) for daily limit & schedules
            if (hasActiveOverride(prefs, nowMs)) {
                return null
            }

            // 2. Wall-Clock Daily Screen-Time Limit Check (independent of ML Kit face detection)
            val dailyLimitMins = getIntSafe(prefs, "flutter.daily_limit_minutes", 120)
            if (dailyLimitMins > 0) {
                val usedSecondsToday = ScreenTimeTracker.getTodayUsedSeconds(context)
                val limitSeconds = dailyLimitMins.toLong() * 60L
                if (usedSecondsToday >= limitSeconds) {
                    val usedMins = usedSecondsToday / 60L
                    return ScheduleBlockResult(
                        reason = REASON_DAILY_TIME_LIMIT,
                        windowLabel = "Daily Limit: $usedMins / $dailyLimitMins mins used today"
                    )
                }
            }

            val currentTotalMins = nowCal.get(Calendar.HOUR_OF_DAY) * 60 + nowCal.get(Calendar.MINUTE)

            // 2. Bedtime Schedule Check: block when inside [bedtimeStart, bedtimeEnd)
            val isBedtimeEnabled = prefs.getBoolean("flutter.bedtime_enabled", false)
            if (isBedtimeEnabled) {
                val startMins = getBedtimeStartTotalMins(prefs)
                val endMins = getBedtimeEndTotalMins(prefs)
                if (isTimeInRange(currentTotalMins, startMins, endMins)) {
                    return ScheduleBlockResult(
                        reason = REASON_BEDTIME,
                        windowLabel = "Bedtime Window: ${formatTotalMinutes(startMins)} – ${formatTotalMinutes(endMins)}"
                    )
                }
            }

            // 3. Allowed Screen Window Check: block when OUTSIDE [allowedStart, allowedEnd)
            val isAllowedWindowEnabled = prefs.getBoolean("flutter.allowed_window_enabled", false)
            if (isAllowedWindowEnabled) {
                val startMins = getAllowedStartTotalMins(prefs)
                val endMins = getAllowedEndTotalMins(prefs)
                if (isOutsideAllowedWindow(currentTotalMins, startMins, endMins)) {
                    return ScheduleBlockResult(
                        reason = REASON_OUTSIDE_ALLOWED_HOURS,
                        windowLabel = "Allowed Hours: ${formatTotalMinutes(startMins)} – ${formatTotalMinutes(endMins)}"
                    )
                }
            }

            null
        } catch (_: Exception) {
            null
        }
    }
}
