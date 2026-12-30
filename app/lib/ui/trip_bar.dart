import 'package:material_ui/material_ui.dart';

import '../data/trip_guide.dart';
import 'distance_words.dart';
import 'duration_words.dart';

/// The bottom of a trip: when the person arrives, what is left, and the end button.
class TripBar extends StatelessWidget {
  const TripBar({
    super.key,
    required this.update,
    required this.timeLeft,
    required this.destination,
    required this.onEnd,
  });

  final TripUpdate update;

  /// With the traffic of now, which the time in [update] leaves out.
  final Duration timeLeft;
  final String destination;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final hasArrived = update.phase == TripPhase.arrived;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        spacing: 12,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasArrived ? 'You have arrived' : _arrivalTime(context),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                Text(
                  hasArrived ? destination : _whatIsLeft(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 17),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: onEnd,
            style: FilledButton.styleFrom(minimumSize: const Size(96, 60)),
            child: Text(hasArrived ? 'Done' : 'End', style: const TextStyle(fontSize: 19)),
          ),
        ],
      ),
    );
  }

  String _arrivalTime(BuildContext context) {
    final arrival = DateTime.now().add(timeLeft);
    return TimeOfDay.fromDateTime(arrival).format(context);
  }

  String _whatIsLeft() => '${durationText(timeLeft)}, ${milesText(update.metersLeft / 1000)}';
}
