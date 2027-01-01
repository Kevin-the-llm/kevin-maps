import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../data/routes_api.dart';

const _stopHeight = 48.0;

/// More stops than these scroll, so that the map stays in sight.
const _mostStopsShown = 3;

/// How much higher the card is with so many stops.
double stopsHeight(int stopCount) => min(stopCount, _mostStopsShown) * _stopHeight;

/// Where the trip starts, stops and ends. A tap on an end changes it.
class TripEndsCard extends StatelessWidget {
  const TripEndsCard({
    super.key,
    required this.start,
    required this.destination,
    required this.onChangeStart,
    required this.onChangeDestination,
    required this.onSwap,
    required this.stops,
    required this.onRemoveStop,
    required this.onMoveStop,
  });

  /// Null until the person chooses it.
  final TripEnd? start;
  final TripEnd? destination;
  final VoidCallback onChangeStart;
  final VoidCallback onChangeDestination;
  final VoidCallback onSwap;

  /// In the order of the trip.
  final List<AddedStop> stops;
  final ValueChanged<int> onRemoveStop;
  final void Function(int from, int to) onMoveStop;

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
                if (stops.isNotEmpty) ...[
                  // On a sideways phone there is room for fewer.
                  Flexible(child: _buildStops()),
                  const Divider(),
                ],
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

  Widget _buildStops() {
    return SizedBox(
      height: stopsHeight(stops.length),
      child: ReorderableListView.builder(
        padding: EdgeInsets.zero,
        buildDefaultDragHandles: false,
        itemCount: stops.length,
        onReorderItem: onMoveStop,
        itemBuilder: (_, index) => _buildStop(index),
      ),
    );
  }

  Widget _buildStop(int index) {
    final stop = stops[index];
    return SizedBox(
      key: ObjectKey(stop),
      height: _stopHeight,
      child: Row(
        children: [
          Text('${index + 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(width: 20),
          Expanded(child: _buildName(stop.name)),
          if (stops.length > 1)
            ReorderableDragStartListener(
              index: index,
              child: const Padding(
                padding: EdgeInsets.all(8),
                child: Icon(Icons.drag_handle, semanticLabel: 'Move the stop'),
              ),
            ),
          IconButton(
            tooltip: 'Remove the stop',
            onPressed: () => onRemoveStop(index),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }

  Widget _buildName(String name) {
    return Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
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
            Expanded(child: _buildName(words)),
          ],
        ),
      ),
    );
  }
}
