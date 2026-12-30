package io.github.kevin_the_llm.kevinmaps.car

import android.location.Location
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** A place that the driver can go to. */
data class CarPlace(
    val title: String,
    /** Its street and city. */
    val where: String,
    /** What the Dart side needs to go there. */
    val json: String,
)

/** What the Dart side answered. With a [problem] there is nothing else. */
data class CarAnswer(val problem: String? = null, val places: List<CarPlace> = emptyList())

/** Asks the Dart side, which knows the login and the server. car_desk.dart is the other side. */
class CarLine(messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "io.github.kevin_the_llm.kevinmaps/car")

    /** The Dart side takes a moment to start when the car opens the app. */
    private var isReady = false
    private val waitingQuestions = mutableListOf<() -> Unit>()

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "ready") {
                result.success(null)
                dartIsReady()
            } else {
                result.notImplemented()
            }
        }
    }

    fun askPlaces(onAnswer: (CarAnswer) -> Unit) = ask("places", emptyMap(), onAnswer)

    fun search(text: String, from: Location, onAnswer: (CarAnswer) -> Unit) =
        ask("search", mapOf("text" to text) + position(from), onAnswer)

    fun startTrip(place: CarPlace, from: Location, onAnswer: (CarAnswer) -> Unit) =
        ask("start", mapOf("place" to place.json) + position(from), onAnswer)

    private fun position(location: Location) =
        mapOf("latitude" to location.latitude, "longitude" to location.longitude)

    private fun ask(question: String, details: Map<String, Any>, onAnswer: (CarAnswer) -> Unit) {
        val askNow = { channel.invokeMethod(question, details, AnswerReader(onAnswer)) }
        if (isReady) askNow() else waitingQuestions.add(askNow)
    }

    private fun dartIsReady() {
        isReady = true
        waitingQuestions.forEach { askNow -> askNow() }
        waitingQuestions.clear()
    }
}

private class AnswerReader(private val onAnswer: (CarAnswer) -> Unit) : MethodChannel.Result {
    override fun success(result: Any?) {
        val answer = result as Map<*, *>
        val places = answer["places"] as List<*>? ?: emptyList<Any>()
        onAnswer(CarAnswer(answer["problem"] as String?, places.map { readPlace(it as Map<*, *>) }))
    }

    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) = failed()

    override fun notImplemented() = failed()

    private fun failed() = onAnswer(CarAnswer(problem = "That didn't work. Try again."))

    private fun readPlace(place: Map<*, *>) = CarPlace(
        title = place["title"] as String,
        where = place["where"] as String,
        json = place["place"] as String,
    )
}
