package com.focustrack.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/** The Flutter side of this is lib/services/android_blocker.dart. */
class BlockerChannel(private val activity: Activity, messenger: BinaryMessenger) {
    init {
        MethodChannel(messenger, "com.focustrack/blocker").setMethodCallHandler { call, result ->
            when (call.method) {
                "setConfig" -> { BlockGuard.setConfig(activity, call.arguments as String); result.success(null) }
                "protection" -> result.success(
                    mapOf("watching" to BlockGuard.isWatching(activity), "admin" to BlockGuard.isAdmin(activity))
                )
                "requestWatching" -> {
                    activity.startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "requestAdmin" -> {
                    activity.startActivity(BlockGuard.adminRequest(activity))
                    result.success(null)
                }
                "removeAdmin" -> {
                    // The Flutter side has checked the password; check the lock again here.
                    if (!BlockGuard.guardsSettings(activity)) BlockGuard.releaseAdmin(activity)
                    result.success(null)
                }
                "allowSettings" -> { BlockGuard.allowSettings(activity, call.arguments as Int); result.success(null) }
                "takeUnlockRequest" -> {
                    result.success(BlockGuard.unlockRequest)
                    BlockGuard.unlockRequest = null
                }
                "launchableApps" -> inBackground(result) { launchableApps() }
                "icon" -> inBackground(result) { icon(call.arguments as String) }
                else -> result.notImplemented()
            }
        }
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val value = work()
            activity.runOnUiThread { result.success(value) }
        }.start()
    }

    private fun launchableApps(): Map<String, String> {
        val pm = activity.packageManager
        val essentials = BlockGuard.essentials(activity)
        return pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.activityInfo.applicationInfo }
            .filter { it.packageName !in essentials }
            .associate { it.packageName to pm.getApplicationLabel(it).toString() }
    }

    private fun icon(pkg: String): ByteArray? {
        val drawable = try {
            activity.packageManager.getApplicationIcon(pkg)
        } catch (_: PackageManager.NameNotFoundException) {
            return null
        }
        val size = 96
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        drawable.setBounds(0, 0, size, size)
        drawable.draw(Canvas(bitmap))
        return ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    }
}
