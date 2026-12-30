package io.github.kevin_the_llm.kevinmaps.car

import androidx.car.app.AppManager
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.MessageTemplate
import androidx.car.app.model.Template
import androidx.car.app.navigation.model.MessageInfo
import androidx.car.app.navigation.model.NavigationTemplate
import androidx.car.app.navigation.model.RoutingInfo
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.lifecycleScope
import com.stadiamaps.ferrostar.car.app.template.models.FerrostarRoutingInfo
import com.stadiamaps.ferrostar.car.app.template.models.toCarTravelEstimate
import com.stadiamaps.ferrostar.core.NavigationState
import io.github.kevin_the_llm.kevinmaps.TripGuide
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import uniffi.ferrostar.RouteDeviation
import uniffi.ferrostar.TripState

/** The trip on the car's screen: the next turn, the map, and the time. The phone starts it. */
class TripCarScreen(carContext: CarContext) : Screen(carContext), DefaultLifecycleObserver {
    private val map = CarMap(carContext)
    private val announcer = TripAnnouncer(carContext, onStop = ::endTrip)
    private var trip: TripState = TripState.Idle(null)

    init {
        lifecycle.addObserver(this)
    }

    override fun onCreate(owner: LifecycleOwner) {
        carContext.getCarService(AppManager::class.java).setSurfaceCallback(map)
        lifecycleScope.launch { CarTrip.guide.collectLatest(::followGuide) }
    }

    override fun onDestroy(owner: LifecycleOwner) {
        announcer.close()
        map.close()
    }

    fun colorsChanged() = map.colorsChanged()

    override fun onGetTemplate(): Template {
        val currentTrip = trip
        if (currentTrip is TripState.Navigating) return showTrip(currentTrip)
        return MessageTemplate.Builder("Start a trip on your phone, and it shows here.")
            .setTitle("Kevin Maps")
            .setHeaderAction(Action.APP_ICON)
            .build()
    }

    private suspend fun followGuide(guide: TripGuide?) {
        if (guide == null) {
            tripChanged(NavigationState(), mapServer = "")
            return
        }
        guide.state.collect { tripChanged(it, guide.mapServer) }
    }

    private fun tripChanged(state: NavigationState, mapServer: String) {
        trip = state.tripState
        announcer.tripChanged(state.tripState)
        map.show(readMapTrip(state, mapServer))
        invalidate()
    }

    private fun showTrip(trip: TripState.Navigating): Template {
        val endTrip = Action.Builder().setTitle("End trip").setOnClickListener(::endTrip).build()
        return NavigationTemplate.Builder()
            .setActionStrip(ActionStrip.Builder().addAction(endTrip).build())
            .setNavigationInfo(nextTurn(trip))
            .setDestinationTravelEstimate(trip.progress.toCarTravelEstimate())
            .build()
    }

    private fun nextTurn(trip: TripState.Navigating): NavigationTemplate.NavigationInfo {
        if (trip.deviation is RouteDeviation.Deviation) {
            return MessageInfo.Builder("Off the route").setText("Finding a new one").build()
        }
        val turn = FerrostarRoutingInfo.Builder(carContext).setTripState(trip).build()
        return turn ?: RoutingInfo.Builder().setLoading(true).build()
    }

    /** The phone's app sees the end, and closes its own trip screen. */
    private fun endTrip() {
        CarTrip.guide.value?.stop()
    }
}
