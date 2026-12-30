import 'package:material_ui/material_ui.dart';

import '../data/routes_api.dart';
import 'distance_words.dart';
import 'duration_words.dart';

/// One route in the list: its time, its main roads and its length.
class RouteChoice extends StatelessWidget {
  const RouteChoice({super.key, required this.route, required this.isChosen, required this.onTap});

  final TripRoute route;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      selected: isChosen,
      tileColor: colors.surfaceContainerLowest,
      selectedTileColor: colors.primaryContainer,
      selectedColor: colors.onPrimaryContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: isChosen ? colors.primary : colors.outlineVariant, width: 2),
      ),
      title: Text(
        durationText(route.duration),
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      subtitle: route.roads.isEmpty
          ? null
          : Text(route.roads, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(milesText(route.distanceKm), style: const TextStyle(fontSize: 15)),
    );
  }
}
