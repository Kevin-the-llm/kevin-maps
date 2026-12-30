package io.github.kevin_the_llm.kevinmaps.car

import androidx.car.app.CarContext
import androidx.car.app.navigation.NavigationManager
import androidx.car.app.navigation.NavigationManagerCallback
import com.stadiamaps.ferrostar.car.app.template.models.FerrostarTrip
import uniffi.ferrostar.TripState

/**
 * Tells the car about the trip, so that it can show the next turn behind the steering wheel.
 *
 * The car lets only one app guide at a time. When another one begins, it calls [onStop].
 */
class TripAnnouncer(private val carContext: CarContext, private val onStop: () -> Unit) {
    private val car = carContext.getCarService(NavigationManager::class.java)
    private var isAnnounced = false

    init {
        car.setNavigationManagerCallback(object : NavigationManagerCallback {
            override fun onStopNavigation() = onStop()
        })
    }

    fun tripChanged(trip: TripState) {
        if (trip !is TripState.Navigating) {
            tripEnded()
            return
        }
        if (!isAnnounced) car.navigationStarted()
        isAnnounced = true
        car.updateTrip(FerrostarTrip.Builder(carContext).setTripState(trip).build())
    }

    fun close() {
        tripEnded()
        car.clearNavigationManagerCallback()
    }

    private fun tripEnded() {
        if (isAnnounced) car.navigationEnded()
        isAnnounced = false
    }
}
