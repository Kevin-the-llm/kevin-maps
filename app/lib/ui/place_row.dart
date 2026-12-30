import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'distance_words.dart';
import 'opening_words.dart';

/// One search result: its name, what and where it is, and how far away.
class PlaceRow extends StatelessWidget {
  const PlaceRow({super.key, required this.place, this.note, this.when, required this.onTap});

  final FoundPlace place;

  /// Shows in place of the distance.
  final String? note;

  /// When the person has to be there, or null.
  final String? when;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quietStyle = TextStyle(
      fontSize: 15,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final hours = place.hours;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    place.name,
                    style: const TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w800),
                  ),
                  if (when != null) Text(when!, style: quietStyle),
                  if (place.categoryName.isNotEmpty) Text(place.categoryName, style: quietStyle),
                  if (hours != null)
                    Text(openingText(context, hours, DateTime.now()), style: quietStyle),
                  if (place.whereText.isNotEmpty) Text(place.whereText, style: quietStyle),
                ],
              ),
            ),
            Text(
              note ?? milesText(place.distanceKm),
              style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
