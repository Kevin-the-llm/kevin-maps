import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/models.dart';
import 'distance_words.dart';
import 'duration_words.dart';
import 'quick_searches.dart';

/// Asks the server for places along the route.
typedef SearchAlongRoute = Future<List<PlaceAhead>> Function(String text);

/// Finds a stop on the way: a few big buttons and a text field, and then up to
/// three places.
class AlongRoutePanel extends StatefulWidget {
  const AlongRoutePanel({
    super.key,
    required this.search,
    this.firstSearch,
    required this.onFound,
    required this.onChosen,
    required this.onClose,
  });

  final SearchAlongRoute search;

  /// Searched at once, because the driver already said it. Or null.
  final String? firstSearch;

  /// Told what a search found, so that the map can show it.
  final ValueChanged<List<PlaceAhead>> onFound;
  final ValueChanged<PlaceAhead> onChosen;
  final VoidCallback onClose;

  @override
  State<AlongRoutePanel> createState() => _AlongRoutePanelState();
}

class _AlongRoutePanelState extends State<AlongRoutePanel> {
  bool _isSearching = false;

  /// Null until the first answer.
  List<PlaceAhead>? _places;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final firstSearch = widget.firstSearch;
    if (firstSearch != null) unawaited(_search(firstSearch));
  }

  Future<void> _search(String typedText) async {
    final text = typedText.trim();
    if (text.isEmpty || _isSearching) return;
    setState(() {
      _isSearching = true;
      _problem = null;
    });
    List<PlaceAhead>? places;
    String? problem;
    try {
      places = await widget.search(text);
    } on NotHome {
      problem = "No connection, so Kevin Maps can't search now.";
    } on SignInAgain {
      problem = "Your login ended, so Kevin Maps can't search until the trip ends.";
    } on ServerRefused catch (refusal) {
      problem = refusal.message;
    }
    if (!mounted) return;
    setState(() {
      _isSearching = false;
      _places = places;
      _problem = problem;
    });
    if (places != null) widget.onFound(places);
  }

  @override
  Widget build(BuildContext context) {
    final places = _places ?? const [];
    final problem = _problem;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _buildTitle(),
          if (problem != null) Text(problem, style: const TextStyle(fontSize: 17)),
          if (_places != null && places.isEmpty)
            const Text('Nothing found near your route.', style: TextStyle(fontSize: 17)),
          if (_isSearching)
            const Center(child: CircularProgressIndicator())
          else if (places.isNotEmpty)
            _buildPlaces(places)
          else
            QuickSearches(onSearch: _search),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    final hasPlaces = _places?.isNotEmpty ?? false;
    return Row(
      children: [
        Expanded(
          child: Text(
            hasPlaces ? 'Tap one to add the stop' : 'Search along the route',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          tooltip: 'Close the search',
          iconSize: 30,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  Widget _buildPlaces(List<PlaceAhead> places) {
    return Column(
      children: [
        for (final (index, found) in places.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 68,
            onTap: () => widget.onChosen(found),
            leading: CircleAvatar(child: Text('${index + 1}')),
            title: Text(
              found.place.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '${milesText(found.place.distanceKm)} ahead',
              style: const TextStyle(fontSize: 16),
            ),
            trailing: Text(
              addedTimeText(found.addedTime),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
      ],
    );
  }
}
