import 'package:material_ui/material_ui.dart';

import '../data/routes_api.dart';
import 'duration_words.dart';

/// The routes of one way to travel, or why there are none.
class ModeRoutes {
  const ModeRoutes({this.routes = const [], this.problem});

  final List<TripRoute> routes;
  final String? problem;
}

/// Drive, walk or cycle, each with the time of its best route.
class TravelModePicker extends StatelessWidget {
  const TravelModePicker({
    super.key,
    required this.answers,
    required this.chosen,
    required this.onChoose,
  });

  final Map<TravelMode, ModeRoutes> answers;
  final TravelMode chosen;
  final ValueChanged<TravelMode> onChoose;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SegmentedButton<TravelMode>(
        showSelectedIcon: false,
        segments: [
          for (final mode in TravelMode.values)
            ButtonSegment(
              value: mode,
              icon: Icon(_iconOf(mode)),
              label: Text(_timeOf(mode)),
              tooltip: _nameOf(mode),
            ),
        ],
        selected: {chosen},
        onSelectionChanged: (modes) => onChoose(modes.first),
      ),
    );
  }

  String _timeOf(TravelMode mode) {
    final answer = answers[mode];
    if (answer == null) return '…';
    if (answer.routes.isEmpty) return '–';
    return durationText(answer.routes.first.durationNow);
  }

  IconData _iconOf(TravelMode mode) {
    return switch (mode) {
      TravelMode.drive => Icons.directions_car,
      TravelMode.walk => Icons.directions_walk,
      TravelMode.cycle => Icons.directions_bike,
    };
  }

  String _nameOf(TravelMode mode) {
    return switch (mode) {
      TravelMode.drive => 'Drive',
      TravelMode.walk => 'Walk',
      TravelMode.cycle => 'Cycle',
    };
  }
}
