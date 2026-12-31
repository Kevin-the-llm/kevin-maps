import 'package:material_ui/material_ui.dart';

import '../data/sharing_api.dart';
import 'person_face.dart';
import 'sharing_words.dart';

/// Tells below the map who is on the way. A tap follows them.
class SharedTripCard extends StatelessWidget {
  const SharedTripCard({super.key, required this.trips, required this.onChosen});

  final List<SharedTrip> trips;
  final ValueChanged<Person> onChosen;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (final trip in trips) _buildTrip(context, trip, now)],
        ),
      ),
    );
  }

  Widget _buildTrip(BuildContext context, SharedTrip trip, DateTime now) {
    return ListTile(
      minTileHeight: 72,
      onTap: () => onChosen(trip.person),
      leading: PersonFace(name: trip.person.name),
      title: Text(
        arrivalText(context, trip, now),
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      subtitle: Text(goingText(trip), style: const TextStyle(fontSize: 16)),
      trailing: const Icon(Icons.chevron_right),
    );
  }
}
