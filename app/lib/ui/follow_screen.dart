import 'package:material_ui/material_ui.dart';

import '../data/shared_places.dart';
import '../data/sharing_api.dart';
import 'map_view.dart';
import 'person_face.dart';
import 'sharing_words.dart';

/// How much of the map's top the back button covers.
const _coveredTop = 80.0;

/// Shows the streets around somebody who is not on a trip.
const _placeZoom = 15.0;

/// Follows one person who shares where they are.
class FollowScreen extends StatefulWidget {
  const FollowScreen({
    super.key,
    required this.sharedPlaces,
    required this.person,
    required this.serverAddress,
    required this.showsMyLocation,
    required this.buildMap,
  });

  final SharedPlaces sharedPlaces;
  final Person person;
  final String? serverAddress;
  final bool showsMyLocation;
  final BuildMap buildMap;

  @override
  State<FollowScreen> createState() => _FollowScreenState();
}

class _FollowScreenState extends State<FollowScreen> {
  /// Where they were last, which stays on the screen when the sharing ends.
  late SharedPlace _place;
  late List<PersonOnMap> _people;
  late MapMove _move;
  bool _hasEnded = false;

  /// False after the person moved the map by hand.
  bool _followsPerson = true;

  @override
  void initState() {
    super.initState();
    _show(widget.sharedPlaces.placeOf(widget.person)!);
    widget.sharedPlaces.addListener(_placesChanged);
  }

  @override
  void dispose() {
    widget.sharedPlaces.removeListener(_placesChanged);
    super.dispose();
  }

  void _placesChanged() {
    final place = widget.sharedPlaces.placeOf(widget.person);
    setState(() {
      _hasEnded = place == null;
      if (place == null) {
        _people = const [];
      } else {
        _show(place);
      }
    });
  }

  void _show(SharedPlace place) {
    _place = place;
    final position = place.position;
    _people = [PersonOnMap(name: place.person.name, point: position)];
    if (!_followsPerson) return;
    final trip = place.trip;
    _move = trip == null
        ? MoveToPoint(position, _placeZoom)
        : MoveToFit([position, trip.destination.point], coveredTop: _coveredTop);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _buildMap()),
                const SafeArea(
                  child: Padding(padding: EdgeInsets.all(12), child: _MapBackButton()),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(padding: const EdgeInsets.all(20), child: _buildWords()),
          ),
        ],
      ),
    );
  }

  Widget _buildMap() {
    return Listener(
      onPointerDown: (_) => _followsPerson = false,
      child: widget.buildMap(
        serverAddress: widget.serverAddress,
        pin: _place.trip?.destination.point,
        move: _move,
        people: _people,
        showsMyLocation: widget.showsMyLocation,
        onCenterChanged: (_) {},
        onMyLocation: (_) {},
      ),
    );
  }

  Widget _buildWords() {
    final name = widget.person.name;
    final (title, lines) = _hasEnded
        ? ('$name stopped sharing', const ['Nothing more shows here.'])
        : _describe();
    return Row(
      spacing: 14,
      children: [
        PersonFace(name: name, size: 56),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              for (final line in lines) Text(line, style: const TextStyle(fontSize: 17)),
            ],
          ),
        ),
      ],
    );
  }

  /// Returns the title and the lines below it.
  (String, List<String>) _describe() {
    final now = DateTime.now();
    final trip = _place.trip;
    final seen = seenText(_place, now);
    if (trip == null) return (widget.person.name, [seen]);
    return (
      arrivalText(context, _place, trip, now),
      [goingText(trip), '${whatIsLeftText(trip)}. $seen.'],
    );
  }
}

class _MapBackButton extends StatelessWidget {
  const _MapBackButton();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FloatingActionButton(
      heroTag: 'back',
      tooltip: 'Back to the map',
      backgroundColor: colors.surfaceContainerLowest,
      foregroundColor: colors.onSurface,
      onPressed: () => Navigator.of(context).pop(),
      child: const Icon(Icons.arrow_back),
    );
  }
}
