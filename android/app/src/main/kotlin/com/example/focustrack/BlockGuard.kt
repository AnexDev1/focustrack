package com.focustrack.app

import android.accessibilityservice.AccessibilityServiceInfo
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.admin.DevicePolicyManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.util.Base64
import android.telecom.TelecomManager
import android.view.accessibility.AccessibilityManager
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.security.MessageDigest
import java.util.Calendar
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

/** One rule, written by BlockRule in lib/models/block_rule.dart. */
class Rule(json: JSONObject) {
    val id: String = json.getString("id")
    val name: String = json.getString("name")
    val kind: String = json.getString("when")
    val limitMinutes: Int = json.getInt("limit")
    val from: Int = json.getInt("from")
    val to: Int = json.getInt("to")
    val days: Set<Int> = json.getJSONArray("days").let { a -> (0 until a.length()).map(a::getInt).toSet() }

    /** Keep in step with BlockRule._inHours. */
    fun inHours(now: Calendar): Boolean {
        val minute = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE)
        val today = (now.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1 // Monday = 1
        val yesterday = if (today == 1) 7 else today - 1
        return when {
            from == to -> today in days
            from < to -> today in days && minute >= from && minute < to
            else -> (today in days && minute >= from) || (yesterday in days && minute < to)
        }
    }
}

/** The friend's password as FriendLock in friend_lock.dart keeps it: a slow, salted hash. */
private class PasswordHash(json: JSONObject) {
    private val salt = Base64.decode(json.getString("salt"), Base64.DEFAULT)
    private val rounds = json.getInt("rounds")
    val hash: ByteArray = Base64.decode(json.getString("hash"), Base64.DEFAULT)

    /** PBKDF2-HMAC-SHA256, one block. Takes a moment, so not on the main thread. */
    fun matches(password: String): Boolean {
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(password.toByteArray(), "HmacSHA256"))
        var block = mac.doFinal(salt + byteArrayOf(0, 0, 0, 1))
        val result = block.copyOf()
        repeat(rounds - 1) {
            block = mac.doFinal(block)
            for (i in result.indices) result[i] = (result[i].toInt() xor block[i].toInt()).toByte()
        }
        return MessageDigest.isEqual(result, hash)
    }
}

/**
 * Decides what is blocked. The rules live in native storage, so blocking works
 * without the Flutter side running, including right after a restart.
 */
object BlockGuard {
    private const val PREFS = "focustrack_blocker"
    private const val CONFIG = "config"
    private const val SETTINGS_UNTIL = "settings_until"
    private const val MISSES = "misses"
    private const val RETRY_AT = "retry_at"
    private const val CHANNEL = "focustrack_limits_soon"

    private var loaded = false
    private var rules: Map<String, Rule> = emptyMap()
    private var allowed: Map<String, Long> = emptyMap()
    var locked = false
        private set
    var friend = ""
        private set
    private var password: PasswordHash? = null
    private var settingsUntil = 0L
    private val warned = mutableSetOf<String>()

    /** The package whose block screen asked for the password. */
    @Volatile
    var unlockRequest: String? = null

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    fun load(context: Context, force: Boolean = false) {
        if (loaded && !force) return
        loaded = true
        val prefs = prefs(context)
        settingsUntil = prefs.getLong(SETTINGS_UNTIL, 0)
        val json = prefs.getString(CONFIG, null)?.let(::JSONObject)
        locked = json?.optBoolean("locked") ?: false
        friend = json?.optString("friend") ?: ""
        password = json?.optJSONObject("password")?.let(::PasswordHash)
        rules = json?.getJSONArray("rules")?.let { a ->
            (0 until a.length()).map { Rule(a.getJSONObject(it)) }.associateBy { it.id }
        } ?: emptyMap()
        allowed = json?.getJSONObject("allowed")?.let { o ->
            o.keys().asSequence().associateWith { o.getLong(it) }
        } ?: emptyMap()
    }

    fun setConfig(context: Context, json: String) {
        prefs(context).edit().putString(CONFIG, json).commit()
        load(context, force = true)
        // Without a password nothing is protected, and being an admin would
        // only put a confusing extra step in front of uninstalling.
        if (!locked) releaseAdmin(context)
        AppBlockerService.refresh(context)
    }

    enum class Answer { CORRECT, WRONG, WAIT }

    /**
     * Checks the friend's password. As in the app, each miss after the fifth
     * doubles the wait. Slow; call it off the main thread.
     */
    fun checkPassword(context: Context, typed: String): Answer {
        load(context)
        val prefs = prefs(context)
        if (retryAt(context) > System.currentTimeMillis()) return Answer.WAIT
        val expected = password ?: return if (locked) Answer.WRONG else Answer.CORRECT
        if (expected.matches(typed)) {
            prefs.edit().remove(MISSES).remove(RETRY_AT).apply()
            return Answer.CORRECT
        }
        val misses = prefs.getInt(MISSES, 0) + 1
        val edit = prefs.edit().putInt(MISSES, misses)
        if (misses >= 5) {
            val minutes = 1L shl minOf(misses - 5, 6)
            edit.putLong(RETRY_AT, System.currentTimeMillis() + minutes * 60_000L)
        }
        // Written before answering, so closing the app doesn't undo a miss.
        edit.commit()
        return Answer.WRONG
    }

    fun retryAt(context: Context) = prefs(context).getLong(RETRY_AT, 0)

    fun releaseAdmin(context: Context) {
        if (!isAdmin(context)) return
        (context.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager)
            .removeActiveAdmin(adminComponent(context))
    }

    /** Closes the settings pages again before the time given is up. */
    fun guardAgain(context: Context) {
        // A moment for the page on screen to close first.
        settingsUntil = System.currentTimeMillis() + 3_000
        prefs(context).edit().putLong(SETTINGS_UNTIL, settingsUntil).apply()
    }

