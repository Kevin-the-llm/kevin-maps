import 'dart:async';

import 'package:flutter/services.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/places_on_trip.dart';
import '../data/road_news.dart';
import '../data/route_ahead.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/trip_guide.dart';
import '../data/trip_news.dart';
import '../data/trip_voice.dart';
import 'along_route_panel.dart';
import 'map_view.dart';
import 'road_event_sign.dart';
import 'trip_bar.dart';
import 'trip_voice_bar.dart';
import 'turn_banner.dart';

/// How long the app waits before it asks for a new route again.
const timeBetweenNewRoutes = Duration(seconds: 10);

/// How often the app looks for new closures and crashes on the way.
const timeBetweenRoadNews = Duration(minutes: 5);

/// Closer than this, the driver sees what happens on the road ahead.
const _eventShownMeters = 8000.0;

/// How much of the map's top the turn banner covers.
const _coveredTop = 180.0;

/// Makes the stops of a new route from the ones still to come.
typedef _ChangeStops = List<AddedStop> Function(List<AddedStop> stops);

/// A trip in progress: the next turn, the map around the person, and the time.
class TripScreen extends StatefulWidget {
  /// Tells this screen from the others that are open.
  static const routeName = 'trip';

  const TripScreen({
    super.key,
    required this.tripGuide,
    required this.searchApi,
    required this.routesApi,
    required this.serverAddress,
    required this.route,
    required this.destination,
    required this.mode,
    this.stop,
    this.voice,
    required this.buildMap,
  });

  final TripGuide tripGuide;
  final SearchApi searchApi;
  final RoutesApi routesApi;
  final String? serverAddress;
  final TripRoute route;
  final TripEnd destination;
  final TravelMode mode;

  /// A stop that [route] already has, or null.
  final AddedStop? stop;

  /// Null when the driver can't speak to the app.
  final TripVoice? voice;
  final BuildMap buildMap;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  /// The one route of the trip. Always the same list until the route changes,
  /// because the map draws a new list again.
  late List<TripRoute> _routes = [widget.route];
  late final StreamSubscription<TripUpdate> _subscription;

  /// Null until the trip begins.
  TripUpdate? _update;
  MapMove? _move;
  bool _isMuted = false;

  /// False after the person moved the map by hand.
  bool _followsPerson = true;

  /// Runs while it is too early to ask for a new route again.
  Timer? _newRoutePause;

  /// The added stops still to come, in the order of the trip.
  late List<AddedStop> _stops = [?widget.stop];

  /// Ends when the last change of the route is done.
  Future<void> _lastRouteChange = Future.value();
  bool _isSearchOpen = false;
  bool _isVoiceOpen = false;

  /// What the driver said to look for. Null when they opened the search by hand.
  String? _spokenSearch;

  /// For a search without a connection.
  PlacesOnTrip? _placesOnTrip;

  /// What happens on the route.
  TripNews get _news => TripNews(_routes.single);
  late final Timer _newsTimer;

  /// What the search along the route found.
  List<GeoPoint> _choices = const [];

  /// Why there is no new route after the person left the old one.
  String? _noNewRoute;

  @override
  void initState() {
    super.initState();
    _loadPlacesOnTrip();
    _subscription = widget.tripGuide.updates.listen(_tripChanged);
    _newsTimer = Timer.periodic(timeBetweenRoadNews, (_) => unawaited(_refreshNews()));
    unawaited(_start());
  }

  @override
  void dispose() {
    _newRoutePause?.cancel();
    _newsTimer.cancel();
    _placesOnTrip?.cancel();
    unawaited(_subscription.cancel());
    unawaited(widget.tripGuide.stop());
    super.dispose();
  }

  void _loadPlacesOnTrip() {
    final before = _placesOnTrip;
    before?.cancel();
    final route = _routes.single.points;
    final places = PlacesOnTrip(widget.searchApi, route, widget.mode, before: before);
    _placesOnTrip = places;
    unawaited(places.load());
  }

