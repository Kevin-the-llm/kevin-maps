import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/kevin_api.dart';
import '../data/maps_server.dart';
import '../data/models.dart';
import 'opening_words.dart';

/// Looks up the hours of a place that has none on the map, after a tap. The web
/// then learns that somebody asked about this business, and nothing else.
class HoursLookup extends StatefulWidget {
  const HoursLookup({super.key, required this.place, required this.kevinApi, required this.style});

  final FoundPlace place;
  final KevinApi kevinApi;
  final TextStyle style;

  @override
  State<HoursLookup> createState() => _HoursLookupState();
}

class _HoursLookupState extends State<HoursLookup> {
  bool _isWaiting = false;

  /// Null until there is an answer.
  WebHours? _found;
  String? _problem;

  Future<void> _lookUp() async {
    setState(() {
      _isWaiting = true;
      _problem = null;
    });
    WebHours? found;
    String? problem;
    try {
      found = await widget.kevinApi.findHours(widget.place);
      if (found == null) problem = 'I found no hours that I can trust.';
    } on SignInAgain {
      // The sign-in screen comes by itself.
      return;
    } on ServerRefused {
      problem = "I can't look up the hours right now.";
    } on NotHome {
      problem = "Can't reach home right now.";
    }
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _found = found;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) {
    final found = _found;
    if (found != null) {
      final status = openingText(context, found.hours, DateTime.now());
      return _words('$status, says ${found.website}. Check before you go.');
    }
    if (_isWaiting) return _words('Looking up the hours…');
    final problem = _problem;
    if (problem != null) return _words(problem);
    return TextButton.icon(
      onPressed: _lookUp,
      icon: const Icon(Icons.schedule),
      label: const Text('Look up the hours'),
    );
  }

  Widget _words(String words) =>
      Semantics(liveRegion: true, child: Text(words, style: widget.style));
}
