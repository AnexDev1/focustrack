package com.focustrack.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Covers a blocked app, or a page that could uninstall FocusTrack or switch it
 * off. That page asks for the friend's password, and then does the uninstall
 * itself, so nobody has to find Android's device admin setting first.
 */
class AppLockActivity : Activity() {
    companion object {
        @Volatile
        var isActive = false

        private const val PACKAGE = "package"
        private const val REASON = "reason"
        private const val UNINSTALL = 1
        private const val PROTECT = 2

        fun showBlocked(context: Context, pkg: String, reason: String) = show(context) {
            putExtra(PACKAGE, pkg).putExtra(REASON, reason)
        }

        /** For a settings page that could switch FocusTrack off. */
        fun showProtected(context: Context) = show(context) { this }

        private fun show(context: Context, extras: Intent.() -> Intent) = context.startActivity(
            Intent(context, AppLockActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
                .extras()
        )
    }


    private var waiting = false

    // The blocker colours (TileTone.guard) from lib/design/tokens.dart.
    private val canvas get() = Color.parseColor("#512A98")
    private val ink get() = Color.WHITE
    private val muted get() = Color.parseColor("#E6FFFFFF")
    private val accent get() = Color.WHITE
    private val accentText get() = Color.WHITE

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        build()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        build()
    }

    override fun onResume() {
        super.onResume()
        isActive = true
    }

    override fun onPause() {
        isActive = false
        super.onPause()
    }

    override fun onStop() {
        super.onStop()
        // Never left behind another app, except while Android's own page answers.
        if (!waiting) finish()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = goHome()

    private fun goHome() {
        startActivity(
            Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        finish()
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    // --- With the password

    private fun askPassword(root: LinearLayout) {
        val note = text("", 14f, muted)
        val field = EditText(this).apply {
            hint = "Password"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            imeOptions = EditorInfo.IME_ACTION_DONE
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            setTextColor(ink)
            setHintTextColor(Color.parseColor("#B3FFFFFF"))
            textSize = 17f
            typeface = Typeface.DEFAULT // a password field is monospaced otherwise
            setPadding(dp(20), 0, dp(20), 0)
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#33FFFFFF")); cornerRadius = dp(18).toFloat()
            }
        }
        var busy = false
        fun submit() {
            val typed = field.text.toString()
            if (busy || typed.isEmpty()) return
            busy = true
            Thread {
                val answer = BlockGuard.checkPassword(this, typed)
                runOnUiThread {
                    busy = false
                    field.text.clear()
                    if (isFinishing) return@runOnUiThread
                    val retry = BlockGuard.retryAt(this)
                    when {
                        answer == BlockGuard.Answer.CORRECT -> build(unlocked = true)
                        retry > System.currentTimeMillis() -> note.text =
                            "Too many tries. You can try again at ${
                                android.text.format.DateFormat.getTimeFormat(this).format(retry + 59_000)
                            }."
                        else -> note.text = "That isn't the password."
                    }
                }
            }.start()
        }
        field.setOnEditorActionListener { _, _, _ -> submit(); true }
        root.addView(field, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(56)))
        root.addView(note.apply { setPadding(0, dp(8), 0, dp(4)) })
        root.addView(button("Continue", accent, canvas) { submit() })
        root.addView(button("Cancel", Color.TRANSPARENT, accentText) { goHome() })
    }

    private fun offerWayOut(root: LinearLayout) {
        root.addView(button("Uninstall FocusTrack", accent, canvas) { uninstall() })
        root.addView(button("Open the settings page", Color.TRANSPARENT, accentText) {
            BlockGuard.allowSettings(this, 5)
            finish()
        })
        root.addView(button("Keep FocusTrack", Color.TRANSPARENT, accentText) { goHome() })
    }

