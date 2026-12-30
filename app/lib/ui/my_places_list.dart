import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/my_places.dart';
import '../data/places_api.dart';

/// The icon of a saved place.
IconData labelIcon(PlaceLabel label) {
  return switch (label) {
    PlaceLabel.home => Icons.home_outlined,
    PlaceLabel.work => Icons.work_outline,
    PlaceLabel.other => Icons.star_outline,
  };
}

/// Saved places and recent searches, for a tap instead of typing.
class MyPlacesList extends StatelessWidget {
  const MyPlacesList({super.key, required this.myPlaces, required this.onChosen});

  final MyPlaces myPlaces;
  final ValueChanged<FoundPlace> onChosen;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: myPlaces,
      builder: (_, _) => ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          for (final saved in myPlaces.saved)
            _row(labelIcon(saved.label), saved.title, saved.place),
          for (final place in myPlaces.recent) _row(Icons.history, place.name, place),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, FoundPlace place) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      subtitle: place.whereText.isEmpty ? null : Text(place.whereText),
      onTap: () => onChosen(place),
    );
  }
}
