import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/location_access.dart';
import '../data/models.dart';
import '../data/place_sharing.dart';
import '../data/shared_places.dart';
import '../data/sharing_api.dart';
import 'allow_always_screen.dart';
import 'person_face.dart';
import 'share_place_screen.dart';
import 'sharing_words.dart';

const _titleStyle = TextStyle(fontSize: 19, fontWeight: FontWeight.w800);
const _textStyle = TextStyle(fontSize: 17);

/// Who shares where they are with this person, and with whom they share it.
class PeopleScreen extends StatefulWidget {
  const PeopleScreen({
    super.key,
    required this.sharedPlaces,
    required this.placeSharing,
    required this.sharingApi,
    required this.locationAccess,
    required this.myLocation,
    required this.onChosen,
  });

  final SharedPlaces sharedPlaces;

  /// Null where the app can't share a place.
  final PlaceSharing? placeSharing;
  final SharingApi sharingApi;
  final LocationAccess locationAccess;

  /// Null when the app doesn't know it.
  final GeoPoint? myLocation;
  final ValueChanged<Person> onChosen;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  late final AppLifecycleListener _appListener;

  /// True until Android says otherwise, so that no warning flashes by.
  bool _isAlwaysAllowed = true;

  @override
  void initState() {
    super.initState();
    // The person can change it in Android's settings and come back.
    _appListener = AppLifecycleListener(onResume: () => unawaited(_readPermission()));
    unawaited(_readPermission());
  }

  @override
  void dispose() {
    _appListener.dispose();
    super.dispose();
  }

  Future<void> _readPermission() async {
    if (widget.placeSharing == null) return;
    final isAlwaysAllowed = await widget.locationAccess.isAlwaysAllowed();
    if (mounted) setState(() => _isAlwaysAllowed = isAlwaysAllowed);
  }

  Future<void> _share(PlaceSharing sharing) async {
    final hasShared = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SharePlaceScreen(
          sharing: sharing,
          sharingApi: widget.sharingApi,
          locationAccess: widget.locationAccess,
        ),
      ),
    );
    if (hasShared != true) return;
    await _readPermission();
    if (mounted && !_isAlwaysAllowed) await _explainAlways(sharing);
  }

  Future<void> _explainAlways(PlaceSharing sharing) async {
    final people = sharing.choice?.people;
    if (people == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AllowAlwaysScreen(people: people, locationAccess: widget.locationAccess),
      ),
    );
    await _readPermission();
  }

  Future<void> _stop(PlaceSharing sharing) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await sharing.stop();
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('People')),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.sharedPlaces, widget.placeSharing]),
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const _Heading('They share with you'),
            if (widget.sharedPlaces.places.isEmpty)
              const Text('Nobody shares where they are with you now.', style: _textStyle),
            for (final place in widget.sharedPlaces.places) _buildPerson(place),
            const SizedBox(height: 24),
            const _Heading('You share'),
            ..._buildMine(),
            const SizedBox(height: 24),
            const Text(
              'Your server keeps only the newest place, and forgets it when you stop. Nobody '
              'outside your household can see it.',
              style: TextStyle(fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPerson(SharedPlace place) {
    final trip = place.trip;
    final now = DateTime.now();
    final lines = [
      if (trip != null) '${goingText(trip)}. ${arrivalText(context, place, trip, now)}.',
      ?distanceText(place, widget.myLocation),
      seenText(place, now),
    ];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => widget.onChosen(place.person),
      leading: PersonFace(name: place.person.name),
      title: Text(place.person.name, style: _titleStyle),
      subtitle: Text(lines.join('\n'), style: const TextStyle(fontSize: 16)),
      trailing: const Icon(Icons.chevron_right),
    );
  }

  List<Widget> _buildMine() {
    final sharing = widget.placeSharing;
    if (sharing == null) {
      return const [
        Text(
          'You can share where you are with the Kevin Maps app on an Android phone.',
          style: _textStyle,
        ),
      ];
    }
    final choice = sharing.choice;
    return [
      if (choice == null)
        const Text('Nobody sees where you are.', style: _textStyle)
      else ...[
        _buildChoice(sharing, choice),
        if (!_isAlwaysAllowed) _buildWarning(sharing),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () => _share(sharing),
        style: FilledButton.styleFrom(minimumSize: const Size(96, 60)),
        child: Text(
          choice == null ? 'Share where you are' : 'Change who sees you',
          style: const TextStyle(fontSize: 19),
        ),
      ),
    ];
  }

  Widget _buildChoice(PlaceSharing sharing, SharingChoice choice) {
    final verb = choice.people.length == 1 ? 'sees' : 'see';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${namesText(choice.people)} $verb where you are', style: _titleStyle),
      subtitle: Text(untilText(context, choice.until), style: const TextStyle(fontSize: 16)),
      trailing: OutlinedButton(
        onPressed: () => _stop(sharing),
        style: OutlinedButton.styleFrom(minimumSize: const Size(84, 48)),
        child: const Text('Stop', style: TextStyle(fontSize: 17)),
      ),
    );
  }

  Widget _buildWarning(PlaceSharing sharing) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Your place only gets newer while Kevin Maps is open, because Android does not let '
          'the app see it otherwise.',
          style: _textStyle,
        ),
        TextButton(
          onPressed: () => _explainAlways(sharing),
          child: const Text('Allow it all the time', style: TextStyle(fontSize: 17)),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.words);

  final String words;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          words,
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color),
        ),
      ),
    );
  }
}
