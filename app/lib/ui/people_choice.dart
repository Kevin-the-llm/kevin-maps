import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/maps_server.dart';
import '../data/sharing_api.dart';
import 'person_face.dart';

const _textStyle = TextStyle(fontSize: 17);

/// Loads the others in the household, and lets the person choose some of them.
class PeopleChoice extends StatefulWidget {
  const PeopleChoice({
    super.key,
    required this.findPeople,
    required this.chosenBefore,
    required this.onChanged,
  });

  final Future<List<Person>> Function() findPeople;

  /// Who is chosen at first.
  final List<Person> chosenBefore;

  /// Gets everybody who is chosen now, also once the people are loaded.
  final ValueChanged<List<Person>> onChanged;

  @override
  State<PeopleChoice> createState() => _PeopleChoiceState();
}

class _PeopleChoiceState extends State<PeopleChoice> {
  /// Null until the server answers.
  List<Person>? _people;
  late final Set<String> _chosenIds = {for (final person in widget.chosenBefore) person.id};
  String? _problem;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    List<Person>? people;
    String? problem;
    try {
      people = await widget.findPeople();
    } on NotHome {
      problem = "Can't reach home right now.";
    } on SignInAgain {
      problem = "Your login ended, so Kevin Maps can't share. Sign in again.";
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
    _tellChosen();
  }

  void _choose(Person person, bool isChosen) {
    setState(() => isChosen ? _chosenIds.add(person.id) : _chosenIds.remove(person.id));
    _tellChosen();
  }

  void _tellChosen() {
    widget.onChanged([
      for (final person in _people ?? const <Person>[])
        if (_chosenIds.contains(person.id)) person,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final problem = _problem;
    if (problem != null) return Text(problem, style: _textStyle);
    final people = _people;
    if (people == null) return const Center(child: CircularProgressIndicator());
    if (people.isEmpty) {
      return const Text(
        'Nobody else in your household has opened Kevin Maps yet.',
        style: _textStyle,
      );
    }
    return Column(children: [for (final person in people) _buildPerson(person)]);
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
}
