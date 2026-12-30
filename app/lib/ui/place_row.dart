import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import 'distance_words.dart';

/// One search result: its name, what and where it is, and how far away.
class PlaceRow extends StatelessWidget {
  const PlaceRow({super.key, required this.place});

  final FoundPlace place;

  @override
  Widget build(BuildContext context) {
    final quietStyle = TextStyle(
      fontSize: 15,
      height: 1.4,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return MergeSemantics(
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
                  for (final line in _detailLines()) Text(line, style: quietStyle),
                ],
              ),
            ),
            Text(
              milesText(place.distanceKm),
              style: const TextStyle(fontSize: 15, height: 1.5, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  /// The lines under the name, without the parts that nobody knows.
  List<String> _detailLines() {
    final streetParts = [place.address, place.city, place.state];
    // An address already has its street as its name.
    if (place.isAddress) streetParts.removeAt(0);
    final where = streetParts.where((part) => part.isNotEmpty).join(', ');
    return [place.categoryName, where].where((line) => line.isNotEmpty).toList();
  }
}
