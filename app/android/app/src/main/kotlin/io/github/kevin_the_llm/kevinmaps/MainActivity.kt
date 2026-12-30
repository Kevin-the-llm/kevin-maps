package io.github.kevin_the_llm.kevinmaps

import io.flutter.embedding.engine.FlutterEngine
import io.github.kevin_the_llm.signin.KevinActivity

class MainActivity : KevinActivity() {
    private var tripChannel: TripChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tripChannel = TripChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        AlarmChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        tripChannel?.close()
        tripChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
