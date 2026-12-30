import 'models.dart';

/// What happens on a road, the worst first.
enum RoadEventKind {
  closed('closed'),
  notAdvised('not_advised'),
  crash('crash'),
  winter('winter'),
  lane('lane'),
  slow('slow'),
  roadwork('roadwork');

  const RoadEventKind(this.serverName);

  final String serverName;

  /// Whether the driver should better not go there.
  bool get isDangerous => this == closed || this == notAdvised;

  static RoadEventKind? byServerName(Object? name) {
    for (final kind in values) {
      if (kind.serverName == name) return kind;
    }
    return null;
  }
}

/// A closure, a crash, roadwork, slow traffic or a winter road on a route.
class RoadEvent {
  const RoadEvent({
    this.id = '',
    required this.kind,
    required this.road,
    required this.summary,
    required this.point,
    required this.kmAhead,
    this.addedTime = Duration.zero,
    this.kmLong = 0,
  });

  /// Returns null for a kind that only a newer app knows.
  static RoadEvent? fromJson(Map<String, Object?> json) {
    final kind = RoadEventKind.byServerName(json['kind']);
    if (kind == null) return null;
    return RoadEvent(
      // An older server sends none.
      id: json['id'] as String? ?? '',
      kind: kind,
      road: json['road'] as String,
      summary: json['summary'] as String,
      point: GeoPoint((json['latitude'] as num).toDouble(), (json['longitude'] as num).toDouble()),
      kmAhead: (json['km_ahead'] as num).toDouble(),
      addedTime: Duration(seconds: json['added_seconds'] as int? ?? 0),
      kmLong: (json['km_long'] as num? ?? 0).toDouble(),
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

  /// How much longer the trip takes because of it, as far as anybody knows.
  final Duration addedTime;

  /// How far a traffic jam goes on. Zero for other events and older servers.
  final double kmLong;
}

/// What the state's road news say about a route.
class RoadNews {
  const RoadNews({
    this.isKnown = false,
    this.knowsTraffic = false,
    this.events = const [],
    this.avoided = const [],
  });

  /// Reads the news for the route at [index] of the server's answer.
  factory RoadNews.fromAnswer(Map<String, Object?> answer, int index) {
    final isKnown = answer['knows_events'] == true;
    if (!isKnown) return const RoadNews();
    final eventsOfRoutes = answer['events'] as List<Object?>;
    return RoadNews(
      isKnown: true,
      knowsTraffic: answer['knows_traffic'] == true,
      events: _readEvents(eventsOfRoutes[index]),
      avoided: _readEvents(answer['avoided']),
    );
  }

  /// Reads the news for a route that somebody already drives.
  factory RoadNews.ofDrivenRoute(Map<String, Object?> answer) {
    return RoadNews(
      isKnown: answer['knows_events'] == true,
      knowsTraffic: answer['knows_traffic'] == true,
      events: _readEvents(answer['events']),
    );
  }

  static List<RoadEvent> _readEvents(Object? list) {
    return [
      for (final event in list! as List<Object?>)
        ?RoadEvent.fromJson(event as Map<String, Object?>),
    ];
  }

  /// False when nobody knows if roads are closed now.
  final bool isKnown;

  /// False when nobody knows how fast cars go now.
  final bool knowsTraffic;

  /// In the order the trip comes to them.
  final List<RoadEvent> events;

  /// The closures that the route goes around.
  final List<RoadEvent> avoided;

  /// How much longer the trip takes in the traffic of now.
  Duration get addedTime {
    var addedTime = Duration.zero;
    for (final event in events) {
      addedTime += event.addedTime;
    }
    return addedTime;
  }

  /// Whether [event] is on the route.
  bool has(RoadEvent event) => events.any((other) => other.id == event.id);
}
