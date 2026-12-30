import 'package:material_ui/material_ui.dart';

import '../data/my_places.dart';
import '../data/places_api.dart';
import 'my_places_list.dart';

/// Where the person removes saved places and clears the recent searches.
class MyPlacesScreen extends StatelessWidget {
  const MyPlacesScreen({super.key, required this.myPlaces});

  final MyPlaces myPlaces;

  Future<void> _change(BuildContext context, Future<String?> Function() change) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await change();
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your places')),
      body: ListenableBuilder(
        listenable: myPlaces,
        builder: (context, _) => ListView(
          children: [
            if (myPlaces.saved.isEmpty)
              const ListTile(title: Text('Nothing saved yet. Choose a place and tap Save.')),
            for (final saved in myPlaces.saved) _buildSaved(context, saved),
            const Divider(),
            _buildRecent(context),
          ],
        ),
      ),
    );
  }

  Widget _buildSaved(BuildContext context, SavedPlace saved) {
    return ListTile(
      leading: Icon(labelIcon(saved.label)),
      title: Text(saved.title),
      subtitle: Text(saved.place.whereText),
      trailing: IconButton(
        tooltip: 'Remove ${saved.title}',
        onPressed: () => _change(context, () => myPlaces.remove(saved)),
        icon: const Icon(Icons.delete_outline),
      ),
    );
  }

  Widget _buildRecent(BuildContext context) {
    final count = myPlaces.recent.length;
    return ListTile(
      leading: const Icon(Icons.history),
      title: const Text('Recent searches'),
      subtitle: Text(count == 0 ? 'None' : '$count, encrypted on your server'),
      trailing: TextButton(
        onPressed: count == 0 ? null : () => _change(context, myPlaces.clearRecent),
        child: const Text('Clear'),
      ),
    );
  }
}
