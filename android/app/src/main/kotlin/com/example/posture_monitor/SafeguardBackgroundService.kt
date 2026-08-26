package com.example.posture_monitor

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat

class SafeguardBackgroundService : Service() {

    companion object {
        private const val TAG = "SafeguardBgService"
        const val CHANNEL_ID = "safeguard_background_channel"
        const val NOTIFICATION_ID = 1001
        private const val WATCHDOG_INTERVAL_MS = 30_000L
        private const val RESTART_REQUEST_CODE = 2001

        fun startService(context: Context) {
            if (!ServiceHelper.hasNotificationPermission(context)) return
            try {
                val intent = Intent(context, SafeguardBackgroundService::class.java)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Throwable) {
                Log.e(TAG, "Error starting SafeguardBackgroundService: ${e.message}", e)
            }
        }

        fun stopService(context: Context) {
            ServiceHelper.setMonitoringEnabled(context, false)
            try {
                val intent = Intent(context, SafeguardBackgroundService::class.java)
                context.stopService(intent)
            } catch (e: Exception) {
                Log.e(TAG, "Error stopping SafeguardBackgroundService: ${e.message}", e)
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val watchdogRunnable = object : Runnable {
        override fun run() {
            ensurePostureServiceRunning()
            handler.postDelayed(this, WATCHDOG_INTERVAL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        promoteToForeground()
        handler.post(watchdogRunnable)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        promoteToForeground()
        ensurePostureServiceRunning()
        return START_STICKY
    }

    private fun promoteToForeground() {
        try {
            createNotificationChannel()
            val notification = createNotification()

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    0
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
        } catch (e: Throwable) {
            Log.e(TAG, "startForeground failed: ${e.message}", e)
            try { stopSelf() } catch (_: Exception) {}
        }
    }

    private fun ensurePostureServiceRunning() {
        if (!ServiceHelper.isMonitoringEnabled(this)) return
        if (!PostureMonitoringService.isServiceRunning &&
            ServiceHelper.canStartCameraForegroundService(this)
        ) {
            Log.w(TAG, "PostureMonitoringService not running — restarting safely")
            PostureMonitoringService.startService(this)
        }
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        if (ServiceHelper.isMonitoringEnabled(this)) {
            scheduleRestart()
        }
    }

    private fun scheduleRestart() {
        if (!ServiceHelper.isMonitoringEnabled(this)) {
            Log.i(TAG, "Skipping SafeguardBackgroundService restart: Disabled by user")
            return
        }
        try {
            val restartIntent = Intent(applicationContext, ServiceRestartReceiver::class.java)
            val pendingIntent = PendingIntent.getBroadcast(
                applicationContext,
                RESTART_REQUEST_CODE,
                restartIntent,
                PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE
            )
            val alarmManager = applicationContext.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                System.currentTimeMillis() + 1000,
                pendingIntent
            )
        } catch (e: Exception) {
            Log.e(TAG, "Error scheduling restart: ${e.message}", e)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        handler.removeCallbacks(watchdogRunnable)
        if (ServiceHelper.isMonitoringEnabled(this)) {
            scheduleRestart()
        } else {
            Log.i(TAG, "SafeguardBackgroundService stopped permanently — monitoring disabled by user")
        }
        super.onDestroy()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Safeguard Protection Channel",
                NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Keeps posture monitoring and app safety active in background"
                setShowBadge(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.createNotificationChannel(channel)
        }
    }

    private fun createNotification(): Notification {
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val pendingIntent = PendingIntent.getActivity(
            this, 0, launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("🛡️ Safeguard Protection Active")
            .setContentText("Monitoring posture & app safety in background")
            .setSmallIcon(android.R.drawable.ic_menu_compass)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }
}
