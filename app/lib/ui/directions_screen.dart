import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/my_places.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/trip_guide.dart';
import '../data/trip_voice.dart';
import 'close_for_sign_in.dart';
import 'map_view.dart';
import 'road_news_words.dart';
import 'route_choice.dart';
import 'search_screen.dart';
import 'travel_mode_picker.dart';
import 'trip_ends_card.dart';
import 'trip_screen.dart';

/// How much of the map's top the card with the two ends covers.
const _coveredTop = 130.0;

/// The ways from one place to another, on the map and in a list.
class DirectionsScreen extends StatefulWidget {
  const DirectionsScreen({
    super.key,
    required this.searchApi,
    required this.myPlaces,
    required this.routesApi,
    required this.serverAddress,
    required this.start,
    required this.destination,
    this.mode = TravelMode.drive,
    this.stop,
    required this.showsMyLocation,
    this.tripGuide,
    this.tripVoice,
    required this.buildMap,
  });

  final SearchApi searchApi;
  final MyPlaces myPlaces;
  final RoutesApi routesApi;
  final String? serverAddress;

  /// Null when the app doesn't know where the person is.
  final TripEnd? start;
  final TripEnd destination;

  /// The way to travel that shows first.
  final TravelMode mode;

  /// A stop on the way, or null.
  final AddedStop? stop;
  final bool showsMyLocation;

  /// Null where the app can't guide a trip.
  final TripGuide? tripGuide;

  /// Null when the driver can't speak to the app.
  final TripVoice? tripVoice;
  final BuildMap buildMap;

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  late TripEnd? _start = widget.start;
  late TripEnd? _destination = widget.destination;
  late TravelMode _mode = widget.mode;

  /// Goes away with a change of an end, because it was on the old way.
  late AddedStop? _stop = widget.stop;

  /// Always the same list until the stop changes, because the map draws a new
  /// list again.
  late List<GeoPoint> _stopPoints = [?_stop?.point];
  int _chosenRoute = 0;

  /// What the server answered so far. A mode without an entry is still asked.
  Map<TravelMode, ModeRoutes> _answers = {};

  late MapMove _move = MoveToPoint(widget.destination.point, 14);

  @override
  void initState() {
    super.initState();
    _findRoutes();
  }

  /// Asks for every way to travel at once, because each one shows its time.
  void _findRoutes() {
    _answers = {};
    _chosenRoute = 0;
    final start = _start;
    final destination = _destination;
    if (start == null || destination == null) return;
    for (final mode in TravelMode.values) {
      unawaited(_findRoutesFor(mode, start, destination));
    }
  }

  Future<void> _findRoutesFor(TravelMode mode, TripEnd start, TripEnd destination) async {
    final stopPoints = _stopPoints;
    ModeRoutes answer;
    try {
      final routes = await widget.routesApi.findRoutes(
        start.point,
        destination.point,
        mode,
        via: stopPoints,
      );
      answer = ModeRoutes(routes: routes);
    } on SignInAgain {
      if (mounted) closeForSignIn(context);
      return;
    } on ServerRefused catch (refusal) {
      answer = ModeRoutes(problem: refusal.message);
    } on NotHome {
      answer = const ModeRoutes(problem: "Can't reach home right now.");
    }
    // The person can have changed the trip in the meantime.
    if (!mounted || start != _start || destination != _destination) return;
    if (stopPoints != _stopPoints) return;
    setState(() {
      _answers[mode] = answer;
      if (mode == _mode) _fitRoutes();
    });
  }

  void _fitRoutes() {
    final points = [for (final route in _routes) ...route.points];
    if (points.isNotEmpty) _move = MoveToFit(points, coveredTop: _coveredTop);
  }

  List<TripRoute> get _routes => _answers[_mode]?.routes ?? const [];

  void _chooseMode(TravelMode mode) {
    setState(() {
      _mode = mode;
      _chosenRoute = 0;
      _fitRoutes();
    });
  }

