import 'package:material_ui/material_ui.dart';

import '../data/sharing_api.dart';
import '../data/trip_guide.dart';
import 'distance_words.dart';
import 'duration_words.dart';
import 'person_face.dart';
import 'sharing_words.dart';

/// The bottom of a trip: when the person arrives, what is left, who sees it, and
/// the end button.
class TripBar extends StatelessWidget {
  const TripBar({
    super.key,
    required this.update,
    required this.timeLeft,
    required this.destination,
    this.sharedWith = const [],
    required this.onShare,
    required this.onEnd,
  });

  final TripUpdate update;

  /// With the traffic of now, which the time in [update] leaves out.
  final Duration timeLeft;
  final String destination;

  /// Who sees the trip now.
  final List<Person> sharedWith;
  final VoidCallback onShare;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final hasArrived = update.phase == TripPhase.arrived;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        spacing: 10,
        children: [_buildMain(context, hasArrived), if (sharedWith.isNotEmpty) _buildSharedWith()],
      ),
    );
  }

  Widget _buildMain(BuildContext context, bool hasArrived) {
    return Row(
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
        if (!hasArrived) _buildShareButton(),
        FilledButton(
          onPressed: onEnd,
          style: FilledButton.styleFrom(minimumSize: const Size(96, 60)),
          child: Text(hasArrived ? 'Done' : 'End', style: const TextStyle(fontSize: 19)),
        ),
      ],
    );
  }

  Widget _buildShareButton() {
    const size = Size(60, 60);
    const icon = Icon(Icons.group, size: 28);
    if (sharedWith.isEmpty) {
      return IconButton.outlined(
        tooltip: 'Share this trip',
        onPressed: onShare,
        style: IconButton.styleFrom(minimumSize: size),
        icon: icon,
      );
    }
    return IconButton.filledTonal(
      tooltip: 'Change who sees this trip',
      onPressed: onShare,
      style: IconButton.styleFrom(minimumSize: size),
      icon: icon,
    );
  }

  Widget _buildSharedWith() {
    final verb = sharedWith.length == 1 ? 'sees' : 'see';
    return Row(
      spacing: 8,
      children: [
        for (final person in sharedWith) PersonFace(name: person.name, size: 28),
        Expanded(
          child: Text(
            '${namesText(sharedWith)} $verb this trip until you arrive',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  String _arrivalTime(BuildContext context) {
    final arrival = DateTime.now().add(timeLeft);
    return TimeOfDay.fromDateTime(arrival).format(context);
  }

  String _whatIsLeft() => '${durationText(timeLeft)}, ${milesText(update.metersLeft / 1000)}';
}
