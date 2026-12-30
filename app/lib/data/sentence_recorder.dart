import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import 'spoken_sentence.dart';

/// The person doesn't let the app use the microphone, or it doesn't work.
class NoMicrophone implements Exception {
  const NoMicrophone();
}

/// Records one sentence at a time. Tests give their own.
abstract interface class SentenceRecorder {
  /// Listens until the sentence is over. Returns it as a .wav file, or null when
  /// nobody said anything. Throws [NoMicrophone].
  Future<Uint8List?> record();

  /// Ends the sentence now. Does nothing when none is recorded.
  Future<void> stop();
}

/// Returns the phone's recorder, or null on the website, which only has typing.
SentenceRecorder? phoneSentenceRecorder() => kIsWeb ? null : PhoneSentenceRecorder();

/// The phone's microphone. It is on only while a sentence is recorded, and the
/// sound is never written to a file.
class PhoneSentenceRecorder implements SentenceRecorder {
  AudioRecorder? _microphone;

  @override
  Future<Uint8List?> record() async {
    final microphone = AudioRecorder();
    _microphone = microphone;
    try {
      if (!await microphone.hasPermission()) throw const NoMicrophone();
      final sentence = SpokenSentence();
      final sounds = await microphone.startStream(_recording);
      // A stop while Android still asked for the permission.
      if (_microphone != microphone) return null;
      await for (final sound in sounds) {
        sentence.add(sound);
        if (sentence.isOver) break;
      }
      return sentence.hasWords ? sentence.toWav() : null;
    } on PlatformException {
      throw const NoMicrophone();
    } finally {
      if (_microphone == microphone) _microphone = null;
      await microphone.dispose();
    }
  }

  @override
  Future<void> stop() async {
    final microphone = _microphone;
    _microphone = null;
    // This ends the stream of sounds, so record() returns.
    await microphone?.stop();
  }

  /// Leaves the phone's sound as it is: in a call's mode, the spoken turns would
  /// come from the wrong speaker.
  static const _recording = RecordConfig(
    encoder: AudioEncoder.pcm16bits,
    sampleRate: samplesPerSecond,
    numChannels: 1,
    noiseSuppress: true,
    autoGain: true,
    audioInterruption: AudioInterruptionMode.none,
    androidConfig: AndroidRecordConfig(manageBluetooth: false),
  );
}
