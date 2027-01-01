package com.app.resolve

import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // With a physical keyboard, Android outlines the focused view in green.
        // That view is the whole app, which shows focus by itself.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            findViewById<View>(FLUTTER_VIEW_ID)?.defaultFocusHighlightEnabled = false
        }
    }

    // The widget's links are handled in main.dart. Flutter's own handling would
    // also open a second Home on top of whatever is open.
    override fun shouldHandleDeeplinking() = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // See lib/core/keep_awake.dart.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "resolve/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "keepAwake") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
    }
}
