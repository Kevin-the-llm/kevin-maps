import 'package:kevinmaps/data/location_access.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:material_ui/material_ui.dart';

/// Stands in for the map, which needs a phone or a browser to draw in.
class FakeMap extends StatelessWidget {
  const FakeMap({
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

  final String? serverAddress;
  final GeoPoint? pin;
  final MapMove? move;
  final List<TripRoute> routes;
  final int chosenRoute;
  final List<GeoPoint> choices;
  final List<PersonOnMap> people;
  final GeoPoint? parkedCar;
  final int? satelliteYear;
  final bool showsMyLocation;
  final bool isOnTrip;
  final TripPlace? tripPlace;
  final ValueChanged<GeoPoint> onCenterChanged;
  final ValueChanged<GeoPoint> onMyLocation;
  final ValueChanged<MapLabel>? onLabelTapped;
  final ValueChanged<GeoPoint>? onSpotHeld;
  final ValueChanged<int>? onChoiceTapped;

  @override
  Widget build(BuildContext context) => Text('Pin at ${pin?.latitude}');
}

/// Gives the answer that a test sets, and remembers whether it was asked.
class FakeLocationAccess implements LocationAccess {
  FakeLocationAccess({
    this.wasAllowed = false,
    this.allowsWhenAsked = false,
    this.isAlways = false,
  });

  final bool wasAllowed;
  final bool allowsWhenAsked;

  /// Becomes true when the person is asked for "all the time".
  bool isAlways;
  bool wasAsked = false;

  @override
  Future<bool> isAllowed() async => wasAllowed;

  @override
  Future<bool> ask() async {
    wasAsked = true;
    return wasAllowed || allowsWhenAsked;
  }

  @override
  Future<bool> isAlwaysAllowed() async => isAlways;

  @override
  Future<bool> askAlways() async => isAlways = true;
}
