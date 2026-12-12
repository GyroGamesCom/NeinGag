package dev.neingag.app

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Switches the home-screen icon by enabling exactly one of the launcher
 * activities declared in AndroidManifest.xml.
 *
 * The choice is applied when the app goes to the background
 * ([applyPending], called from MainActivity.onStop), so the launcher entry
 * the user is looking at never disappears under them.
 */
object AppIconSwitcher {
    /** Icon id (shared with Dart) → launcher activity. "auto" is the default. */
    private val activities = linkedMapOf(
        "auto" to MainActivity::class.java,
        "red" to IconRedActivity::class.java,
        "midnight" to IconMidnightActivity::class.java,
        "cream" to IconCreamActivity::class.java,
        "black" to IconBlackActivity::class.java,
    )

    @Volatile
    private var pending: String? = null

    fun handle(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> result.success(true)
            "get" -> result.success(pending ?: current(context))
            "set" -> {
                val icon = call.argument<String>("icon")
                if (icon == null || icon !in activities) {
                    result.error("bad_icon", "Unknown app icon: $icon", null)
                    return
                }
                pending = if (icon == current(context)) null else icon
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    /** The icon whose launcher activity is currently enabled. */
    private fun current(context: Context): String {
        val pm = context.packageManager
        for ((icon, cls) in activities) {
            val state = pm.getComponentEnabledSetting(ComponentName(context, cls))
            val enabled = when (state) {
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
                PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == "auto"
                else -> false
            }
            if (enabled) return icon
        }
        return "auto"
    }

    fun applyPending(context: Context) {
        val target = pending ?: return
        pending = null
        val pm = context.packageManager
        // Enable the new entry first so the app is never without one.
        pm.setComponentEnabledSetting(
            ComponentName(context, activities.getValue(target)),
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        for ((icon, cls) in activities) {
            if (icon == target) continue
            pm.setComponentEnabledSetting(
                ComponentName(context, cls),
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }
}