  Future<void> _start() async {
    try {
      await widget.tripGuide.start(widget.route);
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text("Can't start the trip: ${error.message}.")));
      Navigator.of(context).pop();
    }
  }

  void _tripChanged(TripUpdate update) {
    final last = _update;
    // The end stays on the screen, though the guide stops after it.
    if (last?.phase == TripPhase.arrived) return;
    if (update.phase == TripPhase.stopped) {
      // Before the first position the trip has not begun. After it, the person
      // ended the trip in its notification.
      if (last != null) _close();
      return;
    }
    setState(() {
      _update = update;
      final position = update.position;
      if (_followsPerson && position != null) _move = MoveWithPerson(position, update.heading);
      if (!update.isOffRoute) _noNewRoute = null;
      _dropPassedStops(update);
    });
    if (update.phase == TripPhase.arrived) unawaited(widget.tripGuide.stop());
    if (update.isOffRoute) unawaited(_findNewRoute());
  }

  void _dropPassedStops(TripUpdate update) {
    // The last stop left is the destination.
    final stopsPassed = _stops.length - (update.stopsLeft - 1);
    if (update.phase == TripPhase.going && stopsPassed > 0) _stops = _stops.sublist(stopsPassed);
  }

  Future<void> _findNewRoute() async {
    if (_newRoutePause?.isActive ?? false) return;
    _newRoutePause = Timer(timeBetweenNewRoutes, () {});
    final problem = await _changeRoute((stops) => stops);
    if (mounted) setState(() => _noNewRoute = problem);
  }

  /// Goes on with a new route from here. Returns why there is none, or null.
  /// One change waits for the other, so that none undoes a stop of another.
  /// With a closure, only a route [around] it will do.
  Future<String?> _changeRoute(_ChangeStops changeStops, {RoadEvent? around}) async {
    final changeBefore = _lastRouteChange;
    final thisChange = Completer<void>();
    _lastRouteChange = thisChange.future;
    await changeBefore;
    try {
      return await _useNewRoute(changeStops, around);
    } finally {
      thisChange.complete();
    }
  }

  Future<String?> _useNewRoute(_ChangeStops changeStops, RoadEvent? around) async {
    if (!mounted || _update?.phase != TripPhase.going) return null;
    final stopsBefore = _stops;
    final stops = changeStops(stopsBefore);
    try {
      final routes = await widget.routesApi.findRoutes(
        _update!.position!,
        widget.destination.point,
        widget.mode,
        via: [for (final stop in stops) stop.point],
      );
      if (!mounted || _update?.phase != TripPhase.going) return null;
      // The person passed a stop in the meantime, and this route leads back to it.
      if (_stops != stopsBefore) return await _useNewRoute(changeStops, around);
      if (around != null && routes.first.news.has(around)) return 'There is no way around it.';
      await widget.tripGuide.replaceRoute(routes.first);
      if (mounted) {
        setState(() {
          _routes = [routes.first];
          _stops = stops;
        });
        _loadPlacesOnTrip();
      }
      return null;
    } on NotHome {
      return 'No connection, so no new route.';
    } on SignInAgain {
      // The trip matters more than the login, so sign-in waits until it ends.
      return 'Your login ended, so no new route.';
    } on ServerRefused catch (refusal) {
      return refusal.message;
    } on PlatformException {
      return 'The new route could not be read.';
    }
  }

  /// Looks for new closures and crashes, and goes around a closure.
  Future<void> _refreshNews() async {
    final update = _update;
    // Off the route, a new one is on its way with its own news.
    if (update == null || update.phase != TripPhase.going || update.isOffRoute) return;
    final route = _routes.single;
    final news = await _askNews(route);
    // The route can have changed in the meantime.
    if (!mounted || route != _routes.single || news == null || !news.isKnown) return;
    // A new list, so that the map draws the new events too.
    setState(() => _routes = [route.withNews(news)]);
    final closure = _news.nextClosure(_update!.metersLeft);
    if (closure == null) return;
    // Without a way around it, the sign still tells about the closure.
    final problem = await _changeRoute((stops) => stops, around: closure);
    if (problem != null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${closure.road} is closed ahead. This way goes around it.')),
    );
  }

  /// Returns what happens on [route], or null when nobody can tell it now.
  Future<RoadNews?> _askNews(TripRoute route) async {
    try {
      return await widget.routesApi.findNews(route, widget.mode);
    } on NotHome {
      return null;
    } on SignInAgain {
      return null;
    } on ServerRefused {
      return null;
    }
  }

  Future<List<PlaceAhead>> _searchAlongRoute(String text) async {
    final update = _update!;
    final route = routeAhead(_routes.single.points, update.position!, update.metersLeft);
    try {
      return await widget.searchApi.searchAlong(text, route, widget.mode);
    } on NotHome {
      return _placesOnTrip!.find(text, _update!.metersLeft) ?? (throw const NotHome());
    } on SignInAgain {
      return _placesOnTrip!.find(text, _update!.metersLeft) ?? (throw const SignInAgain());
    }
  }

  void _showPlacesAhead(List<PlaceAhead> places) {
    setState(() {
      _choices = [for (final found in places) found.place.point];
      if (places.isEmpty) return;
      _followsPerson = false;
      final points = [_update!.position!, ..._choices];
      _move = MoveToFit(points, coveredTop: _coveredTop);
    });
  }

  void _closeSearch() {
    setState(() {
      _isSearchOpen = false;
      _choices = const [];
    });
    _followAgain();
  }

  Future<void> _addStop(PlaceAhead found) async {
    final update = _update!;
    final metersFromEnd = update.metersLeft - found.place.distanceKm * 1000;
    final newStop = AddedStop(
      name: found.place.name,
      point: found.place.point,
      metersFromEnd: metersFromEnd,
    );
    _closeSearch();
    final problem = await _changeRoute((stops) => _withStop(stops, newStop));
    if (!mounted) return;
    // Without a way there, the person still sees where it is.
    if (problem != null) setState(() => _choices = [found.place.point]);
    ScaffoldMessenger.of(context).showSnackBar(
      problem == null
          ? SnackBar(
              content: Text('Added ${found.place.name}.'),
              action: SnackBarAction(label: 'Undo', onPressed: () => _removeStop(newStop)),
            )
          : SnackBar(content: Text('$problem ${found.place.name} stays on the map.')),
    );
  }

  /// Puts [newStop] where the trip reaches it.
  List<AddedStop> _withStop(List<AddedStop> stops, AddedStop newStop) {
    final allStops = [...stops, newStop];
    allStops.sort((a, b) => b.metersFromEnd.compareTo(a.metersFromEnd));
    return allStops;
  }

  Future<void> _removeStop(AddedStop stop) async {
    // The person can have passed it, or arrived.
    if (!_stops.contains(stop)) return;
    final problem = await _changeRoute((stops) => [...stops]..remove(stop));
    if (problem == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
  }

  void _setMuted(bool isMuted) {
    setState(() => _isMuted = isMuted);
    unawaited(widget.tripGuide.setMuted(isMuted));
  }

  void _openVoice() {
    setState(() => _isVoiceOpen = true);
    // The microphone would hear the spoken turns too.
    unawaited(widget.tripGuide.setMuted(true));
  }

  /// Lets the guide speak again. Runs after the trip too, so it has no setState.
  void _endQuiet() => unawaited(widget.tripGuide.setMuted(_isMuted));

  void _closeVoice() => setState(() => _isVoiceOpen = false);

  void _doRequest(SpokenRequest request) {
    _closeVoice();
    final search = request.search;
    final problem = request.problem;
    if (search != null) _openSearch(search);
    if (problem != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(problem)));
    }
    switch (request.command) {
      case TripCommand.mute:
        _setMuted(true);
      case TripCommand.unmute:
        _setMuted(false);
      case TripCommand.end:
        _close();
      case null:
        break;
    }
  }

  void _openSearch([String? spokenSearch]) {
    setState(() {
      _isSearchOpen = true;
      _spokenSearch = spokenSearch;
    });
  }

  void _followAgain() {
    final position = _update?.position;
    setState(() {
      _followsPerson = true;
      if (position != null) _move = MoveWithPerson(position, _update?.heading);
    });
  }

  /// Goes back to the first screen, which ends the trip.
  void _close() => Navigator.of(context).popUntil((route) => route.isFirst);

  Future<void> _askToEnd() async {
    final wantsToEnd = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End the trip?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go on')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('End')),
        ],
      ),
    );
    if ((wantsToEnd ?? false) && mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final update = _update ?? const TripUpdate(phase: TripPhase.going);
    return PopScope(
      canPop: false,
      // The back gesture is too easy to make by accident in a car.
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_askToEnd());
      },
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(child: _buildMap()),
                  if (update.phase == TripPhase.going) _buildSigns(update),
                  Positioned(right: 16, bottom: 48, child: _buildButtons()),
                ],
              ),
            ),
            SafeArea(top: false, child: _buildBottom(update)),
          ],
        ),
      ),
    );
  }

  Widget _buildBottom(TripUpdate update) {
    if (_isSearchOpen && update.phase == TripPhase.going) {
      return AlongRoutePanel(
        search: _searchAlongRoute,
        firstSearch: _spokenSearch,
        onFound: _showPlacesAhead,
        onChosen: _addStop,
        onClose: _closeSearch,
      );
    }
    final voice = widget.voice;
    if (_isVoiceOpen && voice != null && update.phase == TripPhase.going) {
      return TripVoiceBar(
        voice: voice,
        onRecorded: _endQuiet,
        onRequest: _doRequest,
        onClose: _closeVoice,
      );
    }
    return TripBar(update: update, destination: widget.destination.name, onEnd: _close);
  }

  Widget _buildMap() {
    return Listener(
      onPointerDown: (_) {
        if (_followsPerson) setState(() => _followsPerson = false);
      },
      child: widget.buildMap(
        serverAddress: widget.serverAddress,
        pin: widget.destination.point,
        move: _move,
        routes: _routes,
        choices: _choices,
        showsMyLocation: true,
        onCenterChanged: (_) {},
        onMyLocation: (_) {},
      ),
    );
  }

  Widget _buildSigns(TripUpdate update) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: update.isOffRoute
            ? _OffRouteSign(noNewRoute: _noNewRoute)
            : _buildTurnAndEvent(update),
      ),
    );
  }

  Widget _buildTurnAndEvent(TripUpdate update) {
    final next = _news.next(update.metersLeft, withinMeters: _eventShownMeters);
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        TurnBanner(update: update),
        if (next != null) RoadEventSign(event: next.$1, metersAhead: next.$2),
      ],
    );
  }

  Widget _buildButtons() {
    final isPanelOpen = _isSearchOpen || _isVoiceOpen;
    final canAsk = _update?.phase == TripPhase.going && !isPanelOpen;
    return Column(
      spacing: 12,
      children: [
        if (!_followsPerson)
          FloatingActionButton(
            heroTag: 'follow',
            tooltip: 'Follow me again',
            onPressed: _followAgain,
            child: const Icon(Icons.navigation),
          ),
        if (canAsk && widget.voice != null)
          FloatingActionButton(
            heroTag: 'voice',
            tooltip: 'Say it to Kevin',
            onPressed: _openVoice,
            child: const Icon(Icons.mic),
          ),
        if (canAsk)
          FloatingActionButton(
            heroTag: 'search',
            tooltip: 'Search along the route',
            onPressed: _openSearch,
            child: const Icon(Icons.search),
          ),
        FloatingActionButton(
          heroTag: 'sound',
          tooltip: _isMuted ? 'Turn the voice on' : 'Mute the voice',
          onPressed: () => _setMuted(!_isMuted),
          child: Icon(_isMuted ? Icons.volume_off : Icons.volume_up),
        ),
      ],
    );
  }
}

/// Says that the person left the route, and what the app does about it.
class _OffRouteSign extends StatelessWidget {
  const _OffRouteSign({required this.noNewRoute});

  /// Null while the app still looks for a new route.
  final String? noNewRoute;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final problem = noNewRoute;
    return Material(
      color: colors.errorContainer,
      elevation: 3,
      borderRadius: BorderRadius.circular(24),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        textColor: colors.onErrorContainer,
        iconColor: colors.onErrorContainer,
        leading: Icon(problem == null ? Icons.alt_route : Icons.link_off, size: 32),
        title: const Text(
          'Off the route',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        subtitle: Text(
          problem == null ? 'Finding a new one' : '$problem The old route is still on the map.',
          style: const TextStyle(fontSize: 17),
        ),
      ),
    );
  }
}
