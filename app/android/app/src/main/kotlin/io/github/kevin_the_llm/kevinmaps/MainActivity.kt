package io.github.kevin_the_llm.kevinmaps

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import androidx.lifecycle.lifecycleScope
import io.flutter.embedding.engine.FlutterEngine
import io.github.kevin_the_llm.signin.KevinActivity
import kotlinx.coroutines.launch
import uniffi.ferrostar.TripState

class MainActivity : KevinActivity() {
    private lateinit var engine: MapsEngine
    private var linkChannel: LinkChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        lifecycleScope.launch { engine.tripGuide.state.collect { keepScreenOnDuring(it.tripState) } }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = MapsEngine.get(this)
        engine.screenOpened(this)
        AlarmChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        linkChannel = LinkChannel(flutterEngine.dartExecutor.binaryMessenger).also { it.open(intent) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        linkChannel?.open(intent)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        engine.screenClosed(this)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun keepScreenOnDuring(trip: TripState) {
        if (trip is TripState.Navigating) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
    }
}
