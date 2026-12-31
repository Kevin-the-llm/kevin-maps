package io.github.kevin_the_llm.kevinmaps.car

import android.content.Context
import android.location.Location
import android.location.LocationManager
import io.github.kevin_the_llm.kevinmaps.findLocation
import io.github.kevin_the_llm.kevinmaps.hasLocationPermission
import io.github.kevin_the_llm.kevinmaps.maySeeLocationNow

/** Finds where the car is, before there is a trip that follows it. */
class CarLocation(private val context: Context) {
    /** Calls [onFound], or [onProblem] with words for the driver. */
    fun find(onFound: (Location) -> Unit, onProblem: (String) -> Unit) {
        if (!hasLocationPermission(context)) {
            onProblem("Open Kevin Maps on your phone, and let it see where you are.")
            return
        }
        if (!maySeeLocationNow(context)) {
            onProblem("Open Kevin Maps on your phone once, and then try again here.")
            return
        }
        findLocation(context, oldProvider = LocationManager.GPS_PROVIDER) {
            if (it == null) onProblem("Your phone can't tell where you are yet.") else onFound(it)
        }
    }
}
