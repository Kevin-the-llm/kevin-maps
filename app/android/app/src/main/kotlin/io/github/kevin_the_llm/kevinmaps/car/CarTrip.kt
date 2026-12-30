package io.github.kevin_the_llm.kevinmaps.car

import io.github.kevin_the_llm.kevinmaps.TripGuide
import kotlinx.coroutines.flow.MutableStateFlow

/** Where the car's screen finds the trip that the phone's app guides. */
object CarTrip {
    /** Null while the phone's app is closed. */
    val guide = MutableStateFlow<TripGuide?>(null)
}
