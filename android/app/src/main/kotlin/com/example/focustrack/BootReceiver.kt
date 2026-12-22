package com.focustrack.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                // On unless the user turned "Run in the background" off.
                val prefs = context.getSharedPreferences(
                    "FlutterSharedPreferences", Context.MODE_PRIVATE
                )
                if (prefs.getBoolean("flutter.background_tracking", true)) {
                    TrackingForegroundService.start(context)
                }
                AppBlockerService.refresh(context)
            }
        }
    }
}
