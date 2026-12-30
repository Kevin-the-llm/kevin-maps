package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.stadiamaps.ferrostar.core.NavigationState
import com.stadiamaps.ferrostar.core.service.FerrostarForegroundServiceManager
import com.stadiamaps.ferrostar.core.service.ForegroundServiceManager

/**
 * Keeps the trip going while the app is in the background, with Ferrostar's service.
 *
 * Android ends the whole app when a service stops before it shows its notification. So a trip
 * that ends that early stops its service a moment later. Called on the main thread.
 */
class TripService(context: Context) : ForegroundServiceManager {
    private val mainThread = Handler(Looper.getMainLooper())
    private val notification = TripNotification(context, onFirstBuilt = ::firstNotificationBuilt)
    private val ferrostarService = FerrostarForegroundServiceManager(context, notification)

    private var isStarting = false
    private var stopsAfterStart = false

    override fun startService(stopNavigation: () -> Unit) {
        stopsAfterStart = false
        if (isStarting) return
        ferrostarService.startService(stopNavigation)
        isStarting = true
    }

    override fun stopService() {
        if (isStarting) {
            stopsAfterStart = true
            return
        }
        ferrostarService.stopService()
    }

    override fun onNavigationStateUpdated(state: NavigationState) = ferrostarService.onNavigationStateUpdated(state)

    /** Ferrostar shows the notification right after this, so the rest waits for the next turn of the main thread. */
    private fun firstNotificationBuilt() {
        mainThread.post(::serviceStarted)
    }

    private fun serviceStarted() {
        isStarting = false
        if (stopsAfterStart) ferrostarService.stopService()
        stopsAfterStart = false
    }
}
