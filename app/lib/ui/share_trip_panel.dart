import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/sharing_api.dart';
import '../data/trip_sharing.dart';
import 'person_face.dart';
import 'sharing_words.dart';

const _textStyle = TextStyle(fontSize: 17);

/// Chooses who sees the trip.
class ShareTripPanel extends StatefulWidget {
  const ShareTripPanel({
    super.key,
    required this.sharing,
    required this.destination,
    required this.onClose,
  });

  final TripSharing sharing;
  final String destination;
  final VoidCallback onClose;

  @override
  State<ShareTripPanel> createState() => _ShareTripPanelState();
}

class _ShareTripPanelState extends State<ShareTripPanel> {
  /// Null until the server answers.
  List<Person>? _people;
  late final Set<String> _chosenIds = {for (final person in widget.sharing.people) person.id};
  String? _problem;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPeople());
  }

  Future<void> _loadPeople() async {
    List<Person>? people;
    String? problem;
    try {
      people = await widget.sharing.findPeople();
    } on NotHome {
      problem = "Can't reach home right now.";
    } on SignInAgain {
      problem = "Your login ended, so Kevin Maps can't share until the trip ends.";
    } on ServerRefused catch (refusal) {
      problem = refusal.message;
    }
    if (!mounted) return;
    setState(() {
      _people = people;
      _problem = problem;
      // With one other person there is nothing to choose.
      if (people?.length == 1) _chosenIds.add(people!.single.id);
    });
  }

  List<Person> get _chosen => [
    for (final person in _people ?? const <Person>[])
      if (_chosenIds.contains(person.id)) person,
  ];

  void _choose(Person person, bool isChosen) {
    setState(() => isChosen ? _chosenIds.add(person.id) : _chosenIds.remove(person.id));
  }

  Future<void> _send(Future<String?> Function() send) async {
    setState(() {
      _isSending = true;
      _problem = null;
    });
    final problem = await send();
    if (!mounted) return;
    if (problem == null) {
      widget.onClose();
      return;
    }
    setState(() {
      _isSending = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final people = _people;
    final problem = _problem;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          _buildTitle(),
          if (people == null && problem == null) const Center(child: CircularProgressIndicator()),
          if (people != null) ..._buildChoice(people),
          if (problem != null) Text(problem, style: _textStyle),
        ],
      ),
    );
  }

  Widget _buildTitle() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Share this trip',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          tooltip: 'Close',
          iconSize: 30,
          onPressed: widget.onClose,
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  List<Widget> _buildChoice(List<Person> people) {
    if (people.isEmpty) {
      return const [
        Text('Nobody else in your household has opened Kevin Maps yet.', style: _textStyle),
      ];
    }
    return [
      for (final person in people) _buildPerson(person),
      Text(
        'They see where you are, that you are going to ${widget.destination}, and when you '
        'arrive. It stops by itself when the trip ends.',
        style: _textStyle,
      ),
      ..._buildButtons(),
    ];
  }

  Widget _buildPerson(Person person) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: _chosenIds.contains(person.id),
      onChanged: (isChosen) => _choose(person, isChosen ?? false),
      secondary: PersonFace(name: person.name),
      title: Text(person.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
    );
  }

  List<Widget> _buildButtons() {
    final chosen = _chosen;
    const size = Size(96, 60);
    return [
      FilledButton(
        onPressed: chosen.isEmpty || _isSending
            ? null
            : () => _send(() => widget.sharing.shareWith(chosen)),
        style: FilledButton.styleFrom(minimumSize: size),
        child: Text(
          chosen.isEmpty ? 'Choose who sees it' : 'Share with ${namesText(chosen)}',
          style: const TextStyle(fontSize: 19),
        ),
      ),
      if (widget.sharing.people.isNotEmpty)
        OutlinedButton(
          onPressed: _isSending ? null : () => _send(widget.sharing.stop),
          style: OutlinedButton.styleFrom(minimumSize: size),
          child: const Text('Stop sharing', style: TextStyle(fontSize: 19)),
        ),
    ];
  }
}
