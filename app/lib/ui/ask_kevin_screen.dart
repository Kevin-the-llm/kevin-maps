import 'dart:async';
import 'dart:typed_data';

import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin.dart';
import '../data/kevin_api.dart';
import '../data/map_link.dart';
import '../data/maps_server.dart';
import '../data/models.dart';
import '../data/phone_alarm.dart';
import '../data/sentence_recorder.dart';
import 'close_for_sign_in.dart';
import 'departure_card.dart';
import 'duration_words.dart';
import 'kevin_mark.dart';
import 'place_row.dart';

/// The longest sentence that the server takes.
const _maxSentenceLength = 500;

/// Sentences to start with, for somebody who doesn't know what Kevin can do.
const _examples = [
  'Take me home',
  'Take me to the dentist',
  'When do I have to leave?',
  'Coffee on the way to work',
  'Find a park',
];

/// One sentence to Kevin, and what the app found for it. Closes with the
/// [KevinResult] that the person chose.
class AskKevinScreen extends StatefulWidget {
  const AskKevinScreen({super.key, required this.askKevin, this.recorder, this.alarm, this.link});

  final AskKevin askKevin;

  /// Null when the person can only type.
  final SentenceRecorder? recorder;

  /// Null where the app can't set an alarm.
  final PhoneAlarm? alarm;

  /// What to look for right away, or null.
  final MapLink? link;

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
  bool _isListening = false;
  KevinAnswer? _answer;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final link = widget.link;
    if (link != null) unawaited(_waitFor(() => widget.askKevin.open(link)));
  }

  @override
  void dispose() {
    unawaited(widget.recorder?.stop());
    _textController.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final sentence = _textController.text.trim();
    if (sentence.isEmpty) return;
    await _waitFor(() => widget.askKevin.ask(sentence));
  }

  /// Records a sentence and asks it. A second tap ends the sentence.
  Future<void> _listen() async {
    if (_isListening) return await widget.recorder!.stop();
    FocusScope.of(context).unfocus();
    setState(() {
      _isListening = true;
      _answer = null;
      _problem = null;
    });
    Uint8List? sound;
    String? problem;
    try {
      sound = await widget.recorder!.record();
      if (sound == null) problem = "I didn't hear anything. Tap the microphone to try again.";
    } on NoMicrophone {
      problem = "I can't use the microphone. You can type it, or allow it in the phone's settings.";
    }
    if (!mounted) return;
    setState(() {
      _isListening = false;
      _problem = problem;
    });
    if (sound != null) await _waitFor(() => _askSpoken(sound!));
  }

  /// Shows the words that Kevin heard, so that the person can correct them.
  Future<KevinAnswer> _askSpoken(Uint8List sound) async {
    final sentence = await widget.askKevin.hear(sound);
    if (sentence.isEmpty) {
      return const KevinAnswer("I didn't understand that. Please say it again.");
    }
    if (mounted) _textController.text = sentence;
    return widget.askKevin.ask(sentence);
  }

  /// Shows what [ask] returns, or why it didn't work.
  Future<void> _waitFor(Future<KevinAnswer> Function() ask) async {
    if (_isWaiting) return;
    setState(() {
      _isWaiting = true;
      _answer = null;
      _problem = null;
    });
    KevinAnswer? answer;
    String? problem;
    try {
      answer = await ask();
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: _buildFieldAndMicrophone(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAnswer() {
    final answer = _answer;
    if (_isListening) return [_buildWords("I'm listening.")];
    if (_isWaiting) return [_buildWords('One moment.'), const LinearProgressIndicator()];
    if (answer == null) return [_buildWords(_problem ?? 'What do you need?'), _buildExamples()];
    final departure = answer.departure;
    return [
      if (departure == null)
        _buildWords(answer.words)
      else
        DepartureCard(departure: departure, alarm: widget.alarm),
      for (final choice in answer.choices)
        PlaceRow(
          place: choice.place,
          note: _noteFor(choice),
          when: _whenFor(choice.event),
          onTap: () => _choose(choice),
        ),
    ];
  }

  /// A saved place has no distance, and for a trip the directions tell it.
  String? _noteFor(KevinChoice choice) {
    final addedTime = choice.addedTime;
    if (addedTime != null) return addedTimeText(addedTime);
    return choice.isTrip ? 'Directions' : null;
  }

  /// Says when an event starts, like "Thu, Dec 31, 3:00 PM".
  String? _whenFor(CalendarPlace? event) {
    if (event == null) return null;
    final day = MaterialLocalizations.of(context).formatMediumDate(event.start);
    if (event.isAllDay) return day;
    return '$day, ${TimeOfDay.fromDateTime(event.start).format(context)}';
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

  Widget _buildFieldAndMicrophone() {
    if (widget.recorder == null) return _buildField();
    return Row(
      spacing: 8,
      children: [
        Expanded(child: _buildField()),
        IconButton.filled(
          tooltip: _isListening ? 'Stop listening' : 'Say it',
          iconSize: 28,
          padding: const EdgeInsets.all(12),
          onPressed: _isWaiting ? null : _listen,
          icon: Icon(_isListening ? Icons.stop : Icons.mic),
        ),
      ],
    );
  }

  Widget _buildField() {
    return TextField(
      controller: _textController,
      // With a microphone the keyboard would only cover the answer.
      autofocus: widget.recorder == null && widget.link == null,
      enabled: !_isListening,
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
