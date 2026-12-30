import 'package:material_ui/material_ui.dart';

import '../data/kevin_api.dart';
import '../data/models.dart';
import 'hours_lookup.dart';
import 'opening_words.dart';
import 'place_buttons.dart';

/// What the app knows about the chosen place, below the map.
class PlaceCard extends StatelessWidget {
  const PlaceCard({
    super.key,
    required this.place,
    required this.kevinApi,
    required this.onDirections,
    required this.onSave,
    required this.onClose,
  });

  final FoundPlace place;
  final KevinApi kevinApi;
  final VoidCallback onDirections;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final quietStyle = TextStyle(fontSize: 15, height: 1.4, color: colors.onSurfaceVariant);
    final hours = place.hours;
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
                    if (hours != null)
                      Text(openingText(context, hours, DateTime.now()), style: quietStyle),
                    if (place.whereText.isNotEmpty) Text(place.whereText, style: quietStyle),
                    if (hours == null && !place.isAddress)
                      HoursLookup(
                        // Another place starts without the last one's answer.
                        key: ObjectKey(place),
                        place: place,
                        kevinApi: kevinApi,
                        style: quietStyle,
                      ),
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: onDirections,
                      icon: const Icon(Icons.directions),
                      label: const Text('Directions'),
                    ),
                    const SizedBox(height: 8),
                    PlaceButtons(place: place, onSave: onSave),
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
