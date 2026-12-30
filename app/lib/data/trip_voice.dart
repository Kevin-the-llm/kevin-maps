import 'dart:typed_data';

import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'kevin_api.dart';
import 'maps_server.dart';
import 'sentence_recorder.dart';

/// What the app does by itself, without asking Kevin.
enum TripCommand { mute, unmute, end }

/// The words of each command. Only the whole sentence counts, so that "stop at a
/// gas station" doesn't end the trip.
const _commandWords = {
  'mute': TripCommand.mute,
  'be quiet': TripCommand.mute,
  'quiet': TripCommand.mute,
  'unmute': TripCommand.unmute,
  'voice on': TripCommand.unmute,
  'turn the voice on': TripCommand.unmute,
  'stop': TripCommand.end,
  'stop the trip': TripCommand.end,
  'stop navigation': TripCommand.end,
  'end the trip': TripCommand.end,
  'end navigation': TripCommand.end,
};

/// Returns the command that a sentence is, or null.
TripCommand? findTripCommand(String sentence) {
  final letters = sentence.toLowerCase().replaceAll(RegExp('[^a-z ]'), ' ');
  final words = letters.split(' ').where((word) => word.isNotEmpty).toList();
  if (words.isNotEmpty && words.first == 'hey') words.removeAt(0);
  if (words.isNotEmpty && words.first == 'kevin') words.removeAt(0);
  words.remove('please');
  return _commandWords[words.join(' ')];
}

/// What the driver said: a command, or a stop to look for, or a problem.
class SpokenRequest {
  const SpokenRequest.command(TripCommand this.command) : search = null, problem = null;
  const SpokenRequest.search(String this.search) : command = null, problem = null;
  const SpokenRequest.problem(String this.problem) : command = null, search = null;

  final TripCommand? command;

  /// What to look for along the route, like "coffee shop".
  final String? search;

  /// Why nothing happens, to show to the driver.
  final String? problem;
}

/// Listens to the driver during a trip.
class TripVoice {
  const TripVoice({required this.recorder, required this.kevinApi});

  final SentenceRecorder recorder;
  final KevinApi kevinApi;

  /// Returns what the sentence in [sound] asks for. Never throws, because the
  /// trip goes on whatever happens.
  Future<SpokenRequest> understand(Uint8List sound) async {
    try {
      final sentence = await kevinApi.hear(sound);
      if (sentence.isEmpty) return const SpokenRequest.problem("I didn't understand that.");
      final command = findTripCommand(sentence);
      if (command != null) return SpokenRequest.command(command);
      return _readWish(await kevinApi.read(sentence));
    } on NotHome {
      return const SpokenRequest.problem("No connection, so I can't hear you.");
    } on SignInAgain {
      return const SpokenRequest.problem("Your login ended, so I can't hear you.");
    } on ServerRefused catch (refusal) {
      return SpokenRequest.problem(refusal.message);
    }
  }

  SpokenRequest _readWish(KevinWish wish) {
    final looksForPlaces =
        wish.job == KevinJob.find || wish.job == KevinJob.along || wish.job == KevinJob.open;
    if (looksForPlaces && wish.what.isNotEmpty) return SpokenRequest.search(wish.what);
    return const SpokenRequest.problem('You can say “find gas”, “mute” or “stop”.');
  }
}
