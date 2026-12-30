import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/spoken_sentence.dart';

/// Makes a sound of one loudness, as the microphone sends it.
Uint8List _sound(int milliseconds, int loudness) {
  final samples = Int16List(samplesPerSecond * milliseconds ~/ 1000);
  for (var index = 0; index < samples.length; index++) {
    samples[index] = index.isEven ? loudness : -loudness;
  }
  return samples.buffer.asUint8List();
}

const _room = 100;
const _voice = 4000;

void main() {
  test('a sentence ends after a second of quiet, and not in a short pause', () {
    final sentence = SpokenSentence()
      ..add(_sound(500, _room))
      ..add(_sound(800, _voice))
      ..add(_sound(700, _room))
      ..add(_sound(800, _voice));
    expect(sentence.isOver, isFalse);
    sentence.add(_sound(1000, _room));
    expect(sentence.isOver, isTrue);
    expect(sentence.hasWords, isTrue);
  });

  test('a loud car is no voice, and a voice over it is one', () {
    final sentence = SpokenSentence()..add(_sound(5000, 1200));
    expect(sentence.hasWords, isFalse);
    sentence.add(_sound(800, 6000));
    expect(sentence.hasWords, isTrue);
  });

  test('hears somebody who talks right away', () {
    final sentence = SpokenSentence()
      ..add(_sound(700, _voice))
      ..add(_sound(200, _room))
      ..add(_sound(700, _voice))
      ..add(_sound(1000, _room));
    expect(sentence.hasWords, isTrue);
    expect(sentence.isOver, isTrue);
  });

  test('gives up after six seconds of quiet, and ends a very long sentence', () {
    final silence = SpokenSentence()..add(_sound(6000, _room));
    expect(silence.isOver, isTrue);
    expect(silence.hasWords, isFalse);
    final speech = SpokenSentence()
      ..add(_sound(500, _room))
      ..add(_sound(14500, _voice));
    expect(speech.isOver, isTrue);
  });

  test('writes a .wav file with every sample', () {
    // Odd parts, because a phone cuts the sound anywhere.
    final sound = _sound(1000, _voice);
    final sentence = SpokenSentence()
      ..add(Uint8List.sublistView(sound, 0, 333))
      ..add(Uint8List.sublistView(sound, 333));
    final wav = sentence.toWav();
    expect(String.fromCharCodes(wav.take(4)), 'RIFF');
    expect(ByteData.sublistView(wav).getUint32(40, Endian.little), sound.length);
    expect(wav.sublist(44), sound);
  });
}
