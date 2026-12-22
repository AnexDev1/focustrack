package com.focustrack.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper

/**
 * The slower way to block, for when the accessibility service is off: asks
 * Android twice a second which app is open.
 */
class AppBlockerService : Service() {
    companion object {
        private const val CHANNEL_ID = "focustrack_blocker"
        private const val NOTIFICATION_ID = 2001

        /** Runs the service only while it is needed. */
        fun refresh(context: Context) {
            val intent = Intent(context, AppBlockerService::class.java)
            val needed = BlockGuard.hasRules(context) || BlockGuard.locked
            if (needed && !BlockGuard.isWatching(context)) {
                try {
                    context.startForegroundService(intent)
                } catch (_: IllegalStateException) {
                    // Not allowed from the background; the next launch or boot starts it.
                }
            } else {
                context.stopService(intent)
            }
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private var checkedUntil = 0L
    private var foreground: String? = null
    private var page = ""

    private val tick = object : Runnable {
        override fun run() {
            check()
            handler.postDelayed(this, 500)
        }
    }

    override fun onCreate() {
        super.onCreate()
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "App blocking", NotificationManager.IMPORTANCE_LOW)
                .apply { setShowBadge(false) }
        )
        // Look back a minute, for an app that is already open.
        checkedUntil = System.currentTimeMillis() - 60_000
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        } else {
            startForeground(NOTIFICATION_ID, notification())
        }
        handler.removeCallbacks(tick)
        handler.post(tick)
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        super.onDestroy()
    }

    private fun check() {
        val usage = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()
        usage.queryEvents(checkedUntil, now)?.let { events ->
            val event = UsageEvents.Event()
            while (events.hasNextEvent()) {
                events.getNextEvent(event)
                if (event.eventType == UsageEvents.Event.ACTIVITY_RESUMED) {
                    foreground = event.packageName
                    page = event.className.orEmpty()
                }
            }
        }
        checkedUntil = now
        val pkg = foreground ?: return
        if (AppLockActivity.isActive) return
        // Which app the page is about can't be told from here, but these are only
        // for device admins, and uninstalling FocusTrack leads through them.
        if ("DeviceAdmin" in page && BlockGuard.guardsSettings(this)) {
            AppLockActivity.showProtected(this)
            return
        }
        val reason = BlockGuard.reason(this, pkg) ?: return
        AppLockActivity.showBlocked(this, pkg, reason)
    }

    private fun notification(): Notification =
        Alerts.builder(this, CHANNEL_ID)
            .setContentTitle("App blocking is on")
            .setSilent(true)
            .setOngoing(true)
            .build()
}
