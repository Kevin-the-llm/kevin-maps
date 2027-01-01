import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/map_style.dart';
import '../data/models.dart';
import '../data/road_news.dart';
import '../data/routes_api.dart';
import 'person_face.dart';

const _openingZoom = 12.0;

/// Marks a crash or roadwork, on the light and the dark map.
const _eventColor = Color(0xFFD9730D);

/// How much room stays around what the map fits.
const _fitMargin = 40.0;

/// How the map looks during a trip: close, and tilted to show more ahead.
const _tripZoom = 17.0;
const _tripTilt = 45.0;

/// The time between two positions, so that the map glides from one to the next.
const _tripMoveTime = Duration(seconds: 1);

/// The layer of the map's style with the names of places.
const _placesLayer = 'pois';

/// How far beside a name a finger may land, in logical pixels.
const _tapReach = 16.0;

/// How far a mouse may move between its press and the end of a click.
const _clickReach = 8.0;

/// What the map library answers when the map is closing or starts again.
const _mapNotReady = 'MAP_NOT_READY';

/// How long the map takes to notice its new size, after a card opens below it.
/// A move that starts before that ends in the wrong place.
const _resizeTime = Duration(milliseconds: 100);

/// The copy of MapLibre GL JS that tool/fetch_map_library.sh puts on the website.
/// The browser takes a name without "./" for a package, and refuses it.
const _ownLibrary = MapLibreJsSource.urls(
  scriptUrl: './maplibre/maplibre-gl.mjs',
  styleUrl: './maplibre/maplibre-gl.css',
);

/// Tells the map where its web library is. Runs before the first map.
void useOwnMapLibrary() => MapLibreMap.webLibrarySource = _ownLibrary;

/// Where the map has to go. A new one moves the map again, even to the same
/// point, because the person can have moved the map away.
sealed class MapMove {}

/// Puts one point in the middle.
class MoveToPoint extends MapMove {
  MoveToPoint(this.point, this.zoom);

  final GeoPoint point;

  /// Null keeps the map as close as it is.
  final double? zoom;
}

/// Fits all of these points on the map, below what covers its top.
class MoveToFit extends MapMove {
  MoveToFit(this.points, {required this.coveredTop});

  final List<GeoPoint> points;
  final double coveredTop;
}

/// Keeps the person in the middle during a trip, with the way ahead up.
class MoveWithPerson extends MapMove {
  MoveWithPerson(this.point, this.heading);

  final GeoPoint point;

  /// In degrees from north, or null when they stand still.
  final double? heading;
}

/// The name of a place, as the map has it written.
class MapLabel {
  const MapLabel({required this.name, required this.point});

  final String name;
  final GeoPoint point;
}

/// Reads what the map library found under a finger. Returns null for a drawing
/// without a name, like a bench.
MapLabel? readMapLabel(Object? feature) {
  if (feature is! Map) return null;
  final properties = feature['properties'];
  final geometry = feature['geometry'];
  if (properties is! Map || geometry is! Map || geometry['type'] != 'Point') return null;
  final name = properties['name:en'] ?? properties['name'];
  final position = geometry['coordinates'];
  if (name is! String || position is! List || position.length < 2) return null;
  final longitude = (position[0] as num).toDouble();
  final latitude = (position[1] as num).toDouble();
  return MapLabel(name: name, point: GeoPoint(latitude, longitude));
}

/// Somebody who shows this person where they are.
class PersonOnMap {
  const PersonOnMap({required this.name, required this.point});

  final String name;
  final GeoPoint point;
}

/// Where the person is on a trip, and which way they go.
class TripPlace {
  const TripPlace(this.point, this.heading);

  final GeoPoint point;

  /// In degrees from north.
  final double heading;
}

