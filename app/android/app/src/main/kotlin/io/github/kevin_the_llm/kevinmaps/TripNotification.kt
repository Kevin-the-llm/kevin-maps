package io.github.kevin_the_llm.kevinmaps

import android.app.Notification
import android.content.Context
import com.stadiamaps.ferrostar.core.service.ForegroundNotificationBuilder
import uniffi.ferrostar.TripState

/** The notification during a trip. Android wants one while an app follows the location. */
class TripNotification(context: Context, private val onFirstBuilt: () -> Unit) :
    ForegroundNotificationBuilder(context) {
    override fun build(tripState: TripState?): Notification {
        // Ferrostar asks for the first one, and only that one, without a trip.
        if (tripState == null) onFirstBuilt()
        val endTrip = Notification.Action.Builder(null, "End trip", stopPendingIntent).build()
        return Notification.Builder(context, channelId)
            .setSmallIcon(R.drawable.trip_arrow)
            .setContentTitle(nextTurn(tripState))
            .setContentIntent(openPendingIntent)
            .addAction(endTrip)
            .setOngoing(true)
            // The next turn says where the person is, so a locked phone hides it.
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .build()
    }

    private fun nextTurn(tripState: TripState?): String {
        if (tripState is TripState.Complete) return "You have arrived"
        if (tripState !is TripState.Navigating) return "Starting the trip"
        return tripState.visualInstruction?.primaryContent?.text ?: "On the way"
    }
}
