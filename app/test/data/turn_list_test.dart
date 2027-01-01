import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/turn_list.dart';

import 'route_from_here_test.dart' show readShortRoute;

void main() {
  test('lists the turns of a real route, with the way after each', () {
    final turns = turnsOf(readShortRoute());
    expect([for (final routeTurn in turns) routeTurn.turn.type], ['DEPART', 'TURN', 'ARRIVE']);
    expect(turns[1].turn.text, 'Turn left onto East 4th Street.');
    expect(turns[1].turn.direction, 'LEFT');
    expect(turns[1].metersAfter, 56.772);
    expect(turns.first.metersFromEnd, closeTo(567.9, 0.1));
    expect(turns.last.metersFromEnd, 0);
  });

  test('names the turns as the phone does', () {
    Map<String, Object?> step(String type, String modifier) => {
      'distance': 10,
      'maneuver': {'type': type, 'modifier': modifier, 'instruction': 'Go.'},
    };
    final route = TripRoute(
      duration: Duration.zero,
      distanceKm: 0,
      roads: '',
      points: const [],
      json: {
        'legs': [
          {
            'steps': [step('off ramp', 'slight right'), step('continue', 'uturn')],
          },
        ],
      },
    );
    final turns = turnsOf(route);
    expect((turns[0].turn.type, turns[0].turn.direction), ('OFF_RAMP', 'SLIGHT_RIGHT'));
    expect(turns[1].turn.direction, 'U_TURN');
  });
}
