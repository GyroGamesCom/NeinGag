package dev.neingag.app

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val bridge = ApiBridge()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "neingag/api")
            .setMethodCallHandler { call, result -> bridge.handle(call, result) }
    }
}
