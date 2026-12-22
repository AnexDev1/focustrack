package com.focustrack.app

import android.app.AppOpsManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.SystemClock
import android.app.NotificationManager
import android.app.Activity
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.focustrack/usage_stats"
    private val SAVE_TEXT_FILE_REQUEST_CODE = 1002
    private val HEALTH_REQUEST_CODE = 4710
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveContent: ByteArray? = null

    private var healthAskedAt = 0L

    /**
     * Opens the screen for choosing what FocusTrack may read. From Android 14
     * these are ordinary permissions; before, Health Connect is its own app.
     * False when no screen could be opened.
     */
    private fun requestHealth(): Boolean = try {
        val health = HealthReader(this)
        val wanted = health.wanted()
        when {
            wanted == null -> startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(
                "market://details?id=com.google.android.apps.healthdata"
            )))
            Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ->
                @Suppress("DEPRECATION")
                startActivityForResult(health.permissionScreen(wanted), HEALTH_REQUEST_CODE)
            wanted.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED } ->
                manageHealth()
            else -> {
                healthAskedAt = SystemClock.elapsedRealtime()
                requestPermissions(wanted.toTypedArray(), HEALTH_REQUEST_CODE)
            }
        }
        true
    } catch (e: Exception) {
        android.util.Log.w("FocusTrack", "Health Connect did not open", e)
        false
    }

    private fun manageHealth() {
        startActivity(
            Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS")
                .putExtra(Intent.EXTRA_PACKAGE_NAME, packageName)
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // After two refusals Android answers at once and shows nothing.
        if (requestCode == HEALTH_REQUEST_CODE &&
            SystemClock.elapsedRealtime() - healthAskedAt < 700 &&
            grantResults.any { it != PackageManager.PERMISSION_GRANTED }
        ) {
            try {
                manageHealth()
            } catch (e: Exception) {
                android.util.Log.w("FocusTrack", "Health Connect did not open", e)
            }
        }
    }

    /** Runs slow reads off the main thread. */
    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        Thread {
            val value = try {
                work()
            } catch (_: Exception) {
                null
            }
            runOnUiThread { result.success(value) }
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        BlockerChannel(this, flutterEngine.dartExecutor.binaryMessenger)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasUsagePermission" -> {
                    result.success(hasUsageStatsPermission())
                }
                "requestUsagePermission" -> {
                    val intent = Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }
                "hasOverlayPermission" -> {
                    result.success(Settings.canDrawOverlays(this))
                }
                "requestOverlayPermission" -> {
                    if (!Settings.canDrawOverlays(this)) {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:$packageName")
                        )
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                    }
                    result.success(true)
                }
                "isBatteryOptimized" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    result.success(!pm.isIgnoringBatteryOptimizations(packageName))
                }
                "requestBatteryOptimization" -> {
                    val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                    if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS)
                        intent.data = Uri.parse("package:$packageName")
                        startActivity(intent)
                    }
                    result.success(true)
                }
                "syncStatus" -> {
                    result.success(
                        mapOf("state" to LiveSync.state, "pc" to LiveSync.pc) + PcUsage.status(this)
                    )
                }
                "nextPcDay" -> result.success(PcUsage.next(this))
                "pcDayDone" -> {
                    PcUsage.done(
                        this,
                        call.argument<Number>("from")!!.toLong(),
                        call.argument<Number>("at")!!.toLong(),
                    )
                    result.success(true)
                }
                "restartSync" -> {
                    // Closing the old connection is network work.
                    Thread { LiveSync.restart() }.start()
                    TrackingForegroundService.start(this)
                    result.success(true)
                }
                "startForegroundService" -> {
                    TrackingForegroundService.start(this)
                    result.success(true)
                }
                "stopForegroundService" -> {
                    TrackingForegroundService.stop(this)
                    result.success(true)
                }
                "getUsageStats" -> {
                    val startTime = call.argument<Long>("startTime") ?: 0L
                    val endTime = call.argument<Long>("endTime") ?: System.currentTimeMillis()
                    val stats = getUsageStats(startTime, endTime)
                    result.success(stats)
                }
                "usageDay" -> background(result) {
                    val from = call.argument<Long>("from")!!
                    val to = call.argument<Long>("to")!!
                    val usage = PhoneUsage(this)
                    if (usage.allowed()) usage.day(from, to).toString() else null
                }
                "usageWeeks" -> background(result) {
                    PhoneUsage(this).weeks(
                        call.argument<Long>("from")!!, call.argument<Long>("to")!!
                    ).toString()
                }
                "healthStatus" -> background(result) { HealthReader(this).status() }
                "healthDay" -> background(result) {
                    HealthReader(this).day(
                        call.argument<Long>("from")!!, call.argument<Long>("to")!!
                    )?.toString()
                }
                "requestHealth" -> result.success(requestHealth())
                "getAppDisplayName" -> {
                    val packageName = call.argument<String>("packageName") ?: ""
                    result.success(getAppLabel(packageName))
                }
                "getInstalledApps" -> {
                    result.success(getInstalledApps())
                }
                "hasDndAccess" -> {
                    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    result.success(nm.isNotificationPolicyAccessGranted)
                }
                "requestDndAccess" -> {
                    val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)
                    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(intent)
                    result.success(true)
                }
                "hasNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        result.success(checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)
                    } else {
                        result.success(true)
                    }
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1001)
                    }
                    result.success(true)
                }
                "saveTextFile" -> {
                    if (pendingSaveResult != null) {
                        result.error("save_in_progress", "Another save is already in progress", null)
                    } else {
                        val fileName = call.argument<String>("fileName") ?: "focustrack_export.txt"
                        val content = call.argument<String>("content") ?: ""
                        val mimeType = call.argument<String>("mimeType") ?: "text/plain"
                        pendingSaveResult = result
                        pendingSaveContent = content.toByteArray(Charsets.UTF_8)
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, SAVE_TEXT_FILE_REQUEST_CODE)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode != SAVE_TEXT_FILE_REQUEST_CODE) {
            return
        }

        val result = pendingSaveResult
        val content = pendingSaveContent
        pendingSaveResult = null
        pendingSaveContent = null

        if (result == null) {
            return
        }

        val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
        if (uri == null || content == null) {
            result.success(null)
            return
        }

        try {
            contentResolver.openOutputStream(uri)?.use { output ->
                output.write(content)
                output.flush()
            } ?: throw IOException("Unable to open output stream")
            result.success(uri.toString())
        } catch (e: Exception) {
            result.error("save_failed", e.message, null)
        }
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = appOps.unsafeCheckOpNoThrow(
            AppOpsManager.OPSTR_GET_USAGE_STATS,
            Process.myUid(),
            packageName
        )
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun getUsageStats(startTime: Long, endTime: Long): List<Map<String, Any>> {
        if (!hasUsageStatsPermission()) return emptyList()

        val usageStatsManager = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val stats = usageStatsManager.queryUsageStats(
            UsageStatsManager.INTERVAL_DAILY, startTime, endTime
        )

        return stats
            .filter { it.totalTimeInForeground > 0 }
            .sortedByDescending { it.totalTimeInForeground }
            .map { stat ->
                mapOf(
                    "packageName" to stat.packageName,
                    "appName" to getAppLabel(stat.packageName),
                    "totalTimeMs" to stat.totalTimeInForeground,
                    "lastTimeUsed" to stat.lastTimeUsed,
                    "firstTimeStamp" to stat.firstTimeStamp,
                    "lastTimeStamp" to stat.lastTimeStamp
                )
            }
    }

    private fun getAppLabel(packageName: String): String {
        return try {
            val pm = packageManager
            val appInfo = pm.getApplicationInfo(packageName, 0)
            pm.getApplicationLabel(appInfo).toString()
        } catch (e: PackageManager.NameNotFoundException) {
            packageName.substringAfterLast(".")
                .replaceFirstChar { it.uppercase() }
        }
    }

    private fun getInstalledApps(): List<Map<String, String>> {
        val pm = packageManager
        val apps = pm.getInstalledApplications(PackageManager.GET_META_DATA)
        return apps
            .filter { (it.flags and ApplicationInfo.FLAG_SYSTEM) == 0 }
            .map { appInfo ->
                mapOf(
                    "packageName" to appInfo.packageName,
                    "appName" to pm.getApplicationLabel(appInfo).toString()
                )
            }
            .sortedBy { it["appName"]?.lowercase() }
    }
}
