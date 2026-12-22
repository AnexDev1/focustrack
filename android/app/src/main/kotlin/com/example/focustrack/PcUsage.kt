package com.focustrack.app

import android.content.Context
import android.util.AtomicFile
import org.json.JSONObject
import java.io.File

/**
 * What the PC sent back about itself. LiveSync also runs while the app is
 * closed and only the app writes its database, so days wait here as files, one
 * for each, until the app has taken them over.
 */
object PcUsage {
    private const val UNTIL = "until"
    private const val PAIR = "pair"

    /** What the PC is doing: app, openMs and status. Null when not connected. */
    @Volatile var now: JSONObject? = null
        private set
    @Volatile private var nowAt = 0L

    private fun folder(context: Context) = File(context.filesDir, "pc").apply { mkdirs() }
    private fun prefs(context: Context) =
        context.getSharedPreferences("focustrack_pc", Context.MODE_PRIVATE)

    fun show(value: JSONObject?) {
        nowAt = System.currentTimeMillis()
        now = value
    }

    /** For the app: the current state, and since when in this phone's time. */
    fun status(context: Context): Map<String, Any?> {
        val n = now
        val open = n?.optLong("openMs", -1) ?: -1
        return mapOf(
            "pcStatus" to n?.optString("status"),
            "pcApp" to n?.optString("app")?.ifEmpty { null },
            "pcSince" to if (open >= 0) nowAt - open else null,
            "pcUntil" to until(context).takeIf { it > 0 },
            "pcWaiting" to waiting(context).isNotEmpty(),
            "icons" to AppIcons.received,
        )
    }

    /** Everything up to this moment has been received. */
    fun until(context: Context) = prefs(context).getLong(UNTIL, 0)

    /** Another PC, or a new code: its days have to be asked for again. */
    @Synchronized
    fun pairedWith(context: Context, pair: String) {
        val prefs = prefs(context)
        if (prefs.getString(PAIR, null) == pair) return
        waiting(context).forEach { it.delete() }
        prefs.edit().clear().putString(PAIR, pair).apply()
    }

    @Synchronized
    fun save(context: Context, day: JSONObject, until: Long) {
        val file = AtomicFile(File(folder(context), "${day.getLong("from")}"))
        val out = file.startWrite()
        try {
            out.write(day.put("at", until).toString().toByteArray())
            file.finishWrite(out)
        } catch (e: java.io.IOException) {
            file.failWrite(out)
            throw e
        }
        prefs(context).edit().putLong(UNTIL, until).apply()
    }

    private fun waiting(context: Context): List<File> =
        folder(context).listFiles()?.filter { it.name.toLongOrNull() != null }.orEmpty()

    /** The oldest day the app hasn't taken over yet. */
    @Synchronized
    fun next(context: Context): String? =
        waiting(context).minByOrNull { it.name.toLong() }
            ?.let { String(AtomicFile(it).readFully()) }

    /** Drops a day the app has saved, unless a newer copy came in meanwhile. */
    @Synchronized
    fun done(context: Context, from: Long, at: Long) {
        val file = File(folder(context), "$from")
        if (!file.exists()) return
        val kept = try {
            JSONObject(String(AtomicFile(file).readFully())).optLong("at")
        } catch (_: org.json.JSONException) {
            at
        }
        if (kept == at) file.delete()
    }
}
