import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/my_places.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/turn_list.dart';
import '../data/unwanted_roads.dart';
import 'close_for_sign_in.dart';
import 'map_view.dart';
import 'road_news_words.dart';
import 'route_choice.dart';
import 'search_screen.dart';
import 'travel_mode_picker.dart';
import 'trip_ends_card.dart';
import 'turn_list.dart';

/// How much of the map's top the card with the two ends covers.
const _coveredTop = 130.0;

/// Starts a trip on [route] from where the person is. Returns why it can't, or null.
typedef StartTrip = Future<String?> Function(
  TripRoute route,
  List<TripRoute> otherRoutes,
  TripEnd destination,
  TravelMode mode,
  AddedStop? stop,
);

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
    this.startTrip,
    this.unwantedRoads,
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
  final StartTrip? startTrip;

  /// Null where the person can't choose the roads: in the demo.
  final UnwantedRoads? unwantedRoads;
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
    // A change of the trip starts a new map of answers.
    final answers = _answers;
    ModeRoutes answer;
    try {
      final routes = await widget.routesApi.findRoutes(
        start.point,
        destination.point,
        mode,
        via: _stopPoints,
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
    if (!mounted || answers != _answers) return;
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

  void _setAvoided(RoadKind kind, bool isAvoided) {
    setState(() {
      unawaited(widget.unwantedRoads!.setAvoided(kind, isAvoided: isAvoided));
      _findRoutes();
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

  void _showTurns(List<RouteTurn> turns) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => TurnList(turns: turns, onClose: () => Navigator.of(context).pop()),
      ),
    );
  }

  /// A trip can only begin where the person is.
  bool get _canStart {
    final isHere = _start?.isMyLocation ?? false;
    return isHere && widget.startTrip != null && _routes.isNotEmpty;
  }

  /// The trip screen opens by itself, when the trip has begun.
  Future<void> _startTrip() async {
    final route = _routes[_chosenRoute];
    final otherRoutes = [..._routes]..remove(route);
    final problem = await widget.startTrip!(route, otherRoutes, _destination!, _mode, _stop);
    if (problem == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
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
        if (_mode == TravelMode.drive) ?_buildRoadChoice(),
        if (answer == null) const LinearProgressIndicator(),
        if (problem != null) Text(problem),
        for (final (index, route) in _routes.indexed)
          RouteChoice(
            route: route,
            isChosen: index == _chosenRoute,
            onTap: () => setState(() => _chosenRoute = index),
          ),
        if (_routes.isNotEmpty) Text(routesNoteText(_routes[_chosenRoute].news)),
        ?_buildTurnsButton(),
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

  /// Returns null for a route without turns, as in the demo.
  Widget? _buildTurnsButton() {
    if (_routes.isEmpty) return null;
    final turns = turnsOf(_routes[_chosenRoute]);
    if (turns.isEmpty) return null;
    return TextButton.icon(
      onPressed: () => _showTurns(turns),
      icon: const Icon(Icons.format_list_bulleted),
      label: const Text('See all turns'),
    );
  }

  /// Returns null where the person can't choose the roads.
  Widget? _buildRoadChoice() {
    final unwantedRoads = widget.unwantedRoads;
    if (unwantedRoads == null) return null;
    return Wrap(
      spacing: 8,
      children: [
        for (final kind in RoadKind.values)
          FilterChip(
            label: Text(switch (kind) {
              RoadKind.tolls => 'Avoid tolls',
              RoadKind.highways => 'Avoid highways',
            }),
            selected: unwantedRoads.kinds.contains(kind),
            onSelected: (isAvoided) => _setAvoided(kind, isAvoided),
          ),
      ],
    );
  }
}
