package io.github.kevin_the_llm.kevinmaps

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.Looper
import androidx.core.location.LocationListenerCompat
import androidx.core.location.LocationManagerCompat
import androidx.core.location.LocationRequestCompat
import com.stadiamaps.ferrostar.core.location.NavigationLocationProviding
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow

/**
 * Follows the phone during a trip, as exactly as it can. Check [maySeeLocationNow] first.
 *
 * Ferrostar's own AndroidLocationProvider doesn't say how exact it has to be. Android then saves
 * battery, and can be a whole block off: too far to notice that a turn is done.
 */
@SuppressLint("MissingPermission")
class TripLocation(context: Context) : NavigationLocationProviding {
    private val locations = context.getSystemService(LocationManager::class.java)

    override suspend fun lastLocation(): Location? = locations.getLastKnownLocation(chooseProvider())

    override fun locationUpdates(intervalMillis: Long): Flow<Location> = callbackFlow {
        val provider = chooseProvider()
        val listener = LocationListenerCompat { location -> trySend(location) }
        // The trip shows at once, and doesn't wait for the first new position.
        locations.getLastKnownLocation(provider)?.let { trySend(it) }
        LocationManagerCompat.requestLocationUpdates(
            locations,
            provider,
            exactRequest(intervalMillis),
            listener,
            Looper.getMainLooper(),
        )
        awaitClose { locations.removeUpdates(listener) }
    }

    private fun exactRequest(intervalMillis: Long): LocationRequestCompat =
        LocationRequestCompat.Builder(intervalMillis)
            .setQuality(LocationRequestCompat.QUALITY_HIGH_ACCURACY)
            .build()

    /** Android 12 and newer mix GPS with Wi-Fi and cell towers, which helps between tall buildings. */
    private fun chooseProvider(): String {
        val hasFused = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            locations.isProviderEnabled(LocationManager.FUSED_PROVIDER)
        return if (hasFused) LocationManager.FUSED_PROVIDER else LocationManager.GPS_PROVIDER
    }
}
