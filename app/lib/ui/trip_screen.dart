import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/ongoing_trip.dart';
import '../data/routes_api.dart';
import '../data/sharing_api.dart';
import '../data/trip_guide.dart';
import '../data/trip_sharing.dart';
import '../data/trip_voice.dart';
import '../data/turn_list.dart';
import 'along_route_panel.dart';
import 'map_view.dart';
import 'road_event_sign.dart';
import 'share_trip_panel.dart';
import 'speed_sign.dart';
import 'trip_bar.dart';
import 'trip_voice_bar.dart';
import 'turn_banner.dart';
import 'turn_list.dart';

/// Closer than this, the driver sees what happens on the road ahead.
const _eventShownMeters = 8000.0;

/// How much of the map's top the turn banner covers.
const _coveredTop = 180.0;

/// A trip in progress: the next turn, the map around the person, and the time.
class TripScreen extends StatefulWidget {
  /// Tells this screen from the others that are open.
  static const routeName = 'trip';

  const TripScreen({
    super.key,
    required this.trip,
    required this.onEnd,
    required this.serverAddress,
    required this.sharingApi,
    this.voice,
    required this.buildMap,
  });

  final OngoingTrip trip;

  /// Ends the trip, which closes this screen.
  final VoidCallback onEnd;
  final String? serverAddress;
  final SharingApi sharingApi;

