package io.github.kevin_the_llm.kevinmaps

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.github.kevin_the_llm.kevinmaps.car.CarTrip
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch
import uniffi.ferrostar.ParsingException
import uniffi.ferrostar.TripState

/** Connects lib/data/phone_trip_guide.dart to the [TripGuide]. */
class TripChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler, EventChannel.StreamHandler {
    private val guide = TripGuide(activity.applicationContext)
    private val map = TripMap(activity.applicationContext)
    private val calls = MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/trip")
    private val updates = EventChannel(messenger, "io.github.kevin_the_llm.kevinmaps/trip_updates")
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var listener: EventChannel.EventSink? = null

    init {
        calls.setMethodCallHandler(this)
        updates.setStreamHandler(this)
        CarTrip.guide.value = guide
        scope.launch {
            guide.state.map { it.tripState }.collect(::tripChanged)
        }
    }

    /** Ends the trip with the app: without its screen nobody can see or end it. */
    fun close() {
        scope.cancel()
        calls.setMethodCallHandler(null)
        updates.setStreamHandler(null)
        CarTrip.guide.value = null
        guide.close()
        map.delete()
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
        val permission = activity.checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)
        // Android ends an app that follows the location in the background without it.
        if (permission != PackageManager.PERMISSION_GRANTED) throw SecurityException()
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
        if (tripState is TripState.Navigating) {
            activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        listener?.success(describeTrip(tripState))
    }
}
