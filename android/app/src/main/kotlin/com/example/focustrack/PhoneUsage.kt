package com.focustrack.app

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Process
import org.json.JSONArray
import org.json.JSONObject

/**
 * Reads which app was open and when. The home screen isn't an app anyone set
 * out to use, so like Digital Wellbeing this leaves it out.
 */
class PhoneUsage(private val context: Context) {
    class Session(val pkg: String, val start: Long, var end: Long) {
        val ms get() = end - start
    }

    private val stats = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
    private val labels = HashMap<String, String>()

    private val home: Set<String> by lazy {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
        context.packageManager.queryIntentActivities(intent, PackageManager.MATCH_ALL)
            // Settings also answers, as a last resort with a negative priority.
            .filter { it.priority >= 0 && it.activityInfo.packageName != "com.android.settings" }
            .map { it.activityInfo.packageName }
            .toSet() + "com.android.systemui"
    }

    fun allowed(): Boolean {
        val ops = context.getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        @Suppress("DEPRECATION")
        return ops.checkOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName
        ) == AppOpsManager.MODE_ALLOWED
    }

    fun label(app: String): String = labels.getOrPut(app) {
        try {
            val pm = context.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(app, 0)).toString()
        } catch (_: PackageManager.NameNotFoundException) {
            app.substringAfterLast(".").replaceFirstChar { it.uppercase() }
        }
    }

    // The app in front, followed event by event so each look is cheap.
    private var front: String? = null
    private var frontSince = 0L
    private var readUntil = 0L

    /** The app in front and when it was opened. Null on the home screen. */
    fun current(): Pair<String, Long>? {
        val now = System.currentTimeMillis()
        // After a long gap, or a clock change, start over.
        if (readUntil == 0L || now - readUntil > LOOK_BACK || now < readUntil) {
            front = null
            readUntil = now - LOOK_BACK
        }
        val events = stats.queryEvents(readUntil, now + 1000)
        val event = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            readUntil = maxOf(readUntil, event.timeStamp + 1)
            when (event.eventType) {
                // Moving between two screens of one app isn't opening it again.
                UsageEvents.Event.ACTIVITY_RESUMED -> if (front != event.packageName) {
                    front = event.packageName
                    frontSince = event.timeStamp
                }
                UsageEvents.Event.SCREEN_NON_INTERACTIVE,
                UsageEvents.Event.KEYGUARD_SHOWN,
                UsageEvents.Event.DEVICE_SHUTDOWN -> front = null
            }
        }
        return front?.takeIf { it !in home }?.let { it to frontSince }
    }

    /**
     * What was in front in [from, to), one app at a time, so two never add up
     * to more than the time that passed.
     */
    fun sessions(from: Long, to: Long): List<Session> {
        val end = minOf(to, System.currentTimeMillis())
        val out = ArrayList<Session>()
        var pkg: String? = null
        var screen: String? = null
        var since = 0L

        fun close(at: Long) {
            val app = pkg ?: return
            pkg = null
            val start = maxOf(since, from)
            if (at <= start || app in home) return
            val last = out.lastOrNull()
            // Going from one screen of an app to the next leaves a blink.
            if (last != null && last.pkg == app && start - last.end < 2000) last.end = at
            else out.add(Session(app, start, at))
        }

        // Starts earlier, for what was already open at the beginning.
        val events = stats.queryEvents(from - LOOK_BACK, end)
        val event = UsageEvents.Event()
        val lost = LostTime(from - LOOK_BACK)
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            lost.see(event.eventType, event.timeStamp)
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    if (pkg != event.packageName) {
                        close(event.timeStamp)
                        pkg = event.packageName
                        since = event.timeStamp
                    }
                    screen = event.className
                }
                UsageEvents.Event.ACTIVITY_PAUSED, UsageEvents.Event.ACTIVITY_STOPPED ->
                    if (pkg == event.packageName && screen == event.className) close(event.timeStamp)
                // Nothing is in use once the screen is off, even if Android
                // never said the app was paused.
                UsageEvents.Event.SCREEN_NON_INTERACTIVE,
                UsageEvents.Event.DEVICE_SHUTDOWN -> close(event.timeStamp)
            }
        }
        close(end)
        val gaps = lost.gaps
            .map { maxOf(it.first, from)..minOf(it.last, end) }
            .filter { it.last > it.first }
        return join(out, KeptUsage.within(context, gaps)).filter { it.ms > 1000 }
    }

    /** Puts back what a restart lost, as one session where it carries on. */
    private fun join(read: List<Session>, kept: List<Session>): List<Session> {
        if (kept.isEmpty()) return read
        val out = ArrayList<Session>()
        for (s in (read + kept).sortedBy { it.start }) {
            val last = out.lastOrNull()
            if (last != null && last.pkg == s.pkg && s.start - last.end < 2000) last.end = maxOf(last.end, s.end)
            else out.add(s)
        }
        return out
    }

    /** One day as savePhoneDay in phone_link.dart reads it. */
    fun day(from: Long, to: Long): JSONObject {
        val sessions = JSONArray()
        for (s in sessions(from, to)) {
            sessions.put(
                JSONObject()
                    .put("app", label(s.pkg))
                    .put("start", s.start)
                    .put("end", s.end)
                    .put("ms", s.ms)
            )
        }
        return JSONObject().put("from", from).put("to", to).put("sessions", sessions)
            // Earlier versions stored these as if they were apps.
            .put("home", JSONArray(home.map(::label).distinct()))
    }

    /**
     * Android's own weekly totals, which reach back about four weeks, long
     * after it has forgotten the single sessions.
     */
    fun weeks(from: Long, to: Long): JSONArray {
        val weeks = LinkedHashMap<Pair<Long, Long>, JSONObject>()
        for (s in stats.queryUsageStats(UsageStatsManager.INTERVAL_WEEKLY, from, to)) {
            if (s.totalTimeInForeground < 1000 || s.packageName in home) continue
            val apps = weeks.getOrPut(s.firstTimeStamp to s.lastTimeStamp) { JSONObject() }
            val name = label(s.packageName)
            apps.put(name, apps.optLong(name) + s.totalTimeInForeground)
        }
        return JSONArray(weeks.map { (range, apps) ->
            JSONObject().put("from", range.first).put("to", range.second).put("apps", apps)
        })
    }

    private companion object {
        const val LOOK_BACK = 2 * 3_600_000L
    }
}
