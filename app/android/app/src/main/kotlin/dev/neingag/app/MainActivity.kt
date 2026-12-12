package dev.neingag.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

open class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val bridge = ApiBridge()
        MethodChannel(messenger, "neingag/api")
            .setMethodCallHandler { call, result -> bridge.handle(call, result) }
        MethodChannel(messenger, "neingag/app_icon")
            .setMethodCallHandler { call, result -> AppIconSwitcher.handle(this, call, result) }
    }

    override fun onStop() {
        super.onStop()
        // Switch the launcher entry only once the app is in the background:
        // changing the enabled launcher activity while it is on screen can
        // close the app on some launchers.
        AppIconSwitcher.applyPending(this)
    }
}

/** The same activity, listed in the launcher with the red app icon. */
class IconRedActivity : MainActivity()

/** The same activity, listed in the launcher with the midnight app icon. */
class IconMidnightActivity : MainActivity()

/** The same activity, listed in the launcher with the cream app icon. */
class IconCreamActivity : MainActivity()

/** The same activity, listed in the launcher with the black app icon. */
class IconBlackActivity : MainActivity()