    fun allowSettings(context: Context, minutes: Int) {
        settingsUntil = System.currentTimeMillis() + minutes * 60_000L
        prefs(context).edit().putLong(SETTINGS_UNTIL, settingsUntil).apply()
    }

    fun hasRules(context: Context): Boolean { load(context); return rules.isNotEmpty() }

    fun guardsSettings(context: Context): Boolean {
        load(context)
        return locked && System.currentTimeMillis() > settingsUntil
    }

    /** Why [pkg] is blocked right now, in words, or null if it isn't. */
    fun reason(context: Context, pkg: String): String? {
        load(context)
        val rule = rules[pkg] ?: return null
        if (pkg in essentials(context)) return null
        val now = System.currentTimeMillis()
        if ((allowed[pkg] ?: 0L) > now) return null
        return when (rule.kind) {
            "always" -> "You chose to block this app."
            "hours" ->
                if (rule.inHours(Calendar.getInstance())) "Blocked until ${clock(context, rule.to)}." else null
            else -> {
                val left = rule.limitMinutes * 60_000L - usedToday(context, pkg)
                if (left <= 0) "You've used your ${duration(rule.limitMinutes)} for today."
                else { warnSoon(context, rule, left); null }
            }
        }
    }

    fun nameOf(pkg: String) = rules[pkg]?.name

    /** Foreground time since midnight, from the event log so it is live. */
    fun usedToday(context: Context, pkg: String): Long {
        val midnight = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val now = System.currentTimeMillis()
        val usage = context.getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val events = usage.queryEvents(midnight, now) ?: return 0
        val event = UsageEvents.Event()
        // An app can have several activities resumed around a switch between
        // them, so count from the first resume to the last pause.
        val open = mutableSetOf<String>()
        var since = midnight
        var total = 0L
        val lost = LostTime(midnight)
        while (events.hasNextEvent()) {
            events.getNextEvent(event)
            lost.see(event.eventType, event.timeStamp)
            if (event.packageName != pkg) {
                if (event.eventType == UsageEvents.Event.DEVICE_SHUTDOWN && open.isNotEmpty()) {
                    total += event.timeStamp - since
                    open.clear()
                }
                continue
            }
            when (event.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    if (open.isEmpty()) since = event.timeStamp
                    open.add(event.className ?: "")
                }
                UsageEvents.Event.ACTIVITY_PAUSED, UsageEvents.Event.ACTIVITY_STOPPED ->
                    if (open.remove(event.className ?: "") && open.isEmpty()) total += event.timeStamp - since
            }
        }
        if (open.isNotEmpty()) total += now - since
        // Restarting the phone must not hand back time that was already used.
        return total + KeptUsage.within(context, lost.gaps).filter { it.pkg == pkg }.sumOf { it.ms }
    }

    /** Apps a phone needs in an emergency, or to work at all. Never blocked. */
    fun essentials(context: Context): Set<String> {
        val pm = context.packageManager
        val home = pm.queryIntentActivities(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME), 0
        ).map { it.activityInfo.packageName }
        val keyboard = Settings.Secure.getString(context.contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
            ?.substringBefore('/')
        val dialer = (context.getSystemService(Context.TELECOM_SERVICE) as? TelecomManager)?.defaultDialerPackage
        return (home + listOfNotNull(keyboard, dialer) + listOf(
            context.packageName, "com.android.systemui", "com.android.settings", "com.android.phone",
            "com.android.emergency", "com.google.android.apps.safetyhub",
        )).toSet()
    }

    fun isWatching(context: Context): Boolean {
        val manager = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        return manager.getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
            .any { it.resolveInfo.serviceInfo.packageName == context.packageName }
    }

    fun adminComponent(context: Context) = ComponentName(context, GuardAdminReceiver::class.java)

    fun adminRequest(context: Context): Intent =
        Intent(DevicePolicyManager.ACTION_ADD_DEVICE_ADMIN)
            .putExtra(DevicePolicyManager.EXTRA_DEVICE_ADMIN, adminComponent(context))
            .putExtra(DevicePolicyManager.EXTRA_ADD_EXPLANATION, context.getString(R.string.guard_admin_why))

    fun isAdmin(context: Context) =
        (context.getSystemService(Context.DEVICE_POLICY_SERVICE) as DevicePolicyManager)
            .isAdminActive(adminComponent(context))

    private fun duration(minutes: Int): String {
        val h = minutes / 60
        val m = minutes % 60
        return if (h == 0) "$m minutes" else if (m == 0) (if (h == 1) "hour" else "$h hours") else "${h}h ${m}m"
    }

    private fun clock(context: Context, minute: Int): String {
        val at = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minute / 60); set(Calendar.MINUTE, minute % 60)
        }
        return android.text.format.DateFormat.getTimeFormat(context).format(at.time)
    }

    private fun warnSoon(context: Context, rule: Rule, left: Long) {
        // Not for limits so short the warning would come straight away.
        if (left > 5 * 60_000L || rule.limitMinutes < 10) return
        val day = Calendar.getInstance().get(Calendar.DAY_OF_YEAR)
        if (!warned.add("${rule.id}$day${rule.limitMinutes}")) return
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Limits running out", NotificationManager.IMPORTANCE_HIGH)
        )
        manager.notify(
            rule.id.hashCode(),
            Alerts.builder(context, CHANNEL)
                .setLargeIcon(Alerts.appIcon(context, rule.id))
                .setContentTitle("5 minutes left on ${rule.name}")
                .setContentText("After that it is blocked until midnight.")
                .setAutoCancel(true)
                .build()
        )
    }
}