    /** Android refuses to uninstall a device admin, so that ends first. */
    private fun uninstall(triesLeft: Int = 20) {
        BlockGuard.allowSettings(this, 2)
        BlockGuard.releaseAdmin(this)
        if (BlockGuard.isAdmin(this) && triesLeft > 0) {
            window.decorView.postDelayed({ uninstall(triesLeft - 1) }, 100)
            return
        }
        waiting = true
        @Suppress("DEPRECATION") // The result says whether they changed their mind.
        startActivityForResult(
            Intent(Intent.ACTION_DELETE, Uri.parse("package:$packageName"))
                .putExtra(Intent.EXTRA_RETURN_RESULT, true),
            UNINSTALL
        )
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == UNINSTALL) {
            // Still here, so it was cancelled: offer the protection back.
            @Suppress("DEPRECATION")
            startActivityForResult(BlockGuard.adminRequest(this), PROTECT)
        } else if (requestCode == PROTECT) {
            BlockGuard.guardAgain(this)
            goHome()
        }
    }

    private fun build(unlocked: Boolean = false) {
        BlockGuard.load(this)
        val pkg = intent.getStringExtra(PACKAGE)
        val name = pkg?.let { BlockGuard.nameOf(it) ?: labelOf(it) }
        val who = BlockGuard.friend.ifEmpty { "your friend" }

        // Purple is the blocker's colour, in the light and the dark theme.
        window.statusBarColor = Color.parseColor("#7D46C4")
        window.navigationBarColor = canvas

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(Color.parseColor("#7D46C4"), canvas)
            )
            setPadding(dp(28), dp(24), dp(28), dp(20))
        }
        fun space(weight: Float) = root.addView(View(this), LinearLayout.LayoutParams(1, 0, weight))

        space(1f)
        root.addView(ImageView(this).apply {
            setImageDrawable(iconOf(pkg ?: packageName))
            contentDescription = null
        }, LinearLayout.LayoutParams(dp(88), dp(88)).apply { bottomMargin = dp(28) })
        root.addView(text(when {
            name != null -> "$name is blocked"
            unlocked -> "Unlocked"
            else -> "FocusTrack is protected"
        }, 28f, ink, true))
        root.addView(text(
            intent.getStringExtra(REASON)
                ?: if (unlocked) "What do you want to do?"
                else "Uninstalling it or turning it off needs the password $who set.",
            16f, muted
        ).apply { setPadding(0, dp(10), 0, 0) })
        space(1.4f)
        if (pkg == null) {
            if (unlocked) offerWayOut(root) else askPassword(root)
            show(root)
            return
        }
        root.addView(button("Close", accent, canvas) { goHome() })
        root.addView(button(
            if (BlockGuard.locked) "Enter $who's password" else "Open FocusTrack",
            Color.TRANSPARENT, accentText
        ) {
            BlockGuard.unlockRequest = pkg
            startActivity(
                Intent(this, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            )
            finish()
        })
        show(root)
    }

    /** Keeps everything above the keyboard, scrolling where it doesn't fit. */
    private fun show(root: LinearLayout) {
        val page = ScrollView(this).apply {
            isFillViewport = true
            background = root.background
            addView(root)
        }
        root.background = null
        page.setOnApplyWindowInsetsListener { view, insets ->
            val (top, bottom) = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val used = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.ime())
                used.top to used.bottom
            } else {
                @Suppress("DEPRECATION")
                insets.systemWindowInsetTop to insets.systemWindowInsetBottom
            }
            view.setPadding(0, top, 0, bottom)
            insets
        }
        setContentView(page)
    }

    private fun text(value: String, size: Float, color: Int, strong: Boolean = false) = TextView(this).apply {
        text = value
        textSize = size
        setTextColor(color)
        if (strong) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
        setLineSpacing(0f, 1.15f)
        gravity = Gravity.CENTER_HORIZONTAL
    }

    private fun button(label: String, fill: Int, color: Int, action: () -> Unit) =
        text(label, 16f, color, strong = true).apply {
            gravity = Gravity.CENTER
            background = GradientDrawable().apply { setColor(fill); cornerRadius = dp(26).toFloat() }
            layoutParams = LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(52)).apply { topMargin = dp(8) }
            isFocusable = true
            setOnClickListener { action() }
        }

    private fun labelOf(pkg: String) = try {
        packageManager.getApplicationLabel(packageManager.getApplicationInfo(pkg, 0)).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        pkg
    }

    private fun iconOf(pkg: String) = try {
        packageManager.getApplicationIcon(pkg)
    } catch (_: PackageManager.NameNotFoundException) {
        applicationInfo.loadIcon(packageManager)
    }
}
