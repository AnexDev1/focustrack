package com.focustrack.app

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.util.AtomicFile
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest

/**
 * Swaps app icons with the PC: gives it the phone's, and keeps the PC's in the
 * folder that icon_store.dart reads. Each side asks for what it lacks.
 */
class AppIcons(private val context: Context) {
    companion object {
        private const val SIZE = 96
        private const val MAX_BYTES = 64 * 1024
        private const val AT_ONCE = 6
        /** Goes up with each icon that arrives, so the app draws it. */
        @Volatile var received = 0
            private set
    }

    // --- The phone's own

    private val packages: Map<String, String> by lazy {
        val pm = context.packageManager
        val found = HashMap<String, String>()
        for (a in pm.getInstalledApplications(0)) found[pm.getApplicationLabel(a).toString()] = a.packageName
        // Of two with one name, the one that can be opened.
        val launcher = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        for (r in pm.queryIntentActivities(launcher, 0)) {
            val app = r.activityInfo.applicationInfo
            found[pm.getApplicationLabel(app).toString()] = app.packageName
        }
        found
    }

    /** Name to PNG, or to null where there is none, so it isn't asked again. */
    fun pack(names: JSONArray): JSONObject {
        val icons = JSONObject()
        for (i in 0 until minOf(names.length(), AT_ONCE)) {
            val name = names.optString(i)
            val png = packages[name]?.let(::draw)
            icons.put(name, if (png == null) JSONObject.NULL else Base64.encodeToString(png, Base64.NO_WRAP))
        }
        return icons
    }

    private fun draw(pkg: String): ByteArray? {
        val full = Alerts.appIcon(context, pkg) ?: return null
        val out = ByteArrayOutputStream()
        Bitmap.createScaledBitmap(full, SIZE, SIZE, true).compress(Bitmap.CompressFormat.PNG, 100, out)
        return out.toByteArray().takeIf { it.size <= MAX_BYTES }
    }

    // --- The PC's

    private val folder = File(context.filesDir, "FocusTrack/icons")
    private val asked = HashSet<String>()
    private val wanted = LinkedHashSet<String>()

    private fun file(name: String): File {
        val hash = MessageDigest.getInstance("SHA-1").digest(name.toByteArray())
        return File(folder, hash.joinToString("") { "%02x".format(it) } + ".png")
    }

    /** Apps that were seen in a day of the PC. */
    fun seen(day: JSONObject) {
        val sessions = day.optJSONArray("sessions") ?: return
        for (i in 0 until sessions.length()) want(sessions.getJSONObject(i).optString("app"))
    }

    fun want(name: String) {
        if (name.isNotEmpty() && name !in asked && !file(name).exists()) wanted.add(name)
    }

    /** The next few to ask for. */
    fun next(): JSONArray? {
        if (wanted.isEmpty()) return null
        val some = wanted.take(AT_ONCE)
        wanted.removeAll(some.toSet())
        asked.addAll(some)
        return JSONArray(some)
    }

    fun keep(icons: JSONObject) {
        for (name in icons.keys()) {
            if (name !in asked || icons.isNull(name)) continue
            val png = try {
                Base64.decode(icons.getString(name), Base64.DEFAULT)
            } catch (_: IllegalArgumentException) {
                continue
            }
            val isPng = png.size in 4..MAX_BYTES && png[0] == 0x89.toByte() &&
                png[1] == 'P'.code.toByte() && png[2] == 'N'.code.toByte() && png[3] == 'G'.code.toByte()
            if (!isPng) continue
            folder.mkdirs()
            val file = AtomicFile(file(name))
            val out = file.startWrite()
            try {
                out.write(png)
                file.finishWrite(out)
                received++
            } catch (e: java.io.IOException) {
                file.failWrite(out)
                throw e
            }
        }
    }
}
