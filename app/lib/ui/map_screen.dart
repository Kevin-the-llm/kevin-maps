import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_links.dart';
import '../data/ask_kevin.dart';
import '../data/kevin_api.dart';
import '../data/location_access.dart';
import '../data/map_link.dart';
import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/my_places.dart';
import '../data/ongoing_trip.dart';
import '../data/parked_car.dart';
import '../data/phone_alarm.dart';
import '../data/place_sharing.dart';
import '../data/places_api.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/sentence_recorder.dart';
import '../data/shared_places.dart';
import '../data/sharing_api.dart';
import '../data/trip_guide.dart';
import '../data/trip_voice.dart';
import '../data/trips.dart';
import '../data/unwanted_roads.dart';
import 'ask_kevin_screen.dart';
import 'directions_screen.dart';
import 'follow_screen.dart';
import 'kevin_mark.dart';
import 'map_view.dart';
import 'my_places_screen.dart';
import 'parked_car_card.dart';
import 'people_screen.dart';
import 'place_card.dart';
import 'save_place_dialog.dart';
import 'search_screen.dart';
import 'shared_trip_card.dart';
import 'trip_gate.dart';
import 'trip_screen.dart';

const _placeZoom = 16.0;
const _myLocationZoom = 15.0;

/// How much of the map's top the search box covers.
const _coveredTop = 90.0;

