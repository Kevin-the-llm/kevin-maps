package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import io.github.kevin_the_llm.kevinmaps.car.CarLine
import io.github.kevin_the_llm.signin.KevinEngine

/**
 * The app's Dart side with the parts that work without a screen. The phone's screen and the car's
 * screen share it, so both see the same trip. Use it on the main thread only.
 */
class MapsEngine private constructor(context: Context) {
    private val messenger = KevinEngine.get(context).dartExecutor.binaryMessenger
    val tripGuide = TripGuide(context)
    val carLine = CarLine(messenger)
    val placeChannel = PlaceChannel(context, messenger)

    private val openScreens = mutableSetOf<Any>()

    init {
        TripChannel(context, messenger, tripGuide)
    }

    fun screenOpened(screen: Any) {
        openScreens.add(screen)
    }

    /** Ends the trip with the last screen, on the phone or in the car: nobody could see it. */
    fun screenClosed(screen: Any) {
        openScreens.remove(screen)
        if (openScreens.isEmpty()) tripGuide.close()
    }

    companion object {
        private var engine: MapsEngine? = null

        fun get(context: Context): MapsEngine =
            engine ?: MapsEngine(context.applicationContext).also { engine = it }
    }
}
