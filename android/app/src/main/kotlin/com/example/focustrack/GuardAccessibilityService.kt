package com.focustrack.app

import android.accessibilityservice.AccessibilityService
import android.os.Handler
import android.os.Looper
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo

/**
 * Notices blocked apps the moment they open. While a friend's lock is on, it
 * also closes settings pages about FocusTrack, so it can't be switched off.
 *
 * It only looks at which app a window belongs to. Text is read in Android's
 * own settings and installer, only while locked, and only to find our name.
 */
class GuardAccessibilityService : AccessibilityService() {
    private val handler = Handler(Looper.getMainLooper())

    /** A limit can run out while the app is open, with no event to tell us. */
    private val tick = object : Runnable {
        override fun run() {
            check()
            handler.postDelayed(this, 2_000)
        }
    }

    private val settingsPackages = setOf(
        "com.android.settings",
        "com.samsung.accessibility",
        "com.samsung.android.lool",
        "com.samsung.android.sm",
        "com.miui.securitycenter",
        "com.google.android.packageinstaller",
        "com.android.packageinstaller",
        "com.google.android.permissioncontroller",
        "com.android.permissioncontroller",
    )

    /** The screen last opened in one of those. */
    private var settingsPage = ""

    override fun onServiceConnected() {
        handler.removeCallbacks(tick)
        handler.post(tick)
        // After a restart the slower checker starts first; one is enough.
        AppBlockerService.refresh(this)
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        val pkg = event.packageName?.toString() ?: return
        when (event.eventType) {
            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> {
                if (pkg in settingsPackages) settingsPage = event.className?.toString().orEmpty()
                check()
            }
            AccessibilityEvent.TYPE_WINDOWS_CHANGED -> check()
            // Settings pages fill in after they open.
            AccessibilityEvent.TYPE_WINDOW_CONTENT_CHANGED -> if (pkg in settingsPackages) check()
        }
    }

    private fun check() {
        if (AppLockActivity.isActive) return
        val guardSettings = BlockGuard.guardsSettings(this)
        // Every app on screen, so split screen isn't a way around.
        for (window in windows) {
            if (window.type != AccessibilityWindowInfo.TYPE_APPLICATION) continue
            val root = window.root ?: continue
            val pkg = root.packageName?.toString() ?: continue
            if (guardSettings && pkg in settingsPackages && mentionsUs(root)) {
                AppLockActivity.showProtected(this)
                return
            }
            val reason = BlockGuard.reason(this, pkg) ?: continue
            if (window.isInPictureInPictureMode) {
                root.performAction(AccessibilityNodeInfo.ACTION_DISMISS)
                continue
            }
            AppLockActivity.showBlocked(this, pkg, reason)
            return
        }
    }

    private fun mentionsUs(root: AccessibilityNodeInfo): Boolean {
        // Android keeps the text of these pages from us, so go by the name.
        if ("DeviceAdmin" in settingsPage) return true
        val label = getString(R.string.app_name)
        // Finds visible text and descriptions, ignoring case.
        if (root.findAccessibilityNodeInfosByText(label).isNotEmpty()) return true
        // Newer settings pages are built with Compose, which doesn't answer that.
        val queue = ArrayDeque(listOf(root))
        var seen = 0
        while (queue.isNotEmpty() && seen++ < 500) {
            val node = queue.removeFirst()
            if (node.text?.contains(label, ignoreCase = true) == true ||
                node.contentDescription?.contains(label, ignoreCase = true) == true
            ) return true
            for (i in 0 until node.childCount) node.getChild(i)?.let(queue::add)
        }
        return false
    }

    override fun onInterrupt() {}

    override fun onDestroy() {
        handler.removeCallbacks(tick)
        // Without us, the slower checker takes over.
        AppBlockerService.refresh(this)
        super.onDestroy()
    }
}
