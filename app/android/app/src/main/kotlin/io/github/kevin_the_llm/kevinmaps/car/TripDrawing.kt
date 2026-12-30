package io.github.kevin_the_llm.kevinmaps.car

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.location.Location
import org.maplibre.android.camera.CameraPosition
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.location.LocationComponentActivationOptions
import org.maplibre.android.location.LocationComponentOptions
import org.maplibre.android.location.modes.CameraMode
import org.maplibre.android.location.modes.RenderMode
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.Style
import org.maplibre.android.style.layers.CircleLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.Property
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.LineString
import org.maplibre.geojson.Point
import uniffi.ferrostar.GeographicCoordinate
import uniffi.ferrostar.UserLocation

/** The colors of the trip, as on the phone. */
class TripColors(val styleName: String, val route: Int, val edge: Int)

val dayColors = TripColors("light", route = Color.rgb(0x6E, 0x3A, 0x7E), edge = Color.WHITE)
val nightColors = TripColors("dark", route = Color.rgb(0xDB, 0xAE, 0xE8), edge = Color.rgb(0x1D, 0x16, 0x13))

// As close and as tilted as the map on the phone.
private const val TRIP_ZOOM = 17.0
private const val TRIP_TILT = 45.0

/** Draws the route and the person on a map whose style has loaded, and moves the map with them. */
class TripDrawing(
    private val context: Context,
    private val map: MapLibreMap,
    private val style: Style,
    private val colors: TripColors,
) {
    private val routeLine = GeoJsonSource("trip-route")
    private val destination = GeoJsonSource("trip-destination")
    private var drawnRoute: List<GeographicCoordinate>? = null

    init {
        style.addSource(routeLine)
        style.addSource(destination)
        style.addLayer(routeLayer("trip-route-edge", width = 11f, colors.edge))
        style.addLayer(routeLayer("trip-route-line", width = 7f, colors.route))
        style.addLayer(destinationLayer())
        showPerson()
    }

    fun show(trip: MapTrip) {
        if (trip.route != drawnRoute) drawRoute(trip.route)
        map.locationComponent.forceLocationUpdate(androidLocation(trip.location))
        if (map.locationComponent.cameraMode == CameraMode.NONE) startFollowing(trip.location)
    }

    private fun drawRoute(route: List<GeographicCoordinate>) {
        drawnRoute = route
        val points = route.map { Point.fromLngLat(it.lng, it.lat) }
        routeLine.setGeoJson(LineString.fromLngLats(points))
        points.lastOrNull()?.let(destination::setGeoJson)
    }

    private fun routeLayer(id: String, width: Float, color: Int) = LineLayer(id, routeLine.id).withProperties(
        PropertyFactory.lineWidth(width),
        PropertyFactory.lineColor(color),
        PropertyFactory.lineJoin(Property.LINE_JOIN_ROUND),
        PropertyFactory.lineCap(Property.LINE_CAP_ROUND),
    )

    private fun destinationLayer() = CircleLayer("trip-destination-circle", destination.id).withProperties(
        PropertyFactory.circleRadius(10f),
        PropertyFactory.circleColor(colors.route),
        PropertyFactory.circleStrokeColor(colors.edge),
        PropertyFactory.circleStrokeWidth(3f),
    )

    // The trip gives the location, so the map asks Android for nothing.
    @SuppressLint("MissingPermission")
    private fun showPerson() {
        val look = LocationComponentOptions.builder(context).accuracyAlpha(0f).build()
        val options = LocationComponentActivationOptions.builder(context, style)
            .locationComponentOptions(look)
            .useDefaultLocationEngine(false)
            .build()
        val person = map.locationComponent
        person.activateLocationComponent(options)
        person.isLocationComponentEnabled = true
        person.renderMode = RenderMode.GPS
        person.cameraMode = CameraMode.NONE
    }

    /** Goes close first, because following a person only moves the map and never zooms. */
    private fun startFollowing(location: UserLocation) {
        val place = CameraPosition.Builder()
            .target(LatLng(location.coordinates.lat, location.coordinates.lng))
            .zoom(TRIP_ZOOM)
            .tilt(TRIP_TILT)
            .build()
        map.moveCamera(CameraUpdateFactory.newCameraPosition(place))
        map.locationComponent.cameraMode = CameraMode.TRACKING_GPS
    }

    private fun androidLocation(location: UserLocation) = Location("trip").apply {
        latitude = location.coordinates.lat
        longitude = location.coordinates.lng
        accuracy = location.horizontalAccuracy.toFloat()
        time = location.timestamp.toEpochMilli()
        location.courseOverGround?.let { bearing = it.degrees.toFloat() }
    }
}
