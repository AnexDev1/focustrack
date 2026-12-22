package com.focustrack.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.PowerManager
import android.telecom.TelecomManager
import androidx.core.app.NotificationCompat
import java.util.Calendar
import kotlin.math.abs

/**
 * The few notifications worth interrupting for. Each comes at most once a day,
 * is counted the same way as the Today screen, and can be turned off.
 */
class Alerts(private val context: Context) {
    companion object {
        const val STATUS = "status"
        const val STATUS_ID = 1001
        private const val LIMITS = "limits"
        private const val NUDGES = "nudges"
        private const val SUMMARY = "summary"
        private const val MINUTE = 60_000L
        const val COLOR = 0xFF3346C0.toInt()

        fun createChannels(context: Context) {
            val manager = context.getSystemService(NotificationManager::class.java)
            // From earlier versions.
            for (old in listOf("milestones", "daily_goal", "focustrack_tracking")) {
                manager.deleteNotificationChannel(old)
            }
            fun channel(id: String, name: String, importance: Int, about: String) =
                NotificationChannel(id, name, importance).apply {
                    description = about
                    setShowBadge(id != STATUS)
                }
            manager.createNotificationChannels(
                listOf(
                    channel(LIMITS, "Daily limit", NotificationManager.IMPORTANCE_HIGH,
                        "Shortly before and when you reach your daily limit"),
                    channel(NUDGES, "Breaks and bedtime", NotificationManager.IMPORTANCE_DEFAULT,
                        "After a long time in one app, before bedtime and late at night"),
                    channel(SUMMARY, "Morning summary", NotificationManager.IMPORTANCE_LOW,
                        "Yesterday's screen time, without a sound"),
                    channel(STATUS, "Today so far", NotificationManager.IMPORTANCE_LOW,
                        "Always there while FocusTrack runs in the background, as Android requires"),
                )
            )
        }

        fun duration(ms: Long): String {
            val minutes = ms / MINUTE
            val h = minutes / 60
            val m = minutes % 60
            return if (h == 0L) "${m}m" else if (m == 0L) "${h}h" else "${h}h ${m}m"
        }

        fun builder(context: Context, channel: String): NotificationCompat.Builder =
            NotificationCompat.Builder(context, channel)
                .setSmallIcon(R.drawable.ic_stat_focustrack)
                .setColor(COLOR)
                .setContentIntent(
                    PendingIntent.getActivity(
                        context, 0,
                        context.packageManager.getLaunchIntentForPackage(context.packageName),
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                    )
                )

        fun appIcon(context: Context, pkg: String): Bitmap? = try {
            val icon = context.packageManager.getApplicationIcon(pkg)
            Bitmap.createBitmap(128, 128, Bitmap.Config.ARGB_8888).also {
                icon.setBounds(0, 0, 128, 128)
                icon.draw(Canvas(it))
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }

    private val usage = PhoneUsage(context)
    private val settings = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
    private val sent = context.getSharedPreferences("alerts", Context.MODE_PRIVATE)
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** Once a minute while the screen is on. */
    fun check() {
        if (!usage.allowed()) return
        val now = System.currentTimeMillis()
        val today = usage.sessions(midnight(0), midnight(-1))
        KeptUsage.save(context, midnight(0), today)
        manager.notify(STATUS_ID, status(today))

        val clock = Calendar.getInstance()
        val minute = clock.get(Calendar.HOUR_OF_DAY) * 60 + clock.get(Calendar.MINUTE)
        val total = today.sumOf { it.ms }
        limit(today, total)

        // Not one nudge right after another.
        if (now - sent.getLong("last", 0) < 10 * MINUTE) return
        if (bedtime(minute)) return
        if (late(minute, now)) return
        if (longUse(today, now)) return
        if (minute in 5 * 60 until 12 * 60) morning(now)
    }

    /** The one that stays: today's number, so it is worth its place. */
    fun status(today: List<PhoneUsage.Session>? = null): Notification {
        val sessions = today
            ?: if (usage.allowed()) usage.sessions(midnight(0), midnight(-1)) else emptyList()
        val total = sessions.sumOf { it.ms }
        return builder(context, STATUS)
            .setContentTitle(if (total < MINUTE) "Screen time is counting" else "${duration(total)} today")
            .setContentText(top(sessions, 2))
            .setSubText(if (LiveSync.state == "connected") "Live on ${LiveSync.pc}" else null)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setSilent(true)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun limit(today: List<PhoneUsage.Session>, total: Long) {
        val limit = number("daily_screen_time_goal", 0) * MINUTE
        if (limit <= 0) return
        val left = limit - total
        val most = top(today, 3)
        if (left <= 0) {
            if (once("limit-$limit")) show(
                3000, LIMITS, "You've used your ${duration(limit)} for today",
                "Most of it: $most."
            )
        } else if (left <= 15 * MINUTE && limit >= 60 * MINUTE) {
            if (once("limit-soon-$limit")) show(
                3000, LIMITS, "${maxOf(1, left / MINUTE)} minutes left of your ${duration(limit)}",
                "Most used today: $most."
            )
        }
    }

    private fun bedtime(minute: Int): Boolean {
        val bedtime = number("bedtime", -1).toInt()
        if (bedtime < 0) return false
        val until = Math.floorMod(bedtime - minute, 1440)
        if (until !in 1..30 || !once("bedtime")) return false
        show(
            3001, NUDGES, "Bedtime in $until minutes",
            "You planned to put your phone down at ${clock(bedtime)}."
        )
        return true
    }

    private fun late(minute: Int, now: Long): Boolean {
        if (!on("notif_late")) return false
        val bedtime = number("bedtime", -1).toInt()
        // From half an hour past bedtime, or midnight, until 5 in the morning.
        val from = if (bedtime < 0) 0 else (bedtime + 30) % 1440
        val night = if (from < 5 * 60) minute in from until 5 * 60 else minute >= from || minute < 5 * 60
        if (!night) return false
        val recent = stretch(usage.sessions(now - 3 * 60 * MINUTE, now), now, 5 * MINUTE)
        val ms = recent.sumOf { it.ms }
        if (ms < 20 * MINUTE || !once("late", now - 6 * 60 * MINUTE)) return false
        show(
            3002, NUDGES, "It's ${clock(minute)}",
            "You've been on your phone for ${duration(ms)}, mostly ${usage.label(byApp(recent).first().first)}. " +
                "Time to put it down?"
        )
        return true
    }

    private fun longUse(today: List<PhoneUsage.Session>, now: Long): Boolean {
        if (!on("notif_long_use")) return false
        val app = today.lastOrNull()?.pkg ?: return false
        // A map or a call is open for a reason.
        if (app == context.packageName || isMapOrPhone(app)) return false
        val run = stretch(today.filter { it.pkg == app }, now, MINUTE)
        val ms = run.sumOf { it.ms }
        if (ms < 60 * MINUTE || !once("long-$app")) return false
        val name = usage.label(app)
        val all = today.filter { it.pkg == app }.sumOf { it.ms }
        show(
            3003, NUDGES, "${duration(ms)} on $name without a break",
            if (all - ms > 5 * MINUTE) "That makes ${duration(all)} today. A good moment to look up."
            else "A good moment to look up and stretch.",
            app
        )
        return true
    }

    private fun morning(now: Long) {
        if (!on("notif_morning") || !once("morning")) return
        val yesterday = usage.sessions(midnight(1), midnight(0))
        val total = yesterday.sumOf { it.ms }
        if (total < 10 * MINUTE) return
        val before = (2..6).map { ago -> usage.sessions(midnight(ago), midnight(ago - 1)).sumOf { it.ms } }
            .filter { it > 10 * MINUTE }
        val change = if (before.size < 3) null else total - before.average().toLong()
        val compared = when {
            change == null -> ""
            abs(change) < 10 * MINUTE -> "About the same as usual. "
            change < 0 -> "${duration(-change)} less than usual. "
            else -> "${duration(change)} more than usual. "
        }
        show(3004, SUMMARY, "Yesterday: ${duration(total)}", "${compared}Most used: ${top(yesterday, 3)}.")
    }

    // --- Helpers

    /** The latest sessions with no gap longer than [gap], up to now. */
    private fun stretch(all: List<PhoneUsage.Session>, now: Long, gap: Long): List<PhoneUsage.Session> {
        var next = now
        return all.asReversed().takeWhile { s -> (next - s.end <= gap).also { next = s.start } }
    }

    private fun byApp(sessions: List<PhoneUsage.Session>) =
        sessions.groupBy { it.pkg }.mapValues { (_, s) -> s.sumOf { it.ms } }
            .toList().sortedByDescending { it.second }

    /** The leading apps with their time, or just the first one's name when none reached a minute. */
    private fun top(sessions: List<PhoneUsage.Session>, count: Int): String {
        val apps = byApp(sessions)
        val long = apps.filter { it.second >= MINUTE }.take(count)
        return if (long.isEmpty()) apps.take(1).joinToString { usage.label(it.first) }
        else long.joinToString(", ") { (app, ms) -> "${usage.label(app)} ${duration(ms)}" }
    }

    private fun isMapOrPhone(app: String): Boolean {
        val dialer = (context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager)?.defaultDialerPackage
        return app == dialer || try {
            context.packageManager.getApplicationInfo(app, 0).category == ApplicationInfo.CATEGORY_MAPS
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    private fun on(key: String) = settings.getBoolean("flutter.$key", true)

    // Flutter stores whole numbers as longs.
    private fun number(key: String, otherwise: Long): Long =
        (settings.all["flutter.$key"] as? Number)?.toLong() ?: otherwise

    /** True the first time since [since], by default today's midnight. */
    private fun once(key: String, since: Long = midnight(0)): Boolean {
        if (sent.getLong(key, 0) >= since) return false
        sent.edit().putLong(key, System.currentTimeMillis()).apply()
        return true
    }

    private fun show(id: Int, channel: String, title: String, text: String, app: String? = null) {
        val note = builder(context, channel)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
        app?.let { appIcon(context, it) }?.let(note::setLargeIcon)
        manager.notify(id, note.build())
        if (channel != LIMITS) sent.edit().putLong("last", System.currentTimeMillis()).apply()
    }

    private fun clock(minute: Int): String {
        val at = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minute / 60)
            set(Calendar.MINUTE, minute % 60)
        }
        return android.text.format.DateFormat.getTimeFormat(context).format(at.time)
    }

    /** Midnight [ago] days back; -1 is the coming one. */
    private fun midnight(ago: Int): Long = Calendar.getInstance().apply {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
        add(Calendar.DAY_OF_YEAR, -ago)
    }.timeInMillis
}

/** Calls Alerts once a minute, off the main thread, while the screen is on. */
class AlertClock(context: Context) {
    private val alerts = Alerts(context)
    private val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
    @Volatile private var thread: Thread? = null

    fun start() {
        if (thread != null) return
        thread = Thread({
            while (!Thread.currentThread().isInterrupted) {
                try {
                    if (power.isInteractive) alerts.check()
                    Thread.sleep(60_000)
                } catch (_: InterruptedException) {
                    return@Thread
                } catch (e: Exception) {
                    // One failed look must not end them all.
                    android.util.Log.w("FocusTrack", "Alert check failed", e)
                    try { Thread.sleep(60_000) } catch (_: InterruptedException) { return@Thread }
                }
            }
        }, "focustrack-alerts").apply { start() }
    }

    fun stop() {
        thread?.interrupt()
        thread = null
    }
}
