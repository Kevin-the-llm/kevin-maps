package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import uniffi.ferrostar.ParsingException
import uniffi.ferrostar.TripState

/** Connects lib/data/phone_trip_guide.dart to the [TripGuide]. */
class TripChannel(private val context: Context, messenger: BinaryMessenger, private val guide: TripGuide) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val map = TripMap(context)
    private val calls = MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/trip")
    private val updates = EventChannel(messenger, "io.github.kevin_the_llm.kevinmaps/trip_updates")
    private var listener: EventChannel.EventSink? = null

    init {
        calls.setMethodCallHandler(this)
        updates.setStreamHandler(this)
        // As long as the app's process, like the Dart side.
        CoroutineScope(Dispatchers.Main).launch {
            guide.state.map { it.tripState }.collect(::tripChanged)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "start" -> start(call)
                "replaceRoute" -> guide.replaceRoute(call.arguments as String)
                "setMuted" -> guide.setMuted(call.arguments as Boolean)
                "saveMap" -> saveMap(call)
                "stop" -> stop()
                else -> return result.notImplemented()
            }
            result.success(null)
        } catch (error: ParsingException) {
            // Without the error's words, which could hold a part of the trip.
            result.error("bad_route", "The route could not be read", null)
        } catch (error: SecurityException) {
            result.error("no_location", "The app may not see the location", null)
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        listener = events
        events.success(describeTrip(guide.state.value.tripState))
    }

    override fun onCancel(arguments: Any?) {
        listener = null
    }

    private fun start(call: MethodCall) {
        if (!maySeeLocationNow(context)) throw SecurityException()
        guide.start(call.argument("route")!!, call.argument("mapServer")!!)
    }

    private fun saveMap(call: MethodCall) {
        map.save(call.argument("styleAddress")!!, call.argument("style")!!, call.argument("lines")!!)
    }

    private fun stop() {
        guide.stop()
        map.delete()
    }

    private fun tripChanged(tripState: TripState) {
        listener?.success(describeTrip(tripState))
    }
}