  /// Null when the driver can't speak to the app.
  final TripVoice? voice;
  final BuildMap buildMap;

  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<TripScreen> {
  OngoingTrip get _trip => widget.trip;

  /// What the screen showed last, to notice when the person moves.
  TripUpdate? _shownUpdate;
  MapMove? _move;

  /// Where the person is and which way they go, for the arrow on the map.
  TripPlace? _place;

  /// False after the person moved the map by hand.
  bool _followsPerson = true;

  /// Where each finger touched the map, to tell a drag from a tap.
  final _touches = <int, Offset>{};
  bool _isSearchOpen = false;
  bool _isVoiceOpen = false;
  bool _isSharingOpen = false;
  bool _areTurnsOpen = false;

  /// Ends with this screen, which stays open as long as the trip.
  late final _sharing = TripSharing(_trip, widget.sharingApi);

  /// What the driver said to look for. Null when they opened the search by hand.
  String? _spokenSearch;

  /// What the search along the route found.
  List<GeoPoint> _choices = const [];

  @override
  void initState() {
    super.initState();
    _trip.addListener(_tripChanged);
    _trip.onMessage = _tell;
    _sharing.addListener(_sharingChanged);
    // The trip can be on its way for a while, when the car started it.
    _updatePlace();
    _followAgain();
  }

  @override
  void dispose() {
    _trip.removeListener(_tripChanged);
    _trip.onMessage = null;
    _sharing.dispose();
    super.dispose();
  }

  void _sharingChanged() => setState(() {});

  void _tell(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _tripChanged() {
    setState(() {
      final update = _trip.update;
      final hasMoved = update != _shownUpdate;
      _shownUpdate = update;
      if (!hasMoved) return;
      _updatePlace();
      if (_followsPerson) _moveWithPerson();
    });
  }

  /// Someone who stands still has no heading, and keeps looking the same way.
  void _updatePlace() {
    final update = _trip.update;
    final position = update?.position;
    if (position == null) return;
    _place = TripPlace(position, update!.heading ?? _place?.heading ?? 0);
  }

  void _moveWithPerson() {
    final update = _trip.update;
    final position = update?.position;
    if (position != null) _move = MoveWithPerson(position, update!.heading);
  }

  /// Stops following when a finger drags the map. A tap moves nothing.
  void _fingerMoved(PointerMoveEvent event) {
    final start = _touches[event.pointer];
    if (!_followsPerson || start == null) return;
    if ((event.position - start).distance < kTouchSlop) return;
    setState(() => _followsPerson = false);
  }

  void _showPlacesAhead(List<PlaceAhead> places) {
    setState(() {
      _choices = [for (final found in places) found.place.point];
      if (places.isEmpty) return;
      _followsPerson = false;
      final points = [_trip.update!.position!, ..._choices];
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
    final newStop = _trip.stopAt(found);
    _closeSearch();
    final problem = await _trip.addStop(newStop);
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

  Future<void> _removeStop(AddedStop stop) async {
    final problem = await _trip.removeStop(stop);
    if (problem != null && mounted) _tell(problem);
  }

  /// Whether something has the place of the bar at the bottom.
  bool get _isPanelOpen => _isSearchOpen || _isVoiceOpen || _isSharingOpen || _areTurnsOpen;

  void _openTurns() => setState(() => _areTurnsOpen = true);

  void _openVoice() {
    setState(() => _isVoiceOpen = true);
    _trip.beginQuiet();
  }

  void _closeVoice() => setState(() => _isVoiceOpen = false);

  void _doRequest(SpokenRequest request) {
    _closeVoice();
    final search = request.search;
    final problem = request.problem;
    if (search != null) _openSearch(search);
    if (problem != null) _tell(problem);
    switch (request.command) {
      case TripCommand.mute:
        _trip.setMuted(true);
      case TripCommand.unmute:
        _trip.setMuted(false);
      case TripCommand.end:
        widget.onEnd();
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
    setState(() {
      _followsPerson = true;
      _moveWithPerson();
    });
  }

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
    if ((wantsToEnd ?? false) && mounted) widget.onEnd();
  }

  @override
  Widget build(BuildContext context) {
    final update = _trip.update ?? const TripUpdate(phase: TripPhase.going);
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
                  if (_trip.mode == TravelMode.drive && update.phase == TripPhase.going)
                    Positioned(left: 16, bottom: 48, child: _buildSpeed(update)),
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
        search: _trip.searchAhead,
        firstSearch: _spokenSearch,
        onFound: _showPlacesAhead,
        onChosen: _addStop,
        onClose: _closeSearch,
      );
    }
    if (_isSharingOpen && update.phase == TripPhase.going) {
      return ShareTripPanel(
        sharing: _sharing,
        destination: _trip.destination.name,
        onClose: () => setState(() => _isSharingOpen = false),
      );
    }
    if (_areTurnsOpen && update.phase == TripPhase.going) {
      return TurnList(
        turns: _turnsAhead(update),
        onClose: () => setState(() => _areTurnsOpen = false),
      );
    }
    final voice = widget.voice;
    if (_isVoiceOpen && voice != null && update.phase == TripPhase.going) {
      return TripVoiceBar(
        voice: voice,
        onRecorded: _trip.endQuiet,
        onRequest: _doRequest,
        onClose: _closeVoice,
      );
    }
    return TripBar(
      update: update,
      timeLeft: _trip.timeLeft,
      destination: _trip.destination.name,
      sharedWith: _sharing.people,
      onShare: () => setState(() => _isSharingOpen = true),
      onEnd: widget.onEnd,
    );
  }

  List<RouteTurn> _turnsAhead(TripUpdate update) {
    return [
      for (final routeTurn in turnsOf(_trip.routes.single))
        if (routeTurn.metersFromEnd <= update.metersLeft) routeTurn,
    ];
  }

  Widget _buildMap() {
    return Listener(
      onPointerDown: (event) => _touches[event.pointer] = event.position,
      onPointerMove: _fingerMoved,
      onPointerUp: (event) => _touches.remove(event.pointer),
      onPointerCancel: (event) => _touches.remove(event.pointer),
      child: widget.buildMap(
        serverAddress: widget.serverAddress,
        pin: _trip.destination.point,
        move: _move,
        routes: _trip.routes,
        choices: _choices,
        showsMyLocation: true,
        isOnTrip: true,
        tripPlace: _place,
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
            ? _OffRouteSign(noNewRoute: _trip.noNewRoute)
            : _buildTurnAndEvent(update),
      ),
    );
  }

  Widget _buildTurnAndEvent(TripUpdate update) {
    final next = _trip.news.next(update.metersLeft, withinMeters: _eventShownMeters);
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        TurnBanner(update: update, onTap: _isPanelOpen ? null : _openTurns),
        if (next != null) RoadEventSign(event: next.$1, metersAhead: next.$2),
      ],
    );
  }

  Widget _buildSpeed(TripUpdate update) {
    // Off the route, nobody knows which road this is.
    final limit = update.isOffRoute ? null : _trip.routes.single.speedLimitAt(update.metersLeft);
    return SpeedSign(limit: limit, metersPerSecond: update.metersPerSecond);
  }

  Widget _buildButtons() {
    final canAsk = _trip.update?.phase == TripPhase.going && !_isPanelOpen;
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
          tooltip: _trip.isMuted ? 'Turn the voice on' : 'Mute the voice',
          onPressed: () => _trip.setMuted(!_trip.isMuted),
          child: Icon(_trip.isMuted ? Icons.volume_off : Icons.volume_up),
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
