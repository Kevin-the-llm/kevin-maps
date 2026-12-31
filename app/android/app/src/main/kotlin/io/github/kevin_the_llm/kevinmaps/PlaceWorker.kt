package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import android.location.Location
import android.location.LocationManager
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

private const val WORK_NAME = "share-place"

/** The shortest time that Android allows. It waits longer while the phone lies still. */
private const val MINUTES_BETWEEN_REPORTS = 15L

/** Longer than the phone takes to find itself, and the server to answer. */
private const val MOST_MILLISECONDS = 90_000L
private const val MILLISECONDS_BETWEEN_TRIES = 500L

/** Reports where the phone is every now and then, also while the app is closed. */
class PlaceWorker(context: Context, parameters: WorkerParameters) : CoroutineWorker(context, parameters) {
    override suspend fun doWork(): Result {
        reportPlace(applicationContext)
        // A report that got lost is made good by the next one.
        return Result.success()
    }

    companion object {
        fun start(context: Context) {
            val online = Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build()
            val work = PeriodicWorkRequestBuilder<PlaceWorker>(MINUTES_BETWEEN_REPORTS, TimeUnit.MINUTES)
                .setConstraints(online)
                // The app itself sends the first report.
                .setInitialDelay(MINUTES_BETWEEN_REPORTS, TimeUnit.MINUTES)
                .build()
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork(WORK_NAME, ExistingPeriodicWorkPolicy.CANCEL_AND_REENQUEUE, work)
        }

        fun stop(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(WORK_NAME)
        }
    }
}

/** Finds the phone and gives its position to the Dart side. Returns whether that heard it. */
suspend fun reportPlace(context: Context): Boolean = withContext(Dispatchers.Main) {
    // The Flutter engine and the Dart side work only on the main thread.
    withTimeoutOrNull(MOST_MILLISECONDS) {
        val location = findPlace(context) ?: return@withTimeoutOrNull false
        val channel = MapsEngine.get(context).placeChannel
        // The Dart side doesn't answer while it still starts.
        while (!report(channel, location)) delay(MILLISECONDS_BETWEEN_TRIES)
        true
    } ?: false
}

private suspend fun report(channel: PlaceChannel, location: Location): Boolean =
    suspendCancellableCoroutine { waiting -> channel.report(location) { waiting.resume(it) } }

/** Returns null while Android doesn't let the app see the location. */
private suspend fun findPlace(context: Context): Location? {
    if (!maySeeLocationNow(context)) return null
    return suspendCancellableCoroutine { waiting ->
        findLocation(context, oldProvider = LocationManager.NETWORK_PROVIDER) { waiting.resume(it) }
    }
}
