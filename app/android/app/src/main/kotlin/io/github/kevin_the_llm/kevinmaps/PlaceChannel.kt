package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import android.location.Location
import android.location.LocationManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * For sharing where the person is. The Dart side knows the server and with whom to share.
 * place_reporter.dart is the other side.
 */
class PlaceChannel(private val context: Context, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/place")
    private val choice = SharingChoice(context)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "readChoice" -> result.success(choice.read())
            "start" -> {
                choice.write(call.arguments as String)
                PlaceWorker.start(context)
                result.success(null)
            }
            "stop" -> {
                choice.write(null)
                PlaceWorker.stop(context)
                result.success(null)
            }
            "find" -> find(result)
            else -> result.notImplemented()
        }
    }

    /** Gives a position to the Dart side, which sends it. [onDone] tells whether it was listening. */
    fun report(location: Location, onDone: (Boolean) -> Unit) =
        channel.invokeMethod("report", describe(location), ReportResult(onDone))

    private fun find(result: MethodChannel.Result) {
        if (!maySeeLocationNow(context)) return result.success(null)
        findLocation(context, oldProvider = LocationManager.NETWORK_PROVIDER) {
            result.success(it?.let(::describe))
        }
    }

    private fun describe(location: Location) =
        mapOf("latitude" to location.latitude, "longitude" to location.longitude)
}

/** With whom the person shares, and until when, as the Dart side wrote it. */
class SharingChoice(context: Context) {
    private val settings = context.getSharedPreferences("sharing", Context.MODE_PRIVATE)

    fun read(): String? = settings.getString("choice", null)

    fun write(choice: String?) = settings.edit().putString("choice", choice).apply()
}

private class ReportResult(private val onDone: (Boolean) -> Unit) : MethodChannel.Result {
    override fun success(result: Any?) = onDone(true)

    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) = onDone(false)

    override fun notImplemented() = onDone(false)
}
