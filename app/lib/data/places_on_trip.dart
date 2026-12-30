import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'models.dart';
import 'route_ahead.dart';
import 'routes_api.dart';
import 'search_api.dart';

/// The words that find the most needed stops on the server.
const gasWords = 'gas station';
const foodWords = 'restaurant';
const restroomWords = 'restroom';

/// The server gives three places, mostly near the start of what it is asked. So
/// it is asked for each ten miles, and no part of the trip has a long gap.
const _stretchMeters = 16000.0;

/// Closer than this, it is too late to turn off.
const _shortestAheadMeters = 300;
const _mostPlaces = 3;

/// How long the app waits after a failed question before it asks again.
const timeBetweenPlaceQuestions = Duration(seconds: 30);

/// A place, and how far before the end of the route it comes.
class _KeptPlace {
  const _KeptPlace(this.found, this.metersFromEnd);

  final PlaceAhead found;
  final double metersFromEnd;
}

/// One question for the server: what to look for, and where.
typedef _Question = ({String words, RouteStretch stretch});

/// Gas, food and restrooms along one route, kept for when the connection is
/// gone. They are only in memory, so they end with the trip.
class PlacesOnTrip {
  PlacesOnTrip(this._searchApi, this._route, this._mode, {this._before});

  final SearchApi _searchApi;
  final List<GeoPoint> _route;
  final TravelMode _mode;
  final _kept = <String, List<_KeptPlace>>{gasWords: [], foodWords: [], restroomWords: []};

  /// The places of the route before this one. They go to the same destination,
  /// so they help until this route has its own.
  PlacesOnTrip? _before;
  Timer? _nextTry;
  bool _isComplete = false;
  bool _isCancelled = false;

  /// Stops asking, because the trip ended or has another route.
  void cancel() {
    _isCancelled = true;
    _nextTry?.cancel();
  }

  /// Asks for the places, the nearest stretch first.
  Future<void> load() {
    return _loadAll([
      for (final stretch in routeStretches(_route, _stretchMeters))
        for (final words in _kept.keys) (words: words, stretch: stretch),
    ]);
  }

  /// Asks [questions] in order. When one fails, tries again later from there.
  Future<void> _loadAll(List<_Question> questions) async {
    for (var index = 0; index < questions.length; index++) {
      if (_isCancelled) return;
      final question = questions[index];
      final isAnswered = await _tryStretch(question.words, question.stretch);
      if (isAnswered) continue;
      if (_isCancelled) return;
      final questionsLeft = questions.sublist(index);
      _nextTry = Timer(timeBetweenPlaceQuestions, () => unawaited(_loadAll(questionsLeft)));
      return;
    }
    _isComplete = true;
    _before = null;
  }

  Future<bool> _tryStretch(String words, RouteStretch stretch) async {
    try {
      await _loadStretch(words, stretch);
      return true;
    } on NotHome {
      return false;
    } on SignInAgain {
      return false;
    } on ServerRefused {
      return false;
    }
  }

  Future<void> _loadStretch(String words, RouteStretch stretch) async {
    final places = await _searchApi.searchAlong(words, stretch.points, _mode);
    final kept = _kept[words]!;
    for (final found in places) {
      // The stretches overlap a little, so two of them can have the same place.
      final isKnown = kept.any((other) => other.found.place.point.isSameAs(found.place.point));
      if (isKnown) continue;
      final metersFromEnd = stretch.metersFromEnd - found.place.distanceKm * 1000;
      kept.add(_KeptPlace(found, metersFromEnd));
    }
  }

  /// Returns the next places for [words], or null when it can't know them.
  List<PlaceAhead>? find(String words, double metersLeft) {
    final kept = _kept[words];
    if (kept == null) return null;
    final ahead = [
      for (final place in kept)
        if (metersLeft - place.metersFromEnd > _shortestAheadMeters) place,
    ];
    if (ahead.isEmpty && !_isComplete) return _before?.find(words, metersLeft);
    ahead.sort((a, b) => b.metersFromEnd.compareTo(a.metersFromEnd));
    return [
      for (final place in ahead.take(_mostPlaces))
        place.found.withDistance((metersLeft - place.metersFromEnd) / 1000),
    ];
  }
}
