package io.github.kevin_the_llm.kevinmaps

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.AlarmClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Sets an alarm in the phone's clock app. phone_alarm.dart is the other side. */
class AlarmChannel(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    init {
        MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/alarm").setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "set") return result.notImplemented()
        val alarm = Intent(AlarmClock.ACTION_SET_ALARM)
            .putExtra(AlarmClock.EXTRA_HOUR, call.argument<Int>("hour"))
            .putExtra(AlarmClock.EXTRA_MINUTES, call.argument<Int>("minute"))
            .putExtra(AlarmClock.EXTRA_MESSAGE, call.argument<String>("label"))
            .putExtra(AlarmClock.EXTRA_SKIP_UI, true)
        result.success(open(alarm))
    }

    /** Returns whether a clock app took the alarm. */
    private fun open(alarm: Intent): Boolean {
        return try {
            activity.startActivity(alarm)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: SecurityException) {
            false
        }
    }
}
