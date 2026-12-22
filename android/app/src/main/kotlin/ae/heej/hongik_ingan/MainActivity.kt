package ae.heej.hongik_ingan

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var highBrightness = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hongik_ingan/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "setHighBrightness") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                applyHighBrightness(call.arguments == true)
                result.success(null)
            }
    }

    override fun onPause() {
        if (highBrightness) {
            applyHighBrightness(false)
        }
        super.onPause()
    }

    private fun applyHighBrightness(enabled: Boolean) {
        highBrightness = enabled
        window.attributes = window.attributes.apply {
            screenBrightness = if (enabled) {
                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_FULL
            } else {
                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            }
        }
    }
}
