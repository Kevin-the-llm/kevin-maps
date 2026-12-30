package io.github.kevin_the_llm.kevinmaps.car

import android.app.Presentation
import android.content.Context
import android.graphics.Rect
import android.os.Bundle
import android.view.Display
import org.maplibre.android.MapLibre
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapLibreMapOptions
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style

/** The window with the map. It draws the same style as the phone, from the same server. */
class CarMapWindow(context: Context, display: Display, private var isDark: Boolean) : Presentation(context, display) {
    private lateinit var mapView: MapView
    private var map: MapLibreMap? = null
    private var trip: MapTrip? = null
    private var freeArea: Rect? = null

    /** Null while a style loads. */
    private var drawing: TripDrawing? = null
    private var loadedServer: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        MapLibre.getInstance(context)
        val options = MapLibreMapOptions.createFromAttributes(context)
            // A window on such a display can't hold MapLibre's other kind of view.
            .textureMode(true)
            .compassEnabled(false)
            .logoEnabled(false)
        mapView = MapView(context, options)
        setContentView(mapView)
        mapView.onCreate(null)
        mapView.onStart()
        mapView.onResume()
        mapView.getMapAsync(::mapReady)
    }

    fun show(trip: MapTrip) {
        this.trip = trip
        if (trip.mapServer != loadedServer) loadStyle()
        drawing?.show(trip)
    }

    fun setDark(isDark: Boolean) {
        if (isDark == this.isDark) return
        this.isDark = isDark
        loadStyle()
    }

    /** Keeps the person in the middle of what the car's cards leave free. */
    fun setFreeArea(area: Rect) {
        freeArea = area
        val size = window?.decorView ?: return
        // The car can tell the area before the window has its size.
        if (size.width == 0) {
            size.post { freeArea?.let(::setFreeArea) }
            return
        }
        map?.setPadding(area.left, area.top, size.width - area.right, size.height - area.bottom)
    }

    /** Not [dismiss] alone, because MapLibre holds memory of its own. */
    fun close() {
        mapView.onPause()
        mapView.onStop()
        mapView.onDestroy()
        dismiss()
    }

    private fun mapReady(map: MapLibreMap) {
        this.map = map
        freeArea?.let(::setFreeArea)
        loadStyle()
    }

    private fun loadStyle() {
        val map = map ?: return
        val server = trip?.mapServer ?: return
        loadedServer = server
        drawing = null
        val colors = if (isDark) nightColors else dayColors
        val style = readStyle(colors.styleName).replace("{server}", server)
        map.setStyle(Style.Builder().fromJson(style)) { loadedStyle ->
            val newDrawing = TripDrawing(context, map, loadedStyle, colors)
            drawing = newDrawing
            trip?.let(newDrawing::show)
        }
    }

    /** Reads one of the styles in assets/map/, which Flutter puts into the app. */
    private fun readStyle(name: String): String =
        context.assets.open("flutter_assets/assets/map/$name.json").bufferedReader().use { it.readText() }
}