/// The first screen: the map, the search box over it, and the chosen place.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.api,
    required this.routesApi,
    required this.placesApi,
    required this.kevinApi,
    required this.sharingApi,
    required this.serverAddress,
    required this.onSignOut,
    required this.trips,
    this.tripGuide,
    this.recorder,
    this.alarm,
    this.links,
    this.placeSharing,
    this.unwantedRoads,
    this.parkedCar,
    this.findSatelliteYear,
    this.buildMap = MapView.new,
    this.locationAccess = const DeviceLocationAccess(),
  });

  final SearchApi api;
  final RoutesApi routesApi;
  final PlacesApi placesApi;
  final KevinApi kevinApi;
  final SharingApi sharingApi;

  /// Where the map comes from. Null in the demo.
  final String? serverAddress;
  final void Function(BuildContext context) onSignOut;

  final Trips trips;

  /// Null where the app can't guide a trip: on the website and in the demo.
  final TripGuide? tripGuide;

  /// Null where people can only type to Kevin: on the website and in the demo.
  final SentenceRecorder? recorder;

  /// Null where the app can't set an alarm.
  final PhoneAlarm? alarm;

  /// Null where no other app can open this one.
  final AppLinks? links;

  /// Null where the app can't share a place: on the website and in the demo.
  final PlaceSharing? placeSharing;

  /// Null in the demo, whose routes never change.
  final UnwantedRoads? unwantedRoads;

  /// Null where the app can't guide a drive: on the website and in the demo.
  final ParkedCar? parkedCar;

  /// Asks which year the home's photos from above are from. It answers null when
  /// it has none. Null in the demo.
  final Future<int?> Function()? findSatelliteYear;
  final BuildMap buildMap;
  final LocationAccess locationAccess;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GeoPoint _center = downtownDesMoines;
  FoundPlace? _place;

  /// What the search found, when the person wants it all on the map.
  List<FoundPlace> _results = const [];
  String _searchedText = '';

  /// Where the results are. The same list until they change, because the map
  /// draws a new list again.
  List<GeoPoint> _resultPoints = const [];
  MapMove? _move;
  bool _showsMyLocation = false;

  /// Null until the home said that it has photos from above.
  int? _satelliteYear;
  bool _showsSatellite = false;

  /// Null until the phone or the browser knows it.
  GeoPoint? _myLocation;

  /// Whether the map moves to the person as soon as their position is known.
  bool _waitsForMyLocation = false;

  late final _myPlaces = MyPlaces(widget.placesApi);
  late final Future<void> _placesLoaded;

  late final _sharedPlaces = SharedPlaces(widget.sharingApi);

  /// The others on the map. The same list until the next look.
  List<PersonOnMap> _people = const [];

  @override
  void initState() {
    super.initState();
    _placesLoaded = _myPlaces.load();
    unawaited(_showMyLocationIfAllowed());
    unawaited(_findSatellite());
    widget.links?.listen(_openLink);
    widget.parkedCar?.addListener(_parkedCarChanged);
    _sharedPlaces.addListener(_sharedPlacesChanged);
    _sharedPlaces.open();
  }

  @override
  void dispose() {
    widget.links?.stopListening();
    widget.parkedCar?.removeListener(_parkedCarChanged);
    _myPlaces.dispose();
    _sharedPlaces.dispose();
    super.dispose();
  }

  Future<void> _findSatellite() async {
    try {
      final year = await widget.findSatelliteYear?.call();
      if (mounted) setState(() => _satelliteYear = year);
    } on ServerRefused {
      // A server from before the photos.
    } on NotHome {
      // Without a connection there is no satellite view either.
    }
  }

  void _parkedCarChanged() => setState(() {});

  /// Remembers this place as the one of the car.
  void _parkHere() {
    final myLocation = _myLocation;
    if (myLocation == null) {
      // The next tap knows it, if they allow the location.
      unawaited(_askForMyLocation());
      _tell("I don't know where you are yet. Try again in a moment.");
      return;
    }
    unawaited(widget.parkedCar!.park(myLocation));
  }

  void _walkToCar(ParkingSpot spot) =>
      _openDirections(_placeAt(spot.point, 'Your car'), mode: TravelMode.walk);

  void _sharedPlacesChanged() {
    final places = _sharedPlaces.places;
    setState(() {
      if (places.isEmpty && _people.isEmpty) return;
      _people = [
        for (final place in places) PersonOnMap(name: place.person.name, point: place.position),
      ];
    });
  }

  void _follow(Person person) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => FollowScreen(
          sharedPlaces: _sharedPlaces,
          person: person,
          serverAddress: widget.serverAddress,
          showsMyLocation: _showsMyLocation,
          buildMap: widget.buildMap,
        ),
      ),
    );
  }

  void _openPeople() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PeopleScreen(
          sharedPlaces: _sharedPlaces,
          placeSharing: widget.placeSharing,
          sharingApi: widget.sharingApi,
          locationAccess: widget.locationAccess,
          myLocation: _myLocation,
          onChosen: _follow,
        ),
      ),
    );
  }

  Future<void> _showMyLocationIfAllowed() async {
    final isAllowed = await widget.locationAccess.isAllowed();
    if (isAllowed && mounted) _goToMyLocation();
  }

  Future<void> _askForMyLocation() async {
    final isAllowed = await widget.locationAccess.ask();
    if (!mounted) return;
    if (isAllowed) {
      _goToMyLocation();
      return;
    }
    const words = 'Kevin Maps may not see where you are. You can allow it in the settings.';
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(words)));
  }

  void _goToMyLocation() {
    final myLocation = _myLocation;
    setState(() {
      _showsMyLocation = true;
      _waitsForMyLocation = myLocation == null;
      if (myLocation != null) _move = MoveToPoint(myLocation, _myLocationZoom);
    });
  }

  void _myLocationChanged(GeoPoint myLocation) {
    _myLocation = myLocation;
    if (!_waitsForMyLocation) return;
    _waitsForMyLocation = false;
    setState(() => _move = MoveToPoint(myLocation, _myLocationZoom));
  }

  Future<void> _openSearch() async {
    final place = await Navigator.of(context).push<FoundPlace>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(
          api: widget.api,
          myPlaces: _myPlaces,
          center: _center,
          onShowAll: _showResults,
        ),
      ),
    );
    if (place != null && mounted) _showPlace(place);
  }

  void _showResults(String text, List<FoundPlace> results) {
    setState(() {
      _place = null;
      _searchedText = text;
      _results = results;
      _resultPoints = [for (final result in results) result.point];
      _move = MoveToFit(_resultPoints, coveredTop: _coveredTop);
      _waitsForMyLocation = false;
    });
  }

  void _clearResults() {
    setState(() {
      _results = const [];
      _resultPoints = const [];
    });
  }

  /// Opens one of the results, which all stay on the map.
  void _openResult(int index) {
    final result = _results[index];
    unawaited(_myPlaces.addRecent(result));
    setState(() {
      _place = result;
      _move = MoveToPoint(result.point, null);
      _waitsForMyLocation = false;
    });
  }

  void _showPlace(FoundPlace place) {
    _clearResults();
    setState(() {
      _place = place;
      _move = MoveToPoint(place.point, _placeZoom);
      // The chosen place stays in view, unless they ask for their own again.
      _waitsForMyLocation = false;
    });
  }

  /// Shows a spot that the person touched, and then what the server knows of it.
  /// The [name] is what the map has written there, or empty.
  Future<void> _showSpot(GeoPoint point, String name) async {
    final spot = _placeAt(point, name.isEmpty ? 'Dropped pin' : name);
    setState(() {
      _place = spot;
      _move = MoveToPoint(point, null);
      _waitsForMyLocation = false;
    });
    final found = await _askWhatIsAt(point, name);
    // The person can have chosen another place in the meantime.
    if (found == null || !mounted || _place != spot) return;
    setState(() => _place = found.isAddress ? found.seenAt(point, name) : found);
  }

  /// Returns null when the server knows nothing there, or can't be asked. The
  /// pin is of use without an answer too.
  Future<FoundPlace?> _askWhatIsAt(GeoPoint point, String name) async {
    try {
      return await widget.api.placeAt(point, name);
    } on SignInAgain {
      return null;
    } on ServerRefused {
      return null;
    } on NotHome {
      return null;
    }
  }

  /// Shows what another app wants to go to. The person still has to tap it.
  Future<void> _openLink(String text) async {
    // A link can say "home", and it can be what started the app.
    await _placesLoaded;
    if (!mounted) return;
    final link = readMapLink(text);
    if (link == null) return _tell("Kevin Maps can't read that link.");
    if (_goBackToTheMap()) {
      return _tell('End this trip first, and then ask for the other place again.');
    }
    final point = link.point;
    if (point == null) {
      await _askKevin(link: link);
    } else {
      _showPlace(_placeAt(point, link.words.isEmpty ? 'The place from the link' : link.words));
    }
  }

  void _tell(String words) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(words)));

  /// Closes the screens over the map, but never a trip. Returns whether the
  /// person is on one.
  bool _goBackToTheMap() {
    var isOnTrip = false;
    Navigator.of(context).popUntil((route) {
      isOnTrip = route.settings.name == TripScreen.routeName;
      return isOnTrip || route.isFirst;
    });
    return isOnTrip;
  }

  FoundPlace _placeAt(GeoPoint point, String name) {
    return FoundPlace(
      name: name,
      categoryName: '',
      address: '',
      city: '',
      state: '',
      point: point,
      distanceKm: 0,
      isAddress: true,
    );
  }

  Future<void> _askKevin({MapLink? link}) async {
    final askKevin = AskKevin(
      kevinApi: widget.kevinApi,
      searchApi: widget.api,
      routesApi: widget.routesApi,
      myPlaces: _myPlaces,
      center: _center,
      myLocation: _myLocation,
    );
    final result = await Navigator.of(context).push<KevinResult>(
      MaterialPageRoute(
        builder: (_) => AskKevinScreen(
          askKevin: askKevin,
          recorder: widget.recorder,
          alarm: widget.alarm,
          link: link,
        ),
      ),
    );
    if (result == null || !mounted) return;
    _showPlace(result.destination);
    final choice = result.choice;
    if (choice.isTrip) _openDirections(result.destination, mode: choice.mode, stop: choice.stop);
  }

  Future<void> _savePlace(FoundPlace place) async {
    final answer = await showDialog<(PlaceLabel, String)>(
      context: context,
      builder: (_) => SavePlaceDialog(place: place),
    );
    if (answer == null) return;
    final (label, name) = answer;
    final problem = await _myPlaces.save(place.named(name), label);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem ?? 'Saved.')));
  }

  void _openMyPlaces() {
    // Another phone of this person can have changed them.
    unawaited(_myPlaces.load());
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => MyPlacesScreen(myPlaces: _myPlaces)));
  }

  /// Returns null where the app has no microphone.
  TripVoice? _makeTripVoice() {
    final recorder = widget.recorder;
    if (recorder == null) return null;
    return TripVoice(recorder: recorder, kevinApi: widget.kevinApi);
  }

  void _openDirections(FoundPlace place, {TravelMode mode = TravelMode.drive, AddedStop? stop}) {
    final myLocation = _myLocation;
    final start = myLocation == null
        ? null
        : TripEnd(name: 'Where you are', point: myLocation, isMyLocation: true);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DirectionsScreen(
          searchApi: widget.api,
          myPlaces: _myPlaces,
          routesApi: widget.routesApi,
          serverAddress: widget.serverAddress,
          start: start,
          destination: TripEnd(name: place.name, point: place.point),
          mode: mode,
          stop: stop,
          showsMyLocation: _showsMyLocation,
          startTrip: widget.tripGuide == null ? null : _startTrip,
          unwantedRoads: widget.unwantedRoads,
          alarm: widget.alarm,
          buildMap: widget.buildMap,
        ),
      ),
    );
  }

  Future<String?> _startTrip(
    TripRoute route,
    List<TripRoute> otherRoutes,
    TripEnd destination,
    TravelMode mode,
    List<AddedStop> stops,
  ) {
    final trip = OngoingTrip(
      guide: widget.tripGuide!,
      searchApi: widget.api,
      routesApi: widget.routesApi,
      route: route,
      otherRoutes: otherRoutes,
      destination: destination,
      mode: mode,
      stops: stops,
    );
    return widget.trips.start(trip);
  }

  Widget _buildTrip(OngoingTrip trip) {
    return TripScreen(
      trip: trip,
      serverAddress: widget.serverAddress,
      sharingApi: widget.sharingApi,
      voice: _makeTripVoice(),
      buildMap: widget.buildMap,
      onEnd: widget.trips.end,
    );
  }

  Widget _buildMap() {
    return widget.buildMap(
      serverAddress: widget.serverAddress,
      pin: _place?.point,
      move: _move,
      choices: _resultPoints,
      people: _people,
      parkedCar: widget.parkedCar?.spot?.point,
      satelliteYear: _showsSatellite ? _satelliteYear : null,
      showsMyLocation: _showsMyLocation,
      onCenterChanged: (center) => _center = center,
      onMyLocation: _myLocationChanged,
      onLabelTapped: (label) => _showSpot(label.point, label.name),
      onSpotHeld: (point) => _showSpot(point, ''),
      onChoiceTapped: _openResult,
    );
  }

  @override
  Widget build(BuildContext context) {
    return TripGate(trips: widget.trips, buildTrip: _buildTrip, child: _buildScreen());
  }

  Widget _buildScreen() {
    final place = _place;
    final sharedPlaces = _sharedPlaces.places;
    final parkingSpot = widget.parkedCar?.spot;
    final isSomebodyComing = sharedPlaces.any((place) => place.trip != null);
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _buildMap()),
                if (widget.serverAddress == null) const _DemoNote(),
                Positioned(right: 16, bottom: 48, child: _buildMapButtons()),
                SafeArea(
                  child: Padding(padding: const EdgeInsets.all(16), child: _buildSearchBar()),
                ),
              ],
            ),
          ),
          if (place != null)
            PlaceCard(
              place: place,
              kevinApi: widget.kevinApi,
              onDirections: () => _openDirections(place),
              onSave: () => _savePlace(place),
              onClose: () => setState(() => _place = null),
            )
          else if (_results.isNotEmpty)
            _ResultsBar(text: _searchedText, count: _results.length, onClose: _clearResults)
          else ...[
            if (isSomebodyComing) SharedTripCard(places: sharedPlaces, onChosen: _follow),
            if (parkingSpot != null)
              ParkedCarCard(
                spot: parkingSpot,
                onWalkThere: () => _walkToCar(parkingSpot),
                onForget: () => unawaited(widget.parkedCar!.forget()),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Material(
          color: colors.surfaceContainerLowest,
          elevation: 3,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(child: _buildSearchButton(colors)),
              IconButton(
                tooltip: 'Ask Kevin',
                onPressed: _askKevin,
                icon: const KevinMark(size: 36),
              ),
              _buildMenu(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchButton(ColorScheme colors) {
    return InkWell(
      onTap: _openSearch,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          spacing: 12,
          children: [
            Icon(Icons.search, color: colors.onSurfaceVariant),
            Expanded(
              child: Text(
                'Search the map',
                style: TextStyle(fontSize: 17, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMapButtons() {
    return Column(
      spacing: 12,
      children: [if (_satelliteYear != null) _buildSatelliteButton(), _buildLocateButton()],
    );
  }

  Widget _buildSatelliteButton() {
    final colors = Theme.of(context).colorScheme;
    return FloatingActionButton(
      heroTag: 'satellite',
      tooltip: _showsSatellite ? 'Show the map' : 'Show it from above',
      onPressed: () => setState(() => _showsSatellite = !_showsSatellite),
      backgroundColor: colors.surfaceContainerLowest,
      foregroundColor: colors.onSurface,
      child: Icon(_showsSatellite ? Icons.map_outlined : Icons.satellite_alt),
    );
  }

  Widget _buildLocateButton() {
    final colors = Theme.of(context).colorScheme;
    return FloatingActionButton(
      tooltip: 'Show where I am',
      onPressed: _askForMyLocation,
      backgroundColor: colors.surfaceContainerLowest,
      foregroundColor: colors.onSurface,
      child: const Icon(Icons.my_location),
    );
  }

  Widget _buildMenu() {
    return PopupMenuButton<void>(
      tooltip: 'Menu',
      itemBuilder: (_) => [
        PopupMenuItem(onTap: _openMyPlaces, child: const Text('Your places')),
        PopupMenuItem(onTap: _openPeople, child: const Text('People')),
        if (widget.parkedCar != null)
          PopupMenuItem(onTap: _parkHere, child: const Text('I parked here')),
        PopupMenuItem(onTap: () => widget.onSignOut(context), child: const Text('Sign out')),
      ],
    );
  }
}

/// Says what the numbers on the map are, and takes them away again.
class _ResultsBar extends StatelessWidget {
  const _ResultsBar({required this.text, required this.count, required this.onClose});

  final String text;
  final int count;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$count places for "$text". Tap a number to see it.',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              tooltip: 'Clear the results',
              onPressed: onClose,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }
}

/// Says why the demo's map is empty.
class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment(0, 0.6),
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'The demo has no streets. They come from your own server.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
