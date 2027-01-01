import 'package:material_ui/material_ui.dart';

import '../data/parked_car.dart';
import 'trip_time_words.dart';

/// Says below the map that the car is parked, and finds the way back to it.
class ParkedCarCard extends StatelessWidget {
  const ParkedCarCard({
    super.key,
    required this.spot,
    required this.onWalkThere,
    required this.onForget,
  });

  final ParkingSpot spot;
  final VoidCallback onWalkThere;
  final VoidCallback onForget;

  @override
  Widget build(BuildContext context) {
    final time = shortTimeText(context, spot.parkedAt, DateTime.now());
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: ListTile(
          minTileHeight: 64,
          leading: const Icon(Icons.local_parking),
          title: const Text('Your car', style: TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('Parked since $time'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(onPressed: onWalkThere, child: const Text('Walk there')),
              IconButton(
                tooltip: 'Forget where the car is',
                onPressed: onForget,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
