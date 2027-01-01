import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'models.dart';
import 'places_on_trip.dart';
import 'road_news.dart';
import 'route_ahead.dart';
import 'route_from_here.dart';
import 'routes_api.dart';
import 'search_api.dart';
import 'trip_guide.dart';
import 'trip_news.dart';

/// How long the app waits before it asks for a new route again.
const timeBetweenNewRoutes = Duration(seconds: 10);

/// How often the app looks for new closures and crashes on the way.
const timeBetweenRoadNews = Duration(minutes: 5);

/// So near the destination, a trip that somebody ends counts as done. Many end
/// it while they look for a place to park.
const _nearDestinationMeters = 300;

/// Makes the stops of a new route from the ones still to come.
typedef _ChangeStops = List<AddedStop> Function(List<AddedStop> stops);

/// One trip from its start to its end: its route, its stops, and where the
/// person is. It finds a new route when it needs one, with or without a screen.
/// Tells its listeners of each change.
class OngoingTrip extends ChangeNotifier {
  OngoingTrip({
    required this._guide,
    required this._searchApi,
    required this._routesApi,
    required TripRoute route,
    required this.destination,
    required this.mode,
    this._otherRoutes = const [],
    List<AddedStop> stops = const [],
  }) : _routes = [route],
       _stops = route.placeStops(stops);

  final TripGuide _guide;
  final SearchApi _searchApi;
  final RoutesApi _routesApi;
  final TripEnd destination;
  final TravelMode mode;

  /// Told what the driver has to know about a new route.
  ValueChanged<String>? onMessage;

  /// Told when the person ended the trip outside the app, in its notification
  /// or in the car.
  VoidCallback? onEndedOutside;

  /// Told when the trip reaches its destination.
  VoidCallback? onArrived;

  StreamSubscription<TripUpdate>? _subscription;
  Timer? _newsTimer;

  /// Runs while it is too early to ask for a new route again.
  Timer? _newRoutePause;

  /// Ends when the last change of the route is done.
  Future<void> _lastRouteChange = Future.value();

  /// For a search without a connection.
  PlacesOnTrip? _placesOnTrip;

  /// The added stops still to come, in the order of the trip.
  List<AddedStop> _stops;
  List<TripRoute> _routes;

  /// Other ways to the destination, for when there is no connection.
  List<TripRoute> _otherRoutes;
  TripUpdate? _update;

  /// The last update of a trip that arrived has none.
  GeoPoint? _lastPosition;
  bool _isMuted = false;
  bool _isClosed = false;
  String? _noNewRoute;

  /// The one route of the trip. Always the same list until the route changes,
  /// because the map draws a new list again.
  List<TripRoute> get routes => _routes;

  /// Null until the trip begins.
  TripUpdate? get update => _update;

  bool get isMuted => _isMuted;

  /// What is left, with the traffic of now, which the update leaves out.
  Duration get timeLeft {
    final update = _update;
    if (update == null) return Duration.zero;
    return update.timeLeft + news.timeAdded(update.metersLeft);
  }

  /// Where the person is when they are at the destination, or nearly. Else null.
  GeoPoint? get placeAtDestination {
    final position = _lastPosition;
    if (position == null) return null;
    final isNear = metersBetween(position, destination.point) < _nearDestinationMeters;
    return isNear || _update?.phase == TripPhase.arrived ? position : null;
  }

  /// Why there is no new route after the person left the old one.
  String? get noNewRoute => _noNewRoute;

  /// What happens on the route.
  TripNews get news => TripNews(_routes.single);

  bool get _isGoing => !_isClosed && _update?.phase == TripPhase.going;

  /// Starts the trip. Returns why it can't, or null.
  Future<String?> start() async {
    _loadPlacesOnTrip();
    _subscription = _guide.updates.listen(_tripChanged);
    _newsTimer = Timer.periodic(timeBetweenRoadNews, (_) => unawaited(_refreshNews()));
    // Asked before the start, so that a stop always comes after it.
    _saveMap();
    try {
      await _guide.start(_routes.single);
      return null;
    } on PlatformException catch (error) {
      return "Can't start the trip: ${error.message}.";
    }
  }

