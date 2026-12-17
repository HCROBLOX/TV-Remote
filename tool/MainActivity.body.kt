import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** Chuyển phím âm lượng vật lý cho Flutter khi người dùng bật tuỳ chọn. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var capture = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "rain_tv/volume")
        ch.setMethodCallHandler { call, result ->
            if (call.method == "enable") {
                capture = (call.arguments as? Boolean) ?: false
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        channel = ch
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (capture && (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)) {
            channel?.invokeMethod("vol", if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) 1 else -1)
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (capture && (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)) {
            return true
        }
        return super.onKeyUp(keyCode, event)
    }
}
