package io.github.kevin_the_llm.kevinmaps.car

import androidx.car.app.CarContext
import androidx.car.app.Screen
import androidx.car.app.model.Action
import androidx.car.app.model.SearchTemplate
import androidx.car.app.model.Template

/** Searches for a place. The car takes the words, typed while parked or spoken. */
class SearchCarScreen(carContext: CarContext, line: CarLine) : Screen(carContext) {
    private val chooser = PlaceChooser(carContext, line, onChanged = ::invalidate)
    private var hasSearched = false

    override fun onGetTemplate(): Template {
        val template = SearchTemplate.Builder(searchCallback)
            .setHeaderAction(Action.BACK)
            .setSearchHint("Search for a place or address")
            .setShowKeyboardByDefault(!hasSearched)
        if (!hasSearched) return template.build()
        if (chooser.isLoading) return template.setLoading(true).build()
        return template.setItemList(chooser.buildList(whenEmpty = chooser.problem ?: "Nothing found.")).build()
    }

    private val searchCallback = object : SearchTemplate.SearchCallback {
        override fun onSearchSubmitted(searchText: String) {
            if (searchText.isBlank()) return
            hasSearched = true
            chooser.search(searchText)
        }
    }
}
