import 'road_news.dart';
import 'routes_api.dart';

/// An event on the trip, and how far before the destination it comes.
class _TripEvent {
  const _TripEvent(this.event, this.metersFromEnd);

  final RoadEvent event;

  /// Stays the same as the trip goes on.
  final double metersFromEnd;
}

/// The closures, crashes and roadwork on the route of a trip.
class TripNews {
  TripNews(TripRoute route)
    : _events = [
        for (final event in route.news.events)
          _TripEvent(event, (route.distanceKm - event.kmAhead) * 1000),
      ];

  final List<_TripEvent> _events;

  /// Returns the next event and the meters to it, or null when none is near.
  /// Leaves out snow and ice, which can be on the whole way.
  (RoadEvent, double)? next(double metersLeft, {required double withinMeters}) {
    for (final tripEvent in _events) {
      if (tripEvent.event.kind == RoadEventKind.winter) continue;
      final metersAhead = metersLeft - tripEvent.metersFromEnd;
      if (metersAhead > 0 && metersAhead <= withinMeters) return (tripEvent.event, metersAhead);
    }
    return null;
  }

  /// Returns the next closed road, however far it is, or null.
  RoadEvent? nextClosure(double metersLeft) {
    for (final tripEvent in _events) {
      final isAhead = tripEvent.metersFromEnd < metersLeft;
      if (isAhead && tripEvent.event.kind == RoadEventKind.closed) return tripEvent.event;
    }
    return null;
  }
}
