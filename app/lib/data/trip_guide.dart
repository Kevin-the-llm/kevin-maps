import 'models.dart';
import 'routes_api.dart';

enum TripPhase { going, arrived, stopped }

/// What the person has to do at one corner.
class Turn {
  const Turn({required this.text, this.type, this.direction});

  /// Reads a turn as TripWords.kt writes it.
  static Turn? fromMap(Map<Object?, Object?>? map) {
    if (map == null) return null;
    return Turn(
      text: map['text'] as String,
      type: map['type'] as String?,
      direction: map['direction'] as String?,
    );
  }

  /// The road or the words of a sign, like "East Grand Avenue".
  final String text;

  /// Ferrostar's name for the kind of turn, like "ROUNDABOUT".
  final String? type;

  /// Ferrostar's name for the way it goes, like "SLIGHT_LEFT".
  final String? direction;
}

/// One lane of the road before a turn.
class Lane {
  const Lane({required this.leadsToTurn, this.direction});

  /// Reads a lane as TripWords.kt writes it.
  factory Lane.fromMap(Map<Object?, Object?> map) {
    // Valhalla writes "slight left" here, and Ferrostar's turns say "SLIGHT_LEFT".
    final direction = (map['direction'] as String?)?.toUpperCase().replaceAll(' ', '_');
    return Lane(leadsToTurn: map['leadsToTurn'] as bool, direction: direction);
  }

  /// Whether somebody in this lane can go the way of the trip.
  final bool leadsToTurn;

  /// The way it goes, like "SLIGHT_LEFT".
  final String? direction;
}

/// Where the person is on their trip, about once a second.
class TripUpdate {
  const TripUpdate({
    required this.phase,
    this.position,
    this.heading,
    this.metersPerSecond,
    this.isOffRoute = false,
    this.metersToTurn = 0,
    this.metersLeft = 0,
    this.timeLeft = Duration.zero,
    this.stopsLeft = 1,
    this.turn,
    this.lanes = const [],
    this.turnAfter,
  });

  /// Reads an update as TripWords.kt writes it.
  factory TripUpdate.fromMap(Map<Object?, Object?> map) {
    final phase = TripPhase.values.byName(map['phase'] as String);
    if (phase != TripPhase.going) return TripUpdate(phase: phase);
    return TripUpdate(
      phase: phase,
      position: GeoPoint(map['latitude'] as double, map['longitude'] as double),
      heading: (map['heading'] as int?)?.toDouble(),
      metersPerSecond: map['metersPerSecond'] as double?,
      isOffRoute: map['isOffRoute'] as bool,
      metersToTurn: map['metersToTurn'] as double,
      metersLeft: map['metersLeft'] as double,
      timeLeft: Duration(seconds: (map['secondsLeft'] as double).round()),
      stopsLeft: map['stopsLeft'] as int,
      turn: Turn.fromMap(map['turn'] as Map<Object?, Object?>?),
      lanes: [
        for (final lane in map['lanes'] as List<Object?>)
          Lane.fromMap(lane as Map<Object?, Object?>),
      ],
      turnAfter: Turn.fromMap(map['turnAfter'] as Map<Object?, Object?>?),
    );
  }

  final TripPhase phase;

  /// Null when the trip isn't going on.
  final GeoPoint? position;

  /// In degrees from north, or null when they stand still.
  final double? heading;

  /// How fast they go. Null when the phone can't tell.
  final double? metersPerSecond;
  final bool isOffRoute;
  final double metersToTurn;
  final double metersLeft;
  final Duration timeLeft;

  /// The stops still to come, with the destination.
  final int stopsLeft;
  final Turn? turn;

  /// The lanes before [turn], from left to right. Empty until it is near, and
  /// where the map doesn't know them.
  final List<Lane> lanes;

  /// Only when it follows soon after [turn].
  final Turn? turnAfter;
}

/// Follows a trip on its route, and says each turn.
abstract interface class TripGuide {
  /// The first update can say "stopped", before the trip begins.
  Stream<TripUpdate> get updates;

  Future<void> start(TripRoute route);

  /// Goes on with another route, after the person left the first one.
  Future<void> replaceRoute(TripRoute route);

  /// Saves the map along [routes], for where there is no connection, in place of
  /// the map saved before. The trip works without it too.
  Future<void> saveMap(List<TripRoute> routes);
  Future<void> setMuted(bool isMuted);

  /// Ends the trip, and deletes the saved map.
  Future<void> stop();
}
