package io.github.kevin_the_llm.kevinmaps.car

import android.content.Context
import android.graphics.Rect
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import androidx.car.app.CarContext
import androidx.car.app.SurfaceCallback
import androidx.car.app.SurfaceContainer

/**
 * Draws the map on the car's screen.
 *
 * The car gives a bare surface, and MapLibre needs a window. So this makes a display that draws
 * on the surface, and opens a [CarMapWindow] on it.
 */
class CarMap(private val carContext: CarContext) : SurfaceCallback {
    private var display: VirtualDisplay? = null
    private var window: CarMapWindow? = null
    private var freeArea: Rect? = null
    private var trip: MapTrip? = null

    fun show(trip: MapTrip?) {
        this.trip = trip
        if (trip != null) window?.show(trip)
    }

    fun colorsChanged() {
        window?.setDark(carContext.isDarkMode)
    }

    fun close() {
        window?.close()
        window = null
        display?.release()
        display = null
    }

    override fun onSurfaceAvailable(surfaceContainer: SurfaceContainer) {
        // A new size comes the same way, without the end of the old surface.
        close()
        val surface = surfaceContainer.surface ?: return
        val displays = carContext.getSystemService(Context.DISPLAY_SERVICE) as DisplayManager
        val newDisplay = displays.createVirtualDisplay(
            "Kevin Maps",
            surfaceContainer.width,
            surfaceContainer.height,
            surfaceContainer.dpi,
            surface,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY,
        )
        display = newDisplay
        val newWindow = CarMapWindow(carContext, newDisplay.display, carContext.isDarkMode)
        window = newWindow
        newWindow.show()
        freeArea?.let(newWindow::setFreeArea)
        trip?.let(newWindow::show)
    }

    /** The car's own cards cover the rest of the map. */
    override fun onVisibleAreaChanged(visibleArea: Rect) {
        freeArea = visibleArea
        window?.setFreeArea(visibleArea)
    }

    override fun onSurfaceDestroyed(surfaceContainer: SurfaceContainer) = close()
}
