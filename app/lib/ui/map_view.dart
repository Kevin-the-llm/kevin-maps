import 'dart:async';

import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/map_style.dart';
import '../data/models.dart';

const _openingZoom = 12.0;

/// The copy of MapLibre GL JS that tool/fetch_map_library.sh puts on the website.
/// The browser takes a name without "./" for a package, and refuses it.
const _ownLibrary = MapLibreJsSource.urls(
  scriptUrl: './maplibre/maplibre-gl.mjs',
  styleUrl: './maplibre/maplibre-gl.css',
);

/// Tells the map where its web library is. Runs before the first map.
void useOwnMapLibrary() => MapLibreMap.webLibrarySource = _ownLibrary;

/// A place for the map to move to. A new one moves the map again, even to the
/// same point, because the person can have moved the map away.
class MapMove {
  MapMove(this.point, this.zoom);

  final GeoPoint point;
  final double zoom;
}

/// The map itself, with a pin on [place].
class MapView extends StatefulWidget {
  const MapView({
    super.key,
    required this.serverAddress,
    required this.place,
    required this.move,
    required this.showsMyLocation,
    required this.onCenterChanged,
    required this.onMyLocation,
  });

  /// Where the tiles come from. Null in the demo.
  final String? serverAddress;

  /// The place to show, or null for none.
  final FoundPlace? place;

  /// Where the map has to go. Null until something moves it.
  final MapMove? move;

  /// Whether the map shows the person's own position. Needs their permission.
  final bool showsMyLocation;

  /// Told the middle of the map each time the map comes to rest.
  final ValueChanged<GeoPoint> onCenterChanged;

  /// Told where the person is, each time that changes.
  final ValueChanged<GeoPoint> onMyLocation;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  MapLibreMapController? _controller;
  bool _isStyleReady = false;

  /// Null until the style is read from the app's files.
  String? _style;
  Brightness? _brightness;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (brightness == _brightness) return;
    _brightness = brightness;
    unawaited(_loadStyle(brightness));
  }

  @override
  void didUpdateWidget(MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.place != oldWidget.place) unawaited(_drawPin());
    if (widget.move != oldWidget.move) unawaited(_followMove());
  }

  Future<void> _loadStyle(Brightness brightness) async {
    final style = await loadMapStyle(
      isDark: brightness == Brightness.dark,
      serverAddress: widget.serverAddress,
    );
    if (!mounted || brightness != _brightness) return;
    setState(() {
      _style = style;
      _isStyleReady = false;
    });
  }

  /// A new style drops the pin, so it is drawn again each time.
  void _styleLoaded() {
    _isStyleReady = true;
    unawaited(_drawPin());
  }

  void _mapCreated(MapLibreMapController controller) {
    _controller = controller;
    // The move can come before the map is there to make it.
    unawaited(_followMove());
  }

  Future<void> _followMove() async {
    final move = widget.move;
    if (move == null) return;
    await _controller?.animateCamera(CameraUpdate.newLatLngZoom(_latLng(move.point), move.zoom));
  }

  Future<void> _drawPin() async {
    final controller = _controller;
    if (controller == null || !_isStyleReady) return;
    final colors = Theme.of(context).colorScheme;
    await controller.clearCircles();
    final place = widget.place;
    if (place == null) return;
    await controller.addCircle(
      CircleOptions(
        geometry: _latLng(place.point),
        circleRadius: 10,
        circleColor: _hexColor(colors.primary),
        circleStrokeColor: _hexColor(colors.onPrimary),
        circleStrokeWidth: 3,
      ),
    );
  }

  void _cameraIdle() {
    final center = _controller?.cameraPosition?.target;
    if (center != null) widget.onCenterChanged(GeoPoint(center.latitude, center.longitude));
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
    final colors = Theme.of(context).colorScheme;
    return MapLibreMap(
      styleString: style,
      initialCameraPosition: CameraPosition(target: _latLng(downtownDesMoines), zoom: _openingZoom),
      trackCameraPosition: true,
      compassEnabled: false,
      myLocationEnabled: widget.showsMyLocation,
      myLocationStyle: MyLocationStyle(fillColor: colors.primary, accuracyColor: colors.primary),
      onUserLocationUpdated: _myLocationChanged,
      onMapCreated: _mapCreated,
      onStyleLoadedCallback: _styleLoaded,
      onCameraIdle: _cameraIdle,
    );
  }
}
