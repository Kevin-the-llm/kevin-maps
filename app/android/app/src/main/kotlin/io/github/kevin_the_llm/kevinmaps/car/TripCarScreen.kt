package io.github.kevin_the_llm.kevinmaps.car

import androidx.car.app.AppManager
import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.Action
import androidx.car.app.model.ActionStrip
import androidx.car.app.model.ListTemplate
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
import kotlinx.coroutines.launch
import uniffi.ferrostar.RouteDeviation
import uniffi.ferrostar.TripState

/**
 * The first screen in the car. During a trip it shows the next turn, the map and the time, also
 * when the phone started the trip. Else it shows places to go to.
 */
class TripCarScreen(carContext: CarContext, private val guide: TripGuide, private val line: CarLine) :
    Screen(carContext), DefaultLifecycleObserver {
    private val map = CarMap(carContext)
    private val announcer = TripAnnouncer(carContext, onStop = guide::stop)
    private val chooser = PlaceChooser(carContext, line, onChanged = ::invalidate)
    private var trip: TripState = TripState.Idle(null)

    init {
        lifecycle.addObserver(this)
    }

    override fun onCreate(owner: LifecycleOwner) {
        carContext.getCarService(AppManager::class.java).setSurfaceCallback(map)
        chooser.showSavedPlaces()
        lifecycleScope.launch { guide.state.collect(::tripChanged) }
    }

    override fun onDestroy(owner: LifecycleOwner) {
        announcer.close()
        map.close()
    }

    fun colorsChanged() = map.colorsChanged()

    override fun onGetTemplate(): Template {
        val currentTrip = trip
        if (currentTrip is TripState.Navigating) return showTrip(currentTrip)
        val problem = chooser.problem
        return if (problem == null) showPlaces() else showProblem(problem)
    }

    private fun tripChanged(state: NavigationState) {
        val hasBegun = trip !is TripState.Navigating && state.tripState is TripState.Navigating
        trip = state.tripState
        announcer.tripChanged(state.tripState)
        map.show(readMapTrip(state, guide.mapServer))
        // The search can still be open on top of this screen.
        if (hasBegun) screenManager.popToRoot()
        invalidate()
    }

    private fun showPlaces(): Template {
        val search = Action.Builder().setTitle("Search").setOnClickListener(::openSearch).build()
        val template = ListTemplate.Builder()
            .setTitle("Kevin Maps")
            .setHeaderAction(Action.APP_ICON)
            .setActionStrip(ActionStrip.Builder().addAction(search).build())
        if (chooser.isLoading) return template.setLoading(true).build()
        return template.setSingleList(chooser.buildList(whenEmpty = "You have no saved places yet.")).build()
    }

    private fun showProblem(problem: String): Template {
        val tryAgain = Action.Builder().setTitle("Try again").setOnClickListener(chooser::showSavedPlaces).build()
        return MessageTemplate.Builder(problem)
            .setTitle("Kevin Maps")
            .setHeaderAction(Action.APP_ICON)
            .addAction(tryAgain)
            .build()
    }

    private fun openSearch() = screenManager.push(SearchCarScreen(carContext, line))

    private fun showTrip(trip: TripState.Navigating): Template {
        val endTrip = Action.Builder().setTitle("End trip").setOnClickListener(guide::stop).build()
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
}
