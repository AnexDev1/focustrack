package com.focustrack.app

import android.app.admin.DeviceAdminReceiver
import android.content.Context
import android.content.Intent

/**
 * Being a device admin is what makes Android refuse to uninstall or force stop
 * the app. It asks for no other power: res/xml/guard_admin.xml lists none.
 */
class GuardAdminReceiver : DeviceAdminReceiver() {
    /** The settings pages were only open to switch this on. */
    override fun onEnabled(context: Context, intent: Intent) = BlockGuard.guardAgain(context)

    override fun onDisableRequested(context: Context, intent: Intent): CharSequence {
        if (BlockGuard.guardsSettings(context)) {
            // Normally the page was covered before this; it is the last moment.
            AppLockActivity.showProtected(context)
            val who = BlockGuard.friend.ifEmpty { "your friend" }
            return "Only $who can turn this off. Open FocusTrack to enter the password."
        }
        return "FocusTrack can then be uninstalled, and your blocked apps opened."
    }
}
