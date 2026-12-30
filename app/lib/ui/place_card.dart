import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'place_buttons.dart';

/// What the app knows about the chosen place, below the map.
class PlaceCard extends StatelessWidget {
  const PlaceCard({super.key, required this.place, required this.onClose});

  final FoundPlace place;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final quietStyle = TextStyle(fontSize: 15, height: 1.4, color: colors.onSurfaceVariant);
    return Material(
      color: colors.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                    if (place.categoryName.isNotEmpty) Text(place.categoryName, style: quietStyle),
                    if (place.whereText.isNotEmpty) Text(place.whereText, style: quietStyle),
                    const SizedBox(height: 14),
                    PlaceButtons(place: place),
                  ],
                ),
              ),
              IconButton(tooltip: 'Close', onPressed: onClose, icon: const Icon(Icons.close)),
            ],
          ),
        ),
      ),
    );
  }
}
