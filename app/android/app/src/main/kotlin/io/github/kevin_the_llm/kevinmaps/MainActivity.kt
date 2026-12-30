package io.github.kevin_the_llm.kevinmaps

import android.content.Intent
import io.flutter.embedding.engine.FlutterEngine
import io.github.kevin_the_llm.signin.KevinActivity

class MainActivity : KevinActivity() {
    private var tripChannel: TripChannel? = null
    private var linkChannel: LinkChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        tripChannel = TripChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        AlarmChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        linkChannel = LinkChannel(flutterEngine.dartExecutor.binaryMessenger).also { it.open(intent) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        linkChannel?.open(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        tripChannel?.close()
        tripChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
