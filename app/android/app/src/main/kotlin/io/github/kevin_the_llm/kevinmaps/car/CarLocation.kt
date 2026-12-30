package io.github.kevin_the_llm.kevinmaps.car

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat
import io.github.kevin_the_llm.kevinmaps.hasLocationPermission
import io.github.kevin_the_llm.kevinmaps.maySeeLocationNow

/** Finds where the car is, before there is a trip that follows it. */
class CarLocation(private val context: Context) {
    private val locations = context.getSystemService(LocationManager::class.java)

    /** Calls [onFound], or [onProblem] with words for the driver. */
    @SuppressLint("MissingPermission")
    fun find(onFound: (Location) -> Unit, onProblem: (String) -> Unit) {
        if (!hasLocationPermission(context)) {
            onProblem("Open Kevin Maps on your phone, and let it see where you are.")
            return
        }
        if (!maySeeLocationNow(context)) {
            onProblem("Open Kevin Maps on your phone once, and then try again here.")
            return
        }
        val neverCancelled = CancellationSignal()
        val mainThread = ContextCompat.getMainExecutor(context)
        LocationManagerCompat.getCurrentLocation(locations, bestProvider(), neverCancelled, mainThread) {
            if (it == null) onProblem("Your phone can't tell where you are yet.") else onFound(it)
        }
    }

    private fun bestProvider(): String {
        val hasFused = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            locations.isProviderEnabled(LocationManager.FUSED_PROVIDER)
        return if (hasFused) LocationManager.FUSED_PROVIDER else LocationManager.GPS_PROVIDER
    }
}
