import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/search_api.dart';
import 'map_view.dart';
import 'place_card.dart';
import 'search_screen.dart';

/// Makes the map. Tests give their own, because the real one needs a phone or a
/// browser to draw in.
typedef BuildMap = Widget Function(FoundPlace? place, ValueChanged<GeoPoint> onCenterChanged);

/// The first screen: the map, the search box over it, and the chosen place.
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.api,
    required this.serverAddress,
    required this.onSignOut,
    this.buildMap,
  });

  final SearchApi api;

  /// Where the map comes from. Null in the demo.
  final String? serverAddress;
  final void Function(BuildContext context) onSignOut;

  /// Null for the real map.
  final BuildMap? buildMap;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GeoPoint _center = downtownDesMoines;
  FoundPlace? _place;

  Future<void> _openSearch() async {
    final place = await Navigator.of(context).push<FoundPlace>(
      MaterialPageRoute(
        builder: (_) => SearchScreen(api: widget.api, center: _center),
      ),
    );
    if (place != null && mounted) setState(() => _place = place);
  }

  Widget _buildMap() {
    final buildMap = widget.buildMap;
    void rememberCenter(GeoPoint center) => _center = center;
    if (buildMap != null) return buildMap(_place, rememberCenter);
    return MapView(
      serverAddress: widget.serverAddress,
      place: _place,
      onCenterChanged: rememberCenter,
    );
  }

  @override
  Widget build(BuildContext context) {
    final place = _place;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _buildMap()),
                if (widget.serverAddress == null) const _DemoNote(),
                SafeArea(
                  child: Padding(padding: const EdgeInsets.all(16), child: _buildSearchBar()),
                ),
              ],
            ),
          ),
          if (place != null) PlaceCard(place: place, onClose: () => setState(() => _place = null)),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Material(
          color: colors.surfaceContainerLowest,
          elevation: 3,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(child: _buildSearchButton(colors)),
              _buildMenu(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchButton(ColorScheme colors) {
    return InkWell(
      onTap: _openSearch,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          spacing: 12,
          children: [
            Icon(Icons.search, color: colors.onSurfaceVariant),
            Expanded(
              child: Text(
                'Search places and addresses',
                style: TextStyle(fontSize: 17, color: colors.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenu() {
    return PopupMenuButton<void>(
      tooltip: 'Menu',
      itemBuilder: (_) => [
        PopupMenuItem(onTap: () => widget.onSignOut(context), child: const Text('Sign out')),
      ],
    );
  }
}

/// Says why the demo's map is empty.
class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) {
    return const Align(
      alignment: Alignment(0, 0.6),
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'The demo has no streets. They come from your own server.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
