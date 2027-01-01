import 'package:material_ui/material_ui.dart';

import '../data/trip_guide.dart';

/// The arrow for a turn.
IconData turnIcon(Turn turn) {
  final direction = turn.direction ?? '';
  switch (turn.type) {
    case 'ARRIVE':
      return Icons.place;
    case 'ROUNDABOUT' || 'ROTARY' || 'ROUNDABOUT_TURN' || 'EXIT_ROUNDABOUT' || 'EXIT_ROTARY':
      return Icons.roundabout_right;
    case 'FORK' || 'OFF_RAMP' when direction.endsWith('LEFT'):
      return Icons.fork_left;
    case 'FORK' || 'OFF_RAMP' when direction.endsWith('RIGHT'):
      return Icons.fork_right;
    case 'MERGE':
      return Icons.merge;
  }
  return directionIcon(direction);
}

/// The arrow for one of Ferrostar's directions.
IconData directionIcon(String direction) {
  return switch (direction) {
    'LEFT' => Icons.turn_left,
    'RIGHT' => Icons.turn_right,
    'SLIGHT_LEFT' => Icons.turn_slight_left,
    'SLIGHT_RIGHT' => Icons.turn_slight_right,
    'SHARP_LEFT' => Icons.turn_sharp_left,
    'SHARP_RIGHT' => Icons.turn_sharp_right,
    'U_TURN' || 'UTURN' => Icons.u_turn_left,
    _ => Icons.straight,
  };
}
