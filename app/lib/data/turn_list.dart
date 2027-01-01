import 'routes_api.dart';
import 'trip_guide.dart';

/// One line in the list of all turns of a route.
class RouteTurn {
  const RouteTurn({required this.turn, required this.metersAfter, required this.metersFromEnd});

  /// Its text is the whole sentence, like "Turn left onto East 4th Street."
  final Turn turn;

  /// How far the trip goes on until the next turn. Zero at a stop.
  final double metersAfter;

  /// How far before the destination the turn is.
  final double metersFromEnd;
}

/// Lists the turns of [route], in the order of the trip. Empty in the demo.
List<RouteTurn> turnsOf(TripRoute route) {
  final turns = <RouteTurn>[];
  var metersFromEnd = 0.0;
  // From the end back, because a trip only knows how much is left.
  for (final step in route.steps.reversed) {
    final meters = (step['distance'] as num).toDouble();
    metersFromEnd += meters;
    final turn = _readTurn(step['maneuver'] as Map<String, Object?>);
    turns.add(RouteTurn(turn: turn, metersAfter: meters, metersFromEnd: metersFromEnd));
  }
  return turns.reversed.toList();
}

Turn _readTurn(Map<String, Object?> maneuver) {
  return Turn(
    text: maneuver['instruction'] as String? ?? '',
    type: _ferrostarName(maneuver['type']),
    direction: _ferrostarName(maneuver['modifier']),
  );
}

/// The server writes "slight left" and "uturn", and the phone's guide
/// "SLIGHT_LEFT" and "U_TURN".
String? _ferrostarName(Object? name) {
  if (name is! String) return null;
  if (name == 'uturn') return 'U_TURN';
  return name.toUpperCase().replaceAll(' ', '_');
}