  void _dropStop() {
    _stop = null;
    _stopPoints = const [];
  }

  void _removeStop() {
    setState(() {
      _dropStop();
      _findRoutes();
    });
  }

  void _swapEnds() {
    setState(() {
      _dropStop();
      final oldStart = _start;
      _start = _destination;
      _destination = oldStart;
      _findRoutes();
    });
  }

  Future<TripEnd?> _searchEnd() async {
    final center = _destination?.point ?? _start?.point ?? downtownDesMoines;
    final place = await Navigator.of(context).push<FoundPlace>(
      MaterialPageRoute(
        builder: (_) =>
            SearchScreen(api: widget.searchApi, myPlaces: widget.myPlaces, center: center),
      ),
    );
    if (place == null) return null;
    return TripEnd(name: place.name, point: place.point);
  }

  Future<void> _changeStart() async {
    final start = await _searchEnd();
    if (start == null || !mounted) return;
    setState(() {
      _dropStop();
      _start = start;
      _findRoutes();
    });
  }

  Future<void> _changeDestination() async {
    final destination = await _searchEnd();
    if (destination == null || !mounted) return;
    setState(() {
      _dropStop();
      _destination = destination;
      _findRoutes();
    });
  }

  /// A trip can only begin where the person is.
  bool get _canStart {
    final isHere = _start?.isMyLocation ?? false;
    return isHere && widget.tripGuide != null && _routes.isNotEmpty;
  }

  void _startTrip() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        settings: const RouteSettings(name: TripScreen.routeName),
        builder: (_) => TripScreen(
          tripGuide: widget.tripGuide!,
          searchApi: widget.searchApi,
          routesApi: widget.routesApi,
          serverAddress: widget.serverAddress,
          route: _routes[_chosenRoute],
          destination: _destination!,
          mode: _mode,
          stop: _stop,
          voice: widget.tripVoice,
          buildMap: widget.buildMap,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _buildMap()),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: TripEndsCard(
                      start: _start,
                      destination: _destination,
                      onChangeStart: _changeStart,
                      onChangeDestination: _changeDestination,
                      onSwap: _swapEnds,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: ConstrainedBox(
              // On a small or sideways phone the list scrolls, and the map stays.
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _buildChoices(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return widget.buildMap(
      serverAddress: widget.serverAddress,
      pin: _destination?.point,
      move: _move,
      routes: _routes,
      chosenRoute: _chosenRoute,
      choices: _stopPoints,
      showsMyLocation: widget.showsMyLocation,
      onCenterChanged: (_) {},
      onMyLocation: (_) {},
    );
  }

  Widget _buildChoices() {
    if (_start == null || _destination == null) {
      return const Text('Choose both ends of the trip.');
    }
    final answer = _answers[_mode];
    final problem = answer?.problem;
    final stop = _stop;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        TravelModePicker(answers: _answers, chosen: _mode, onChoose: _chooseMode),
        if (stop != null)
          InputChip(
            avatar: const Icon(Icons.add_location_alt_outlined),
            label: Text('With a stop at ${stop.name}'),
            deleteButtonTooltipMessage: 'Remove the stop',
            onDeleted: _removeStop,
          ),
        if (answer == null) const LinearProgressIndicator(),
        if (problem != null) Text(problem),
        for (final (index, route) in _routes.indexed)
          RouteChoice(
            route: route,
            isChosen: index == _chosenRoute,
            onTap: () => setState(() => _chosenRoute = index),
          ),
        if (_routes.isNotEmpty) Text(routesNoteText(_routes[_chosenRoute].news)),
        if (_canStart)
          FilledButton.icon(
            onPressed: _startTrip,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            icon: const Icon(Icons.navigation),
            label: const Text('Start', style: TextStyle(fontSize: 18)),
          ),
      ],
    );
  }
}
