package com.example.posture_monitor

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent == null) return

        val action = intent.action
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != "android.intent.action.QUICKBOOT_POWERON" &&
            action != "com.htc.intent.action.QUICKBOOT_POWERON"
        ) {
            return
        }

        Log.i(TAG, "Boot completed — starting PostureShield services if permissions allow")

        // Only start if runtime permissions are already granted from a prior session.
        // Starting camera FGS without CAMERA permission crashes on Android 14+.
        ServiceHelper.startAllSafely(context)
    }

    companion object {
        private const val TAG = "BootReceiver"
    }
}
