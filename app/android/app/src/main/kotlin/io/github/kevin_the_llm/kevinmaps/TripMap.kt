package io.github.kevin_the_llm.kevinmaps

import android.content.Context
import org.maplibre.android.MapLibre
import org.maplibre.android.offline.OfflineGeometryRegionDefinition
import org.maplibre.android.offline.OfflineManager
import org.maplibre.android.offline.OfflineRegion
import org.maplibre.android.offline.OfflineRegionDefinition
import org.maplibre.geojson.MultiLineString

/**
 * Keeps the map along the trip's route on the phone, so that it shows without a connection.
 *
 * There is only one such map, and only during a trip: it shows where the person went. When it
 * can't be saved, the trip goes on, and the map shows what the phone still has.
 */
class TripMap(private val context: Context) {
    private val maps by lazy {
        MapLibre.getInstance(context)
        OfflineManager.getInstance(context)
    }

    /** The map to save once the old one is gone, or null. */
    private var wantedMap: OfflineRegionDefinition? = null
    private var isTripOver = false

    /**
     * Saves the tiles that [lines] cross, a GeoJSON MultiLineString.
     *
     * MapLibre reads the tiles' address from a style. It looks for [styleAddress] among its saved
     * files first, so [style] goes there and the server doesn't need to have it.
     */
    fun save(styleAddress: String, style: String, lines: String) {
        isTripOver = false
        maps.putResourceWithUrl(styleAddress, style.toByteArray(), 0, 0, "", false)
        wantedMap = OfflineGeometryRegionDefinition(
            styleAddress,
            MultiLineString.fromJson(lines),
            0.0,
            MOST_DETAILED_ZOOM,
            context.resources.displayMetrics.density,
        )
        replaceSavedMap()
    }

    /** Deletes the saved map, and every tile that the map on the screen kept. */
    fun delete() {
        isTripOver = true
        wantedMap = null
        replaceSavedMap()
    }

    private fun replaceSavedMap() {
        maps.listOfflineRegions(object : OfflineManager.ListOfflineRegionsCallback {
            override fun onList(offlineRegions: Array<OfflineRegion>?) {
                offlineRegions?.forEach(::deleteMap)
                if (isTripOver) deleteLooseTiles()
                saveWantedMap()
            }

            override fun onError(error: String) = Unit
        })
    }

    private fun deleteMap(map: OfflineRegion) {
        map.setDownloadState(OfflineRegion.STATE_INACTIVE)
        map.delete(object : OfflineRegion.OfflineRegionDeleteCallback {
            override fun onDelete() = Unit

            // The next trip tries again.
            override fun onError(error: String) = Unit
        })
    }

    /**
     * MapLibre keeps the tiles of a deleted map for other maps, so they have to go on their own.
     * It does one thing after the other, so the map is gone by then.
     */
    private fun deleteLooseTiles() {
        maps.clearAmbientCache(object : OfflineManager.FileSourceCallback {
            override fun onSuccess() = Unit

            // The end of the next trip tries again.
            override fun onError(message: String) = Unit
        })
    }

    private fun saveWantedMap() {
        val map = wantedMap ?: return
        wantedMap = null
        maps.createOfflineRegion(map, ByteArray(0), object : OfflineManager.CreateOfflineRegionCallback {
            override fun onCreate(offlineRegion: OfflineRegion) =
                offlineRegion.setDownloadState(OfflineRegion.STATE_ACTIVE)

            override fun onError(error: String) = Unit
        })
    }

    private companion object {
        /** The server has no tiles beyond this one. */
        const val MOST_DETAILED_ZOOM = 15.0
    }
}
