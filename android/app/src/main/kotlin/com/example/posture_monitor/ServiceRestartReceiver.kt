package com.example.posture_monitor

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class ServiceRestartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null) return
        if (!ServiceHelper.isMonitoringEnabled(context)) {
            Log.i(TAG, "ServiceRestartReceiver triggered but monitoring is DISABLED in settings — ignoring restart request")
            return
        }
        Log.i(TAG, "ServiceRestartReceiver triggered — restarting background services")
        ServiceHelper.startAllSafely(context)
    }

    companion object {
        private const val TAG = "ServiceRestartReceiver"
    }
}
