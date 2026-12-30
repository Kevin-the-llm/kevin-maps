package io.github.kevin_the_llm.kevinmaps

import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Hands on the links that other apps open. app_links.dart is the other side. */
class LinkChannel(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/links")

    /** Waits here until somebody is signed in and the map shows. */
    private var waitingLink: String? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                result.success(waitingLink)
                waitingLink = null
            } else {
                result.notImplemented()
            }
        }
    }

    fun open(intent: Intent) {
        // The list of recent apps sends the first link again.
        val isOld = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (isOld || intent.action != Intent.ACTION_VIEW) return
        waitingLink = intent.dataString ?: return
        channel.invokeMethod("arrived", null)
    }
}
