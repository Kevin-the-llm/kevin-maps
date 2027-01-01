package io.github.kevin_the_llm.kevinmaps

import uniffi.ferrostar.LaneInfo
import uniffi.ferrostar.RouteDeviation
import uniffi.ferrostar.TripState
import uniffi.ferrostar.VisualInstructionContent

private const val SOON_METERS = 400.0

/** Writes a trip's state the way lib/data/trip_guide.dart reads it. */
fun describeTrip(tripState: TripState): Map<String, Any?> = when (tripState) {
    is TripState.Idle -> mapOf("phase" to "stopped")
    is TripState.Complete -> mapOf("phase" to "arrived")
    is TripState.Navigating -> describeNavigation(tripState)
}

private fun describeNavigation(trip: TripState.Navigating): Map<String, Any?> {
    val isOffRoute = trip.deviation is RouteDeviation.Deviation
    // Off the route, the point on the route is not where the person is.
    val location = if (isOffRoute) trip.userLocation else trip.snappedUserLocation
    return mapOf(
        "phase" to "going",
        "latitude" to location.coordinates.lat,
        "longitude" to location.coordinates.lng,
        "heading" to location.courseOverGround?.degrees?.toInt(),
        "metersPerSecond" to trip.userLocation.speed?.value,
        "isOffRoute" to isOffRoute,
        "metersToTurn" to trip.progress.distanceToNextManeuver,
        "metersLeft" to trip.progress.distanceRemaining,
        "secondsLeft" to trip.progress.durationRemaining,
        "stopsLeft" to trip.remainingWaypoints.size,
        "turn" to trip.visualInstruction?.primaryContent?.let(::describeTurn),
        "lanes" to trip.visualInstruction?.subContent?.laneInfo.orEmpty().map(::describeLane),
        "turnAfter" to turnAfter(trip)?.let(::describeTurn),
    )
}

/** The turn after the next one, when it follows so soon that the person has to know. */
private fun turnAfter(trip: TripState.Navigating): VisualInstructionContent? {
    val stepAfterTurn = trip.remainingSteps.getOrNull(1) ?: return null
    if (stepAfterTurn.distance > SOON_METERS) return null
    return stepAfterTurn.visualInstructions.firstOrNull()?.primaryContent
}

private fun describeTurn(turn: VisualInstructionContent): Map<String, Any?> = mapOf(
    "text" to turn.text,
    "type" to turn.maneuverType?.name,
    "direction" to turn.maneuverModifier?.name,
)

/** The direction to take from this lane, or else the first one that it allows. */
private fun describeLane(lane: LaneInfo): Map<String, Any?> = mapOf(
    "leadsToTurn" to lane.active,
    "direction" to (lane.activeDirection ?: lane.directions.firstOrNull()),
)
