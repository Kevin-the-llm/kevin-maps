package io.github.kevin_the_llm.kevinmaps

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import androidx.core.content.ContextCompat
import androidx.core.location.LocationManagerCompat

/**
 * Finds once where the phone is, and gives null when it can't tell. Android 12 and newer mix GPS,
 * Wi-Fi and cell towers. An older one asks only [oldProvider]. Check [maySeeLocationNow] first.
 */
fun findLocation(context: Context, oldProvider: String, onAnswer: (Location?) -> Unit) {
    val locations = context.getSystemService(LocationManager::class.java)
    val hasFused = Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
        locations.isProviderEnabled(LocationManager.FUSED_PROVIDER)
    val firstProvider = if (hasFused) LocationManager.FUSED_PROVIDER else oldProvider
    askProvider(context, firstProvider) { location ->
        if (location != null || firstProvider == LocationManager.GPS_PROVIDER) {
            onAnswer(location)
        } else {
            // To save battery, Android may have asked only Wi-Fi and cell towers, which can know nothing.
            askProvider(context, LocationManager.GPS_PROVIDER, onAnswer)
        }
    }
}

/** Gives null after 30 seconds, or at once when the provider is off or missing. */
@SuppressLint("MissingPermission")
private fun askProvider(context: Context, provider: String, onAnswer: (Location?) -> Unit) {
    val locations = context.getSystemService(LocationManager::class.java)
    if (!locations.isProviderEnabled(provider)) return onAnswer(null)
    val neverCancelled = CancellationSignal()
    val mainThread = ContextCompat.getMainExecutor(context)
    LocationManagerCompat.getCurrentLocation(locations, provider, neverCancelled, mainThread, onAnswer)
}
