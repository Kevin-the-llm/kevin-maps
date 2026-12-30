package io.github.kevin_the_llm.kevinmaps.car

import android.location.Location
import androidx.car.app.CarContext
import androidx.car.app.constraints.ConstraintManager
import androidx.car.app.model.ItemList
import androidx.car.app.model.Row

/**
 * A list of places on the car's screen, and the trip that starts with a tap on one.
 * Calls [onChanged] when the screen has to show something else.
 */
class PlaceChooser(
    private val carContext: CarContext,
    private val line: CarLine,
    private val onChanged: () -> Unit,
) {
    private val location = CarLocation(carContext)

    /** Null while an answer is on its way. */
    private var answer: CarAnswer? = null

    val isLoading get() = answer == null

    val problem get() = answer?.problem

    /** Shows home, work, the other saved places and the last searches. */
    fun showSavedPlaces() {
        show(null)
        line.askPlaces(::show)
    }

    fun search(text: String) {
        show(null)
        findLocation { here -> line.search(text, here, ::show) }
    }

    /** The trip shows by itself, once it has begun. */
    private fun startTrip(place: CarPlace) {
        val places = answer
        show(null)
        findLocation { here ->
            line.startTrip(place, here) { started ->
                show(if (started.problem == null) places else started)
            }
        }
    }

    /** As many places as the car allows, which is few while driving. */
    fun buildList(whenEmpty: String): ItemList {
        val limits = carContext.getCarService(ConstraintManager::class.java)
        val mostRows = limits.getContentLimit(ConstraintManager.CONTENT_LIMIT_TYPE_LIST)
        val list = ItemList.Builder().setNoItemsMessage(whenEmpty)
        answer?.places.orEmpty().take(mostRows).forEach { list.addItem(buildRow(it)) }
        return list.build()
    }

    private fun buildRow(place: CarPlace): Row {
        val row = Row.Builder().setTitle(place.title).setOnClickListener { startTrip(place) }
        if (place.where.isNotEmpty()) row.addText(place.where)
        return row.build()
    }

    private fun findLocation(onFound: (Location) -> Unit) =
        location.find(onFound, onProblem = { show(CarAnswer(problem = it)) })

    private fun show(answer: CarAnswer?) {
        this.answer = answer
        onChanged()
    }
}
