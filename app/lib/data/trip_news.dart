import 'models.dart';
import 'road_news.dart';
import 'route_ahead.dart';
import 'routes_api.dart';

/// How far off the drawn route the point of an event can be.
const _nearMeters = 60.0;

/// An event on the trip, and how far before the destination it comes.
class _TripEvent {
  const _TripEvent(this.event, this.metersFromEnd);

  final RoadEvent event;

  /// Stays the same as the trip goes on.
  final double metersFromEnd;
}

/// The closures, crashes and roadwork on the route of a trip.
class TripNews {
  /// The news that came with [route].
  TripNews.ofRoute(TripRoute route)
    : _events = [
        for (final event in route.news.events)
          _TripEvent(event, (route.distanceKm - event.kmAhead) * 1000),
      ];

  /// The newer news of [fresh], a route from where the person is now. Leaves out
  /// what is not on [route], the one that they drive.
  TripNews.newer(TripRoute fresh, List<GeoPoint> route, double metersLeft)
    : _events = [
        for (final event in fresh.news.events)
          if (isAheadOnRoute(route, metersLeft, event.point, _nearMeters))
            _TripEvent(event, metersLeft - event.kmAhead * 1000),
      ];

  final List<_TripEvent> _events;

  /// Returns the next event and the meters to it, or null when none is near.
  (RoadEvent, double)? next(double metersLeft, {required double withinMeters}) {
    for (final tripEvent in _events) {
      final metersAhead = metersLeft - tripEvent.metersFromEnd;
      if (metersAhead > 0 && metersAhead <= withinMeters) return (tripEvent.event, metersAhead);
    }
    return null;
  }
}

/// Returns a closure on the rest of [route] that [fresh] goes around, or null.
RoadEvent? newClosureAhead(TripRoute fresh, List<GeoPoint> route, double metersLeft) {
  for (final closure in fresh.news.avoided) {
    if (isAheadOnRoute(route, metersLeft, closure.point, _nearMeters)) return closure;
  }
  return null;
}
