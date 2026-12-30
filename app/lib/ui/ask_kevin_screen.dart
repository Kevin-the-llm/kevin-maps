import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin.dart';
import '../data/maps_server.dart';
import '../data/models.dart';
import 'close_for_sign_in.dart';
import 'duration_words.dart';
import 'kevin_mark.dart';
import 'place_row.dart';

/// The longest sentence that the server takes.
const _maxSentenceLength = 500;

/// Sentences to start with, for somebody who doesn't know what Kevin can do.
const _examples = ['Take me home', 'Coffee on the way to work', 'Find a park'];

/// One sentence to Kevin, and what the app found for it. Closes with the
/// [KevinResult] that the person chose.
class AskKevinScreen extends StatefulWidget {
  const AskKevinScreen({super.key, required this.askKevin});

  final AskKevin askKevin;

  @override
  State<AskKevinScreen> createState() => _AskKevinScreenState();
}

/// The place that the person tapped, and where the trip goes.
class KevinResult {
  const KevinResult({required this.choice, required this.destination});

  final KevinChoice choice;
  final FoundPlace destination;
}

class _AskKevinScreenState extends State<AskKevinScreen> {
  final _textController = TextEditingController();
  bool _isWaiting = false;
  KevinAnswer? _answer;
  String? _problem;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final sentence = _textController.text.trim();
    if (sentence.isEmpty || _isWaiting) return;
    setState(() {
      _isWaiting = true;
      _answer = null;
      _problem = null;
    });
    KevinAnswer? answer;
    String? problem;
    try {
      answer = await widget.askKevin.ask(sentence);
    } on SignInAgain {
      if (mounted) closeForSignIn(context);
      return;
    } on ServerRefused catch (refusal) {
      problem = refusal.message;
    } on NotHome {
      problem = "Can't reach home right now.";
    }
    if (!mounted) return;
    setState(() {
      _isWaiting = false;
      _answer = answer;
      _problem = problem;
    });
  }

  void _askExample(String example) {
    _textController.text = example;
    _ask();
  }

  void _choose(KevinChoice choice) {
    final destination = _answer?.destination ?? choice.place;
    Navigator.of(context).pop(KevinResult(choice: choice, destination: destination));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ask Kevin')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    children: _buildAnswer(),
                  ),
                ),
                Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 16), child: _buildField()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAnswer() {
    final answer = _answer;
    if (_isWaiting) return [_buildWords('One moment.'), const LinearProgressIndicator()];
    if (answer == null) return [_buildWords(_problem ?? 'What do you need?'), _buildExamples()];
    return [
      _buildWords(answer.words),
      for (final choice in answer.choices)
        PlaceRow(place: choice.place, note: _noteFor(choice), onTap: () => _choose(choice)),
    ];
  }

  /// A saved place has no distance, and for a trip the directions tell it.
  String? _noteFor(KevinChoice choice) {
    final addedTime = choice.addedTime;
    if (addedTime != null) return addedTimeText(addedTime);
    return choice.isTrip ? 'Directions' : null;
  }

  Widget _buildWords(String words) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        spacing: 12,
        children: [
          const KevinMark(size: 40),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(words, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExamples() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final example in _examples)
          ActionChip(label: Text(example), onPressed: () => _askExample(example)),
      ],
    );
  }

  Widget _buildField() {
    return TextField(
      controller: _textController,
      autofocus: true,
      maxLength: _maxSentenceLength,
      textInputAction: TextInputAction.send,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (_) => _ask(),
      decoration: InputDecoration(
        hintText: 'Coffee on the way home',
        counterText: '',
        border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(27))),
        suffixIcon: IconButton(
          tooltip: 'Ask',
          onPressed: _isWaiting ? null : _ask,
          icon: const Icon(Icons.arrow_upward),
        ),
      ),
    );
  }
}
