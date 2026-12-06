package com.myanmar.tts

import io.flutter.embedding.android.FlutterActivity
import com.myanmar.tts.core.NaraEngine
import com.myanmar.tts.platform.PlatformBridge
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var engine: NaraEngine? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val naraEngine = NaraEngine(applicationContext)
        engine = naraEngine
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.myanmar.tts/engine").setMethodCallHandler(naraEngine)
        EventChannel(messenger, "com.myanmar.tts/engine_events").setStreamHandler(naraEngine)
        MethodChannel(messenger, "com.myanmar.tts/app")
            .setMethodCallHandler(PlatformBridge(applicationContext))
    }

    override fun onDestroy() {
        engine?.release()
        engine = null
        super.onDestroy()
    }
}
