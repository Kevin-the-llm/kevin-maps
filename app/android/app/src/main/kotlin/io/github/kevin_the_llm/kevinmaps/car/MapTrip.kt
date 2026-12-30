package io.github.kevin_the_llm.kevinmaps.car

import com.stadiamaps.ferrostar.core.NavigationState
import uniffi.ferrostar.GeographicCoordinate
import uniffi.ferrostar.RouteDeviation
import uniffi.ferrostar.TripState
import uniffi.ferrostar.UserLocation

/** What the car's map draws of a trip. */
data class MapTrip(
    /** Where the tiles come from. */
    val mapServer: String,
    val route: List<GeographicCoordinate>,
    val location: UserLocation,
)

/** Returns null when no trip is going on. */
fun readMapTrip(state: NavigationState, mapServer: String): MapTrip? {
    val trip = state.tripState as? TripState.Navigating ?: return null
    // Off the route, the point on the route is not where the person is.
    val isOffRoute = trip.deviation is RouteDeviation.Deviation
    val location = if (isOffRoute) trip.userLocation else trip.snappedUserLocation
    return MapTrip(mapServer, state.routeGeometry, location)
}
