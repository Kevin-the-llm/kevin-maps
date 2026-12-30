package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import android.speech.tts.TextToSpeech
import com.stadiamaps.ferrostar.core.AndroidTtsObserver
import com.stadiamaps.ferrostar.core.AndroidTtsStatusListener
import com.stadiamaps.ferrostar.core.CorrectiveAction
import com.stadiamaps.ferrostar.core.CustomRouteProvider
import com.stadiamaps.ferrostar.core.FerrostarCore
import com.stadiamaps.ferrostar.core.RouteDeviationHandler
import com.stadiamaps.ferrostar.core.http.HttpClientProvider
import com.stadiamaps.ferrostar.core.http.IResponse
import com.stadiamaps.ferrostar.core.location.AndroidLocationProvider
import uniffi.ferrostar.CourseFiltering
import uniffi.ferrostar.NavigationControllerConfig
import uniffi.ferrostar.Route
import uniffi.ferrostar.RouteDeviationTracking
import uniffi.ferrostar.RouteRequest
import uniffi.ferrostar.TripState
import uniffi.ferrostar.WaypointAdvanceMode
import uniffi.ferrostar.createOsrmResponseParser
import uniffi.ferrostar.stepAdvanceDistanceEntryAndExit
import uniffi.ferrostar.stepAdvanceDistanceToEndOfStep

/**
 * Follows a trip on its route and says each turn. Ferrostar does the work.
 *
 * It never asks a server for anything: the app's Dart side gets every route.
 */
class TripGuide(context: Context) : AndroidTtsStatusListener {
    // Valhalla writes the points of a route with 6 decimals.
    private val routeParser = createOsrmResponseParser(6u)
    private val voice = AndroidTtsObserver(context, statusObserver = this)
    private val ferrostar = makeFerrostar(context)

    /** The trip that begins when the voice is ready, or null. */
    private var waitingRoute: Route? = null

    val state get() = ferrostar.state

    /** Where the map of the trip comes from. The car's screen draws its own. */
    var mapServer = ""
        private set

    /** Starts a trip on the first route in [routeAnswer], in Valhalla's OSRM format. */
    fun start(routeAnswer: String, mapServer: String) {
        this.mapServer = mapServer
        val route = readRoute(routeAnswer)
        // The voice outlives a trip, and the screen of a new trip shows it as on.
        voice.setMuted(false)
        // After close(), the voice is gone but still counts as initialized.
        if (voice.tts != null && voice.isInitializedSuccessfully) {
            ferrostar.startNavigation(route)
            return
        }
        // The first words come at once, and a voice that still starts would miss them.
        waitingRoute = route
        // A voice that failed on an earlier trip can still be set, and would not start again.
        val voiceFailedBefore = voice.initStatus != null
        if (voiceFailedBefore) voice.shutdown()
        if (voice.tts == null) voice.start()
    }

    /** Goes on with another route. Does nothing when the trip ended in the meantime. */
    fun replaceRoute(routeAnswer: String) {
        if (state.value.tripState is TripState.Navigating) ferrostar.replaceRoute(readRoute(routeAnswer))
    }

    fun setMuted(isMuted: Boolean) = voice.setMuted(isMuted)

    fun stop() {
        waitingRoute = null
        ferrostar.stopNavigation()
    }

    /** Ends the trip and lets go of the phone's voice. The next trip starts it again. */
    fun close() {
        stop()
        voice.shutdown()
    }

    /** Also comes when the phone has no voice. Then the trip goes on in silence. */
    override fun onTtsInitialized(tts: TextToSpeech?, status: Int) {
        val route = waitingRoute ?: return
        waitingRoute = null
        ferrostar.startNavigation(route)
    }

    override fun onTtsShutdownAndRelease() = Unit

    override fun onTtsSpeakError(utteranceId: String, status: Int) = Unit

    private fun readRoute(routeAnswer: String): Route = routeParser.parseResponse(routeAnswer.toByteArray()).first()

    private fun makeFerrostar(context: Context): FerrostarCore {
        val core = FerrostarCore(
            customRouteProvider = CustomRouteProvider { _, _ -> emptyList() },
            httpClient = NoHttpClient,
            locationProvider = AndroidLocationProvider(context),
            navigationControllerConfig = tripRules(),
            foregroundServiceManager = TripService(context),
        )
        core.spokenInstructionObserver = voice
        // The Dart side sees that the person left the route, and asks for a new one.
        core.deviationHandler = RouteDeviationHandler { _, _, _ -> CorrectiveAction.DoNothing }
        return core
    }

    /** When a turn counts as done, and when the person is off the route. In meters. */
    private fun tripRules() = NavigationControllerConfig(
        waypointAdvance = WaypointAdvanceMode.WaypointWithinRange(100.0),
        stepAdvanceCondition = stepAdvanceDistanceEntryAndExit(30u, 5u, 32u),
        arrivalStepAdvanceCondition = stepAdvanceDistanceToEndOfStep(10u, 32u),
        routeDeviationTracking = RouteDeviationTracking.StaticThreshold(15u, 50.0),
        snappedLocationCourseFiltering = CourseFiltering.SNAP_TO_ROUTE,
    )
}

/** Ferrostar wants a way to reach a server. Kevin Maps gives it none. */
private object NoHttpClient : HttpClientProvider {
    override suspend fun call(request: RouteRequest): IResponse =
        throw UnsupportedOperationException("Kevin Maps asks for routes itself")
}
