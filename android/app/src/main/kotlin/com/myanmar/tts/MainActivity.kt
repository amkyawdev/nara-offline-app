package com.myanmar.tts

import android.content.Intent
import android.net.Uri
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterActivity
import com.myanmar.tts.core.NaraEngine
import com.myanmar.tts.platform.PlatformBridge
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var engine: NaraEngine? = null
    private var platformBridge: PlatformBridge? = null

    // Registered with the Activity Result API so the selection survives an
    // activity recreation while the system picker is open.
    private val imagePicker: ActivityResultLauncher<String> =
        registerForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris: List<Uri> ->
            platformBridge?.onImagesPicked(uris)
        }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val naraEngine = NaraEngine(applicationContext)
        engine = naraEngine
        val bridge = PlatformBridge(this, imagePicker)
        platformBridge = bridge
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.myanmar.tts/engine").setMethodCallHandler(naraEngine)
        EventChannel(messenger, "com.myanmar.tts/engine_events").setStreamHandler(naraEngine)
        MethodChannel(messenger, "com.myanmar.tts/app").setMethodCallHandler(bridge)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (platformBridge?.onRequestPermissionsResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (platformBridge?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        engine?.release()
        engine = null
        platformBridge = null
        super.onDestroy()
    }
}
