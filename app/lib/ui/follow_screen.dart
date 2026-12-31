import 'package:material_ui/material_ui.dart';

import '../data/shared_trips.dart';
import '../data/sharing_api.dart';
import 'map_view.dart';
import 'person_face.dart';
import 'sharing_words.dart';

/// How much of the map's top the back button covers.
const _coveredTop = 80.0;

/// Follows one person on the trip that they share.
class FollowScreen extends StatefulWidget {
  const FollowScreen({
    super.key,
    required this.sharedTrips,
    required this.person,
    required this.serverAddress,
    required this.showsMyLocation,
    required this.buildMap,
  });

  final SharedTrips sharedTrips;
  final Person person;
  final String? serverAddress;
  final bool showsMyLocation;
  final BuildMap buildMap;

  @override
  State<FollowScreen> createState() => _FollowScreenState();
}

class _FollowScreenState extends State<FollowScreen> {
  /// The trip as it was last, which stays on the screen when it ends.
  late SharedTrip _trip;
  late List<PersonOnMap> _people;
  late MapMove _move;
  bool _hasEnded = false;

  /// False after the person moved the map by hand.
  bool _followsTrip = true;

  @override
  void initState() {
    super.initState();
    _show(widget.sharedTrips.tripOf(widget.person)!);
    widget.sharedTrips.addListener(_tripsChanged);
  }

  @override
  void dispose() {
    widget.sharedTrips.removeListener(_tripsChanged);
    super.dispose();
  }

  void _tripsChanged() {
    final trip = widget.sharedTrips.tripOf(widget.person);
    setState(() {
      _hasEnded = trip == null;
      if (trip == null) {
        _people = const [];
      } else {
        _show(trip);
      }
    });
  }

  void _show(SharedTrip trip) {
    _trip = trip;
    final position = trip.report.position;
    _people = [PersonOnMap(name: trip.person.name, point: position)];
    if (_followsTrip) {
      _move = MoveToFit([position, trip.report.destination.point], coveredTop: _coveredTop);
    }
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
      onPointerDown: (_) => _followsTrip = false,
      child: widget.buildMap(
        serverAddress: widget.serverAddress,
        pin: _trip.report.destination.point,
        move: _move,
        people: _people,
        showsMyLocation: widget.showsMyLocation,
        onCenterChanged: (_) {},
        onMyLocation: (_) {},
      ),
    );
  }

  Widget _buildWords() {
    final now = DateTime.now();
    final name = widget.person.name;
    return Row(
      spacing: 14,
      children: [
        PersonFace(name: name, size: 56),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _hasEnded ? '$name stopped sharing' : arrivalText(context, _trip, now),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              if (_hasEnded)
                const Text('The trip may be over.', style: TextStyle(fontSize: 17))
              else ...[
                Text(goingText(_trip), style: const TextStyle(fontSize: 17)),
                Text(
                  '${whatIsLeftText(_trip)}. ${seenText(_trip, now)}.',
                  style: const TextStyle(fontSize: 15),
                ),
              ],
            ],
          ),
        ),
      ],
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