/// Makes the map. Tests give their own, because the real one needs a phone or a
/// browser to draw in.
typedef BuildMap = Widget Function({
  required String? serverAddress,
  required GeoPoint? pin,
  required MapMove? move,
  List<TripRoute> routes,
  int chosenRoute,
  List<GeoPoint> choices,
  List<PersonOnMap> people,
  GeoPoint? parkedCar,
  int? satelliteYear,
  required bool showsMyLocation,
  bool isOnTrip,
  TripPlace? tripPlace,
  required ValueChanged<GeoPoint> onCenterChanged,
  required ValueChanged<GeoPoint> onMyLocation,
  ValueChanged<MapLabel>? onLabelTapped,
  ValueChanged<GeoPoint>? onSpotHeld,
  ValueChanged<int>? onChoiceTapped,
});

/// The map itself, with a pin and the routes of a trip.
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    required this.serverAddress,
    required this.pin,
    required this.move,
    this.routes = const [],
    this.chosenRoute = 0,
    this.choices = const [],
    this.people = const [],
    this.parkedCar,
    this.satelliteYear,
    required this.showsMyLocation,
    this.isOnTrip = false,
    this.tripPlace,
    required this.onCenterChanged,
    required this.onMyLocation,
    this.onLabelTapped,
    this.onSpotHeld,
    this.onChoiceTapped,
  });

  /// Where the tiles come from. Null in the demo.
  final String? serverAddress;

  /// The point to mark, or null for none.
  final GeoPoint? pin;

  /// The routes to draw. The one at [chosenRoute] stands out.
  final List<TripRoute> routes;
  final int chosenRoute;

  /// Places to choose from, marked 1, 2, 3. The one at [pin] is darker.
  final List<GeoPoint> choices;

  /// Marked with the first letter of their name.
  final List<PersonOnMap> people;

  /// Marked with a P. Null when nobody knows where it is.
  final GeoPoint? parkedCar;

  /// Shows the photos from above of this year. Null for the usual map.
  final int? satelliteYear;

  /// Where the map has to go. Null until something moves it.
  final MapMove? move;

  /// Whether the map shows the person's own position. Needs their permission.
  final bool showsMyLocation;

  /// Whether the person's position comes from [tripPlace], and not from the
  /// phone, which doesn't know the route. Always the same for one map.
  final bool isOnTrip;

  /// Marked with an arrow. Null until the trip has a position.
  final TripPlace? tripPlace;

  /// Told the middle of the map each time the map comes to rest.
  final ValueChanged<GeoPoint> onCenterChanged;

  /// Told where the person is, each time that changes.
  final ValueChanged<GeoPoint> onMyLocation;

  /// Told the name of a place that the person taps. Null when taps do nothing.
  final ValueChanged<MapLabel>? onLabelTapped;

  /// Told where a finger stays on the map. On the website, which knows no such
  /// gesture, a click beside the names does the same.
  final ValueChanged<GeoPoint>? onSpotHeld;

  /// Told which of the [choices] the person taps.
  final ValueChanged<int>? onChoiceTapped;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  MapLibreMapController? _controller;
  bool _isStyleReady = false;

  /// Null until the style is read from the app's files.
  String? _style;
  Brightness? _brightness;

  /// Where the last press landed on the map itself.
  Offset? _lastPress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (brightness == _brightness) return;
    _brightness = brightness;
    unawaited(_loadStyle());
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.satelliteYear != oldWidget.satelliteYear) unawaited(_loadStyle());
    final hasNewRoute =
        widget.routes != oldWidget.routes || widget.chosenRoute != oldWidget.chosenRoute;
    final hasNewPins =
        widget.pin != oldWidget.pin ||
        widget.choices != oldWidget.choices ||
        widget.parkedCar != oldWidget.parkedCar ||
        widget.people != oldWidget.people;
    // The events on the route are drawn with the pins.
    if (hasNewPins || hasNewRoute) unawaited(_whileOpen(_drawPins));
    if (hasNewRoute) unawaited(_whileOpen(_drawRoutes));
    if (widget.tripPlace != oldWidget.tripPlace) unawaited(_whileOpen(_showTripPlace));
    if (widget.move != oldWidget.move) unawaited(_whileOpen(_followMove));
  }

  Future<void> _loadStyle() async {
    final brightness = _brightness;
    final satelliteYear = widget.satelliteYear;
    final style = await loadMapStyle(
      isDark: brightness == Brightness.dark,
      serverAddress: widget.serverAddress,
      satelliteYear: satelliteYear,
    );
    // Another one was chosen in the meantime, which loads itself.
    if (!mounted || brightness != _brightness || satelliteYear != widget.satelliteYear) return;
    setState(() {
      _style = style;
      _isStyleReady = false;
    });
  }

  /// A new style drops the pins and the routes, so they are drawn again each time.
  void _styleLoaded() {
    _isStyleReady = true;
    _controller?.resizeWebMap();
    unawaited(_whileOpen(_drawPins));
    unawaited(_whileOpen(_drawRoutes));
    unawaited(_whileOpen(_showTripPlace));
  }

  void _mapCreated(MapLibreMapController controller) {
    _controller = controller;
    controller.onFeatureTapped.add((spot, _, _, _, annotation) {
      if (!_isCovered(spot)) _annotationTapped(annotation);
    });
    // The move can come before the map is there to make it.
    unawaited(_whileOpen(_followMove));
  }

  /// Changes the map, unless it closes in the meantime. A map that starts again
  /// loads its style, and then draws everything anew.
  Future<void> _whileOpen(Future<void> Function() changeMap) async {
    try {
      await changeMap();
    } on PlatformException catch (error) {
      if (error.code != _mapNotReady) rethrow;
    }
  }

  Future<void> _showTripPlace() async {
    final place = widget.tripPlace;
    if (place == null) return;
    await _controller?.updateManualLocation(
      ManualLocationUpdate(target: _latLng(place.point), bearing: place.heading),
    );
  }

  Future<void> _followMove() async {
    final move = widget.move;
    if (move == null) return;
    if (move is MoveWithPerson) {
      await _controller?.animateCamera(_cameraFor(move), duration: _tripMoveTime);
      return;
    }
    await Future<void>.delayed(_resizeTime);
    if (!mounted || move != widget.move) return;
    // The website's map can miss that its size changed, and then looks stretched.
    _controller?.resizeWebMap();
    await _controller?.animateCamera(_cameraFor(move));
  }

  CameraUpdate _cameraFor(MapMove move) {
    switch (move) {
      case MoveToPoint():
        final zoom = move.zoom;
        if (zoom == null) return CameraUpdate.newLatLng(_latLng(move.point));
        return CameraUpdate.newLatLngZoom(_latLng(move.point), zoom);
      case MoveToFit():
        return CameraUpdate.newLatLngBounds(
          _boundsOf(move.points),
          left: _fitMargin,
          top: move.coveredTop + _fitMargin,
          right: _fitMargin,
          // The credit covers the bottom.
          bottom: _fitMargin * 1.5,
        );
      case MoveWithPerson():
        return CameraUpdate.newCameraPosition(
          CameraPosition(
            target: _latLng(move.point),
            zoom: _tripZoom,
            tilt: _tripTilt,
            bearing: move.heading ?? _controller?.cameraPosition?.bearing ?? 0,
          ),
        );
    }
  }

  LatLngBounds _boundsOf(List<GeoPoint> points) {
    var south = points.first.latitude;
    var north = south;
    var west = points.first.longitude;
    var east = west;
    for (final point in points) {
      south = min(south, point.latitude);
      north = max(north, point.latitude);
      west = min(west, point.longitude);
      east = max(east, point.longitude);
    }
    return LatLngBounds(southwest: LatLng(south, west), northeast: LatLng(north, east));
  }

  Future<void> _drawRoutes() async {
    final controller = _controller;
    if (controller == null || !_isStyleReady) return;
    final colors = Theme.of(context).colorScheme;
    final routes = widget.routes;
    final chosenRoute = widget.chosenRoute;
    await controller.clearLines();
    // The person chose another one in the meantime, which draws itself.
    if (routes != widget.routes || chosenRoute != widget.chosenRoute) return;
    if (routes.isEmpty) return;
    final edgeColor = colors.surfaceContainerLowest;
    final lines = <LineOptions>[];
    for (final (index, route) in routes.indexed) {
      if (index == chosenRoute) continue;
      lines.add(_line(route, 8, edgeColor));
      lines.add(_line(route, 5, colors.outline));
    }
    // The last one is on top.
    lines.add(_line(routes[chosenRoute], 11, edgeColor));
    lines.add(_line(routes[chosenRoute], 7, colors.primary));
    await controller.addLines(lines);
  }

  LineOptions _line(TripRoute route, double width, Color color) {
    return LineOptions(
      geometry: route.points.map(_latLng).toList(),
      lineWidth: width,
      lineColor: _hexColor(color),
      lineJoin: 'round',
    );
  }

  Future<void> _drawPins() async {
    final controller = _controller;
    if (controller == null || !_isStyleReady) return;
    final colors = Theme.of(context).colorScheme;
    final pin = widget.pin;
    final choices = widget.choices;
    final people = widget.people;
    final parkedCar = widget.parkedCar;
    final events = _eventsOnRoute;
    await controller.clearCircles();
    await controller.clearSymbols();
    // They changed in the meantime, and draw themselves.
    final areSamePlaces =
        pin == widget.pin && choices == widget.choices && parkedCar == widget.parkedCar;
    if (!areSamePlaces || people != widget.people || events != _eventsOnRoute) return;
    await controller.addCircles([
      for (final event in events)
        if (event.kind != RoadEventKind.winter) _eventCircle(event, colors),
      if (parkedCar != null) _circle(parkedCar, 14, colors),
      if (pin != null) _circle(pin, 10, colors),
      for (final choice in choices) _choiceCircle(choice, pin, colors),
      for (final person in people) _personCircle(person, colors),
    ]);
    await controller.addSymbols([
      if (parkedCar != null) _text('P', parkedCar, colors.onPrimary),
      for (final (index, choice) in choices.indexed)
        _text('${index + 1}', choice, colors.onPrimary),
      for (final person in people) _text(firstLetter(person.name), person.point, colors.surface),
    ]);
  }

  CircleOptions _choiceCircle(GeoPoint choice, GeoPoint? pin, ColorScheme colors) {
    final isChosen = pin != null && choice.isSameAs(pin);
    return _circle(choice, 16, colors, color: isChosen ? colors.onSurface : colors.primary);
  }

  CircleOptions _circle(GeoPoint point, double radius, ColorScheme colors, {Color? color}) {
    return CircleOptions(
      geometry: _latLng(point),
      circleRadius: radius,
      circleColor: _hexColor(color ?? colors.primary),
      circleStrokeColor: _hexColor(colors.onPrimary),
      circleStrokeWidth: 3,
    );
  }

  /// What happens on the chosen route.
  List<RoadEvent> get _eventsOnRoute {
    if (widget.routes.isEmpty) return const [];
    return widget.routes[widget.chosenRoute].news.events;
  }

  CircleOptions _eventCircle(RoadEvent event, ColorScheme colors) {
    final isDangerous = event.kind.isDangerous;
    return CircleOptions(
      geometry: _latLng(event.point),
      circleRadius: isDangerous ? 9 : 6,
      circleColor: _hexColor(isDangerous ? colors.error : _eventColor),
      circleStrokeColor: _hexColor(colors.surfaceContainerLowest),
      circleStrokeWidth: 2,
    );
  }

  CircleOptions _personCircle(PersonOnMap person, ColorScheme colors) {
    return CircleOptions(
      geometry: _latLng(person.point),
      circleRadius: 17,
      circleColor: _hexColor(colors.onSurface),
      circleStrokeColor: _hexColor(colors.surfaceContainerLowest),
      circleStrokeWidth: 3,
    );
  }

  SymbolOptions _text(String text, GeoPoint point, Color color) {
    return SymbolOptions(
      geometry: _latLng(point),
      textField: text,
      textSize: 16,
      textColor: _hexColor(color),
      fontNames: const ['Noto Sans Medium'],
    );
  }

  void _cameraIdle() {
    final center = _controller?.cameraPosition?.target;
    if (center != null) widget.onCenterChanged(GeoPoint(center.latitude, center.longitude));
  }

  /// Whether a button or a menu lies over [spot]. On the website, the map hears
  /// the clicks on those too, but Flutter knows that they were not for the map.
  bool _isCovered(Point<double> spot) {
    if (!kIsWeb) return false;
    final press = _lastPress;
    // A press is for one click. Kept, it would let a later click on a menu through.
    _lastPress = null;
    return press == null || (press - Offset(spot.x, spot.y)).distance > _clickReach;
  }

  Future<void> _tapped(Point<double> spot, LatLng position) async {
    final onLabelTapped = widget.onLabelTapped;
    if (_isCovered(spot) || onLabelTapped == null || !_isStyleReady) return;
    final label = await _labelNear(spot);
    if (!mounted) return;
    if (label != null) {
      onLabelTapped(label);
    } else if (kIsWeb) {
      _held(position);
    }
  }

  /// A choice is a circle with a number on it, and a finger can hit either.
  void _annotationTapped(Annotation? annotation) {
    final LatLng? position;
    switch (annotation) {
      case Circle():
        position = annotation.options.geometry;
      case Symbol():
        position = annotation.options.geometry;
      default:
        return;
    }
    for (final (index, choice) in widget.choices.indexed) {
      if (_latLng(choice) == position) {
        widget.onChoiceTapped?.call(index);
        return;
      }
    }
  }

  void _held(LatLng position) =>
      widget.onSpotHeld?.call(GeoPoint(position.latitude, position.longitude));

  /// Returns the name that the map has written at [spot], or null.
  Future<MapLabel?> _labelNear(Point<double> spot) async {
    final reach = Rect.fromCircle(center: Offset(spot.x, spot.y), radius: _tapReach);
    final features = await _controller?.queryRenderedFeaturesInRect(reach, [_placesLayer], null);
    for (final feature in features ?? const []) {
      final label = readMapLabel(feature);
      if (label != null) return label;
    }
    return null;
  }

  void _myLocationChanged(UserLocation location) {
    final position = location.position;
    widget.onMyLocation(GeoPoint(position.latitude, position.longitude));
  }

  LatLng _latLng(GeoPoint point) => LatLng(point.latitude, point.longitude);

  /// The map library takes colors as "#RRGGBB".
  String _hexColor(Color color) {
    final withoutAlpha = color.toARGB32() & 0xFFFFFF;
    return '#${withoutAlpha.toRadixString(16).padLeft(6, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final style = _style;
    if (style == null) return const SizedBox.expand();
    return Listener(
      onPointerDown: (event) => _lastPress = event.localPosition,
      child: _buildMap(style),
    );
  }

  Widget _buildMap(String style) {
    final colors = Theme.of(context).colorScheme;
    return MapLibreMap(
      styleString: style,
      initialCameraPosition: CameraPosition(target: _latLng(downtownDesMoines), zoom: _openingZoom),
      trackCameraPosition: true,
      // The last one is on top, so that the numbers show on their circles.
      annotationOrder: const [
        AnnotationType.fill,
        AnnotationType.line,
        AnnotationType.circle,
        AnnotationType.symbol,
      ],
      compassEnabled: false,
      myLocationEnabled: widget.showsMyLocation,
      locationSource: widget.isOnTrip
          ? const ManualLocationSource()
          : const PlatformLocationSource(),
      // The arrow, in place of a dot.
      myLocationRenderMode: widget.isOnTrip
          ? MyLocationRenderMode.gps
          : MyLocationRenderMode.normal,
      myLocationStyle: MyLocationStyle(
        fillColor: colors.primary,
        accuracyColor: colors.primary,
        accuracyCircleEnabled: !widget.isOnTrip,
      ),
      onUserLocationUpdated: _myLocationChanged,
      onMapCreated: _mapCreated,
      onStyleLoadedCallback: _styleLoaded,
      onCameraIdle: _cameraIdle,
      onMapClick: (spot, position) => unawaited(_whileOpen(() => _tapped(spot, position))),
      // On the website this is a double click, which also zooms.
      onMapLongClick: kIsWeb ? null : (_, position) => _held(position),
    );
  }
}
