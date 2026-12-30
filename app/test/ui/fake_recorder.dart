import 'dart:async';
import 'dart:typed_data';

import 'package:kevinmaps/data/sentence_recorder.dart';

/// The test ends the sentence.
class FakeRecorder implements SentenceRecorder {
  final _sentence = Completer<Uint8List?>();
  bool isStopped = false;

  void hear(Uint8List? sound) => _sentence.complete(sound);

  @override
  Future<Uint8List?> record() => _sentence.future;

  @override
  Future<void> stop() async => isStopped = true;
}

/// Has no microphone.
class RefusedRecorder extends FakeRecorder {
  @override
  Future<Uint8List?> record() async => throw const NoMicrophone();
}
