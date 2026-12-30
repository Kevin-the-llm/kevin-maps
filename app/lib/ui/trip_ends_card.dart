import 'package:material_ui/material_ui.dart';

import '../data/routes_api.dart';

/// Where the trip starts and ends. A tap on an end changes it.
class TripEndsCard extends StatelessWidget {
  const TripEndsCard({
    super.key,
    required this.start,
    required this.destination,
    required this.onChangeStart,
    required this.onChangeDestination,
    required this.onSwap,
  });

  /// Null until the person chooses it.
  final TripEnd? start;
  final TripEnd? destination;
  final VoidCallback onChangeStart;
  final VoidCallback onChangeDestination;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      elevation: 3,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildEnd(Icons.trip_origin, start?.name ?? 'Choose the start', onChangeStart),
                const Divider(),
                _buildEnd(
                  Icons.place,
                  destination?.name ?? 'Choose the destination',
                  onChangeDestination,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Swap start and destination',
            onPressed: onSwap,
            icon: const Icon(Icons.swap_vert),
          ),
        ],
      ),
    );
  }

  Widget _buildEnd(IconData icon, String words, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          spacing: 12,
          children: [
            Icon(icon, size: 18),
            Expanded(
              child: Text(
                words,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
