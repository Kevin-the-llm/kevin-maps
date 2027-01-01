import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/my_places.dart';
import '../data/phone_alarm.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/trip_time.dart';
import '../data/turn_list.dart';
import '../data/unwanted_roads.dart';
import 'close_for_sign_in.dart';
import 'leave_alarm_button.dart';
import 'map_view.dart';
import 'road_news_words.dart';
import 'route_choice.dart';
import 'search_screen.dart';
import 'travel_mode_picker.dart';
import 'trip_ends_card.dart';
import 'trip_time_dialog.dart';
import 'trip_time_words.dart';
import 'turn_list.dart';

/// How much of the map's top the card with the two ends covers.
const _coveredTop = 130.0;

/// The server takes ten points, with the start and the destination.
const _mostStops = 8;

/// Starts a trip on [route] from where the person is. Returns why it can't, or null.
typedef StartTrip = Future<String?> Function(
  TripRoute route,
  List<TripRoute> otherRoutes,
  TripEnd destination,
  TravelMode mode,
  List<AddedStop> stops,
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
    this.alarm,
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

  /// Null where the app can't set an alarm.
  final PhoneAlarm? alarm;
  final BuildMap buildMap;

  @override
  State<DirectionsScreen> createState() => _DirectionsScreenState();
}

class _DirectionsScreenState extends State<DirectionsScreen> {
  late TripEnd? _start = widget.start;
  late TripEnd? _destination = widget.destination;
  late TravelMode _mode = widget.mode;

  /// In the order of the trip.
  late List<AddedStop> _stops = [?widget.stop];

  /// Always the same list until the stops change, because the map draws a new
  /// list again.
  late List<GeoPoint> _stopPoints = _pointsOf(_stops);
  int _chosenRoute = 0;

  /// Null when the person leaves now.
  TripTime? _tripTime;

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
    final coveredTop = _coveredTop + stopsHeight(_stops.length);
    if (points.isNotEmpty) _move = MoveToFit(points, coveredTop: coveredTop);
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

  List<GeoPoint> _pointsOf(List<AddedStop> stops) => [for (final stop in stops) stop.point];

  void _changeStops(List<AddedStop> stops) {
    setState(() {
      _stops = stops;
      _stopPoints = _pointsOf(stops);
      _findRoutes();
    });
  }

  Future<void> _addStop() async {
    final place = await _searchEnd();
    if (place == null || !mounted) return;
    // The trip finds out where it comes when it has a route.
    final stop = AddedStop(name: place.name, point: place.point, metersFromEnd: 0);
    _changeStops([..._stops, stop]);
  }

  void _removeStop(int index) => _changeStops([..._stops]..removeAt(index));

  void _moveStop(int from, int to) {
    final stops = [..._stops];
    final stop = stops.removeAt(from);
    stops.insert(to, stop);
    _changeStops(stops);
  }

  void _swapEnds() {
    final oldStart = _start;
    _start = _destination;
    _destination = oldStart;
    _changeStops(_stops.reversed.toList());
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
      _start = start;
      _findRoutes();
    });
  }

  Future<void> _changeDestination() async {
    final destination = await _searchEnd();
    if (destination == null || !mounted) return;
    setState(() {
      _destination = destination;
      _findRoutes();
    });
  }

  Future<void> _chooseTime() async {
    final choice = await showDialog<TripTimeChoice>(
      context: context,
      builder: (_) => TripTimeDialog(tripTime: _tripTime),
    );
    if (choice == null || !mounted) return;
    setState(() => _tripTime = choice.tripTime);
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
    final problem = await widget.startTrip!(route, otherRoutes, _destination!, _mode, _stops);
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
                      stops: _stops,
                      onRemoveStop: _removeStop,
                      onMoveStop: _moveStop,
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
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: _buildChoices(),
                    ),
                  ),
                  // Below the list, so that nobody has to scroll to start.
                  if (_canStart) _buildStartButton(),
                ],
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        TravelModePicker(answers: _answers, chosen: _mode, onChoose: _chooseMode),
        _buildWishes(),
        if (answer == null) const LinearProgressIndicator(),
        if (problem != null) Text(problem),
        for (final (index, route) in _routes.indexed)
          RouteChoice(
            route: route,
            isChosen: index == _chosenRoute,
            onTap: () => setState(() => _chosenRoute = index),
          ),
        if (_routes.isNotEmpty) ?_buildPlan(_routes[_chosenRoute]),
        if (_routes.isNotEmpty) Text(routesNoteText(_routes[_chosenRoute].news)),
        ?_buildTurnsButton(),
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

  /// Says when to leave and when the trip ends. Returns null when the person
  /// leaves now. The traffic of now says nothing about later, so it is left out.
  Widget? _buildPlan(TripRoute route) {
    final tripTime = _tripTime;
    if (tripTime == null) return null;
    final words = tripPlanText(context, tripTime, route.duration, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text('$words This counts no traffic.', style: const TextStyle(fontSize: 17)),
        LeaveAlarmButton(
          leaveAt: tripTime.leaveAt(route.duration),
          destination: _destination!.name,
          alarm: widget.alarm,
        ),
      ],
    );
  }

  Widget _buildStartButton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: FilledButton.icon(
        onPressed: _startTrip,
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        icon: const Icon(Icons.navigation),
        label: const Text('Start', style: TextStyle(fontSize: 18)),
      ),
    );
  }

  /// What the person can change about the way.
  Widget _buildWishes() {
    final unwantedRoads = widget.unwantedRoads;
    final canChooseRoads = unwantedRoads != null && _mode == TravelMode.drive;
    return Wrap(
      spacing: 8,
      children: [
        ActionChip(
          avatar: const Icon(Icons.schedule),
          label: Text(tripTimeText(context, _tripTime, DateTime.now())),
          onPressed: _chooseTime,
        ),
        if (_stops.length < _mostStops)
          ActionChip(
            avatar: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Add a stop'),
            onPressed: _addStop,
          ),
        if (canChooseRoads)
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