  /// Ends the trip.
  @override
  void dispose() {
    _isClosed = true;
    _newRoutePause?.cancel();
    _newsTimer?.cancel();
    _placesOnTrip?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_guide.stop());
    super.dispose();
  }

  void setMuted(bool isMuted) {
    _isMuted = isMuted;
    unawaited(_guide.setMuted(isMuted));
    notifyListeners();
  }

  /// Silences the guide while the microphone listens, which would hear it too.
  void beginQuiet() => unawaited(_guide.setMuted(true));

  void endQuiet() => unawaited(_guide.setMuted(_isMuted));

  void _saveMap() => unawaited(_guide.saveMap([..._routes, ..._otherRoutes]));

  void _loadPlacesOnTrip() {
    final before = _placesOnTrip;
    before?.cancel();
    final places = PlacesOnTrip(_searchApi, _routes.single.points, mode, before: before);
    _placesOnTrip = places;
    unawaited(places.load());
  }

  void _tripChanged(TripUpdate update) {
    final last = _update;
    // The end stays on the screen, though the guide stops after it.
    if (last?.phase == TripPhase.arrived) return;
    if (update.phase == TripPhase.stopped) {
      // Before the first position the trip has not begun.
      if (last != null) onEndedOutside?.call();
      return;
    }
    _update = update;
    _lastPosition = update.position ?? _lastPosition;
    if (!update.isOffRoute) _noNewRoute = null;
    _dropPassedStops(update);
    notifyListeners();
    if (update.phase == TripPhase.arrived) {
      unawaited(_guide.stop());
      onArrived?.call();
    }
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
    final problem = await _inTurn(() async {
      final problem = await _useNewRoute((stops) => stops, null);
      if (problem == null || await _useSavedRoute()) return null;
      return problem;
    });
    if (_isClosed) return;
    _noNewRoute = problem;
    notifyListeners();
  }

  /// Goes on with a new route from here. Returns why there is none, or null.
  /// With a closure, only a route [around] it will do.
  Future<String?> _changeRoute(_ChangeStops changeStops, {RoadEvent? around}) =>
      _inTurn(() => _useNewRoute(changeStops, around));

  /// One change waits for the other, so that none undoes a stop of another.
  Future<String?> _inTurn(Future<String?> Function() changeRoute) async {
    final changeBefore = _lastRouteChange;
    final thisChange = Completer<void>();
    _lastRouteChange = thisChange.future;
    await changeBefore;
    try {
      return await changeRoute();
    } finally {
      thisChange.complete();
    }
  }

  Future<String?> _useNewRoute(_ChangeStops changeStops, RoadEvent? around) async {
    if (!_isGoing) return null;
    final stopsBefore = _stops;
    final stops = changeStops(stopsBefore);
    try {
      final routes = await _routesApi.findRoutes(
        _update!.position!,
        destination.point,
        mode,
        via: [for (final stop in stops) stop.point],
      );
      if (!_isGoing) return null;
      // The person passed a stop in the meantime, and this route leads back to it.
      if (_stops != stopsBefore) return await _useNewRoute(changeStops, around);
      if (around != null && routes.first.news.has(around)) return 'There is no way around it.';
      await _guide.replaceRoute(routes.first);
      if (_isClosed) return null;
      _routes = [routes.first];
      _otherRoutes = routes.sublist(1);
      _stops = stops;
      _saveMap();
      _loadPlacesOnTrip();
      notifyListeners();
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

  /// Goes on with a route on the phone, when the person is on one of them again.
  /// The guide itself only looks for the road that they left.
  Future<bool> _useSavedRoute() async {
    if (!_isGoing || _stops.isNotEmpty) return false;
    // The person may have come back while the server had time to answer.
    if (!_update!.isOffRoute) return true;
    final routeBefore = _routes.single;
    final savedRoutes = [routeBefore, ..._otherRoutes];
    for (final route in savedRoutes) {
      final routeAhead = routeFromHere(route, _update!.position!, _update!.heading);
      if (routeAhead == null) continue;
      try {
        await _guide.replaceRoute(routeAhead);
      } on PlatformException {
        return false;
      }
      if (_isClosed) return true;
      _routes = [routeAhead];
      _otherRoutes = [...savedRoutes]..remove(route);
      if (route != routeBefore) onMessage?.call('No connection. This is another way there.');
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Looks for new closures and crashes, and goes around a closure.
  Future<void> _refreshNews() async {
    // Off the route, a new one is on its way with its own news.
    if (!_isGoing || _update!.isOffRoute) return;
    final route = _routes.single;
    final freshNews = await _askNews(route);
    // The route can have changed in the meantime.
    if (_isClosed || route != _routes.single || freshNews == null || !freshNews.isKnown) return;
    // A new list, so that the map draws the new events too.
    _routes = [route.withNews(freshNews)];
    notifyListeners();
    final closure = news.nextClosure(_update!.metersLeft);
    if (closure == null) return;
    // Without a way around it, the sign still tells about the closure.
    final problem = await _changeRoute((stops) => stops, around: closure);
    if (problem != null || _isClosed) return;
    onMessage?.call('${closure.road} is closed ahead. This way goes around it.');
  }

  /// Returns what happens on [route], or null when nobody can tell it now.
  Future<RoadNews?> _askNews(TripRoute route) async {
    try {
      return await _routesApi.findNews(route, mode);
    } on NotHome {
      return null;
    } on SignInAgain {
      return null;
    } on ServerRefused {
      return null;
    }
  }

  /// Finds [text] on the way ahead, also without a connection.
  Future<List<PlaceAhead>> searchAhead(String text) async {
    final update = _update!;
    final route = routeAhead(_routes.single.points, update.position!, update.metersLeft);
    try {
      return await _searchApi.searchAlong(text, route, mode);
    } on NotHome {
      return _placesOnTrip!.find(text, _update!.metersLeft) ?? (throw const NotHome());
    } on SignInAgain {
      return _placesOnTrip!.find(text, _update!.metersLeft) ?? (throw const SignInAgain());
    }
  }

  /// Makes a stop from a place that [searchAhead] found.
  AddedStop stopAt(PlaceAhead found) {
    final metersFromEnd = _update!.metersLeft - found.place.distanceKm * 1000;
    return AddedStop(
      name: found.place.name,
      point: found.place.point,
      metersFromEnd: metersFromEnd,
    );
  }

  /// Goes by [stop] too. Returns why it can't, or null.
  Future<String?> addStop(AddedStop stop) => _changeRoute((stops) => _withStop(stops, stop));

  /// Puts [newStop] where the trip reaches it.
  List<AddedStop> _withStop(List<AddedStop> stops, AddedStop newStop) {
    final allStops = [...stops, newStop];
    allStops.sort((a, b) => b.metersFromEnd.compareTo(a.metersFromEnd));
    return allStops;
  }

  /// Leaves out [stop] again. Returns why it can't, or null.
  Future<String?> removeStop(AddedStop stop) async {
    // The person can have passed it, or arrived.
    if (!_stops.contains(stop)) return null;
    return _changeRoute((stops) => [...stops]..remove(stop));
  }
}
