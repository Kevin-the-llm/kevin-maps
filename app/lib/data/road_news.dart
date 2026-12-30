import 'models.dart';

/// What happens on a road. The names are the ones that the server sends.
enum RoadEventKind { closed, crash, lane, roadwork }

/// A closure, a crash or roadwork on a route.
class RoadEvent {
  const RoadEvent({
    this.id = '',
    required this.kind,
    required this.road,
    required this.summary,
    required this.point,
    required this.kmAhead,
  });

  /// Returns null for a kind that only a newer app knows.
  static RoadEvent? fromJson(Map<String, Object?> json) {
    final kind = RoadEventKind.values.asNameMap()[json['kind']];
    if (kind == null) return null;
    return RoadEvent(
      // An older server sends none.
      id: json['id'] as String? ?? '',
      kind: kind,
      road: json['road'] as String,
      summary: json['summary'] as String,
      point: GeoPoint((json['latitude'] as num).toDouble(), (json['longitude'] as num).toDouble()),
      kmAhead: (json['km_ahead'] as num).toDouble(),
    );
  }

  final String id;
  final RoadEventKind kind;

  /// As the state writes it, like "US 63".
  final String road;

  /// What happens, like "Closed due to road construction".
  final String summary;
  final GeoPoint point;
  final double kmAhead;
}

/// What the state's road news say about a route.
class RoadNews {
  const RoadNews({this.isKnown = false, this.events = const [], this.avoided = const []});

  /// Reads the news for the route at [index] of the server's answer.
  factory RoadNews.fromAnswer(Map<String, Object?> answer, int index) {
    final isKnown = answer['knows_events'] == true;
    if (!isKnown) return const RoadNews();
    final eventsOfRoutes = answer['events'] as List<Object?>;
    return RoadNews(
      isKnown: true,
      events: _readEvents(eventsOfRoutes[index]),
      avoided: _readEvents(answer['avoided']),
    );
  }

  /// Reads the news for a route that somebody already drives.
  factory RoadNews.ofDrivenRoute(Map<String, Object?> answer) {
    return RoadNews(isKnown: answer['knows_events'] == true, events: _readEvents(answer['events']));
  }

  static List<RoadEvent> _readEvents(Object? list) {
    return [
      for (final event in list! as List<Object?>)
        ?RoadEvent.fromJson(event as Map<String, Object?>),
    ];
  }

  /// False when nobody knows if roads are closed now.
  final bool isKnown;

  /// In the order the trip comes to them.
  final List<RoadEvent> events;

  /// The closures that the route goes around.
  final List<RoadEvent> avoided;

  /// Whether [event] is on the route.
  bool has(RoadEvent event) => events.any((other) => other.id == event.id);
}
