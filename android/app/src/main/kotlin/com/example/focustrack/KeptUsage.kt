package com.focustrack.app

import android.content.Context
import android.util.AtomicFile
import java.io.File
import java.util.Calendar

/**
 * Our own copy of what was counted. Android keeps its latest events in memory,
 * and a sudden restart loses them: up to an hour or so of screen time, and with
 * it the minutes used of a daily limit. One small file a day, saved every
 * minute, and only read for the stretch that Android lost.
 */
object KeptUsage {
    private const val DAYS = 9
    private val cache = HashMap<String, Pair<Long, List<PhoneUsage.Session>>>()

    private fun folder(context: Context) = File(context.filesDir, "usage").apply { mkdirs() }

    @Synchronized
    fun save(context: Context, midnight: Long, sessions: List<PhoneUsage.Session>) {
        val folder = folder(context)
        val file = AtomicFile(File(folder, "$midnight"))
        val out = file.startWrite()
        try {
            out.write(sessions.joinToString("\n") { "${it.pkg} ${it.start} ${it.end}" }.toByteArray())
            file.finishWrite(out)
        } catch (e: java.io.IOException) {
            file.failWrite(out)
            throw e
        }
        val oldest = midnight - DAYS * 86_400_000L
        folder.listFiles()?.forEach { old ->
            if ((old.name.toLongOrNull() ?: return@forEach) < oldest) old.delete()
        }
    }

    /** What was counted inside [lost], cut to fit. */
    @Synchronized
    fun within(context: Context, lost: List<LongRange>): List<PhoneUsage.Session> {
        val out = ArrayList<PhoneUsage.Session>()
        for (gap in lost) {
            val day = Calendar.getInstance().apply {
                timeInMillis = gap.first
                set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
            }
            while (day.timeInMillis < gap.last) {
                for (s in read(context, day.timeInMillis)) {
                    val start = maxOf(s.start, gap.first)
                    val end = minOf(s.end, gap.last)
                    if (end > start) out.add(PhoneUsage.Session(s.pkg, start, end))
                }
                day.add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        return out
    }

    private fun read(context: Context, midnight: Long): List<PhoneUsage.Session> {
        val file = File(folder(context), "$midnight")
        if (!file.exists()) return emptyList()
        val changed = file.lastModified()
        cache[file.name]?.let { if (it.first == changed) return it.second }
        val sessions = try {
            String(AtomicFile(file).readFully()).lines().mapNotNull { line ->
                val parts = line.split(" ")
                val start = parts.getOrNull(1)?.toLongOrNull()
                val end = parts.getOrNull(2)?.toLongOrNull()
                if (start == null || end == null) null else PhoneUsage.Session(parts[0], start, end)
            }
        } catch (_: java.io.IOException) {
            return emptyList()
        }
        cache[file.name] = changed to sessions
        return sessions
    }
}

/** Finds the stretches a restart may have wiped, while events are read in order. */
class LostTime(from: Long) {
    val gaps = ArrayList<LongRange>()
    private var last = from
    private var down: Long? = null

    fun see(type: Int, at: Long) {
        when (type) {
            android.app.usage.UsageEvents.Event.DEVICE_SHUTDOWN -> down = at
            android.app.usage.UsageEvents.Event.DEVICE_STARTUP -> {
                val since = down ?: last
                if (at > since) gaps.add(since..at)
                down = null
            }
        }
        last = maxOf(last, at)
    }
}
