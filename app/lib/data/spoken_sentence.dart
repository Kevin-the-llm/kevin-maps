import 'dart:math';
import 'dart:typed_data';

/// What the server takes: 16,000 samples a second of 16 bits, one channel.
const samplesPerSecond = 16000;
const _bytesPerSample = 2;

/// The sound is judged in pieces of 20 ms.
const _pieceBytes = samplesPerSecond ~/ 50 * _bytesPerSample;
const _pieceMs = 20;

/// The start only tells how loud the room or the car is.
const _learningMs = 300;
const _quietAtTheEndMs = 1000;
const _longestSilenceMs = 6000;
const _longestSentenceMs = 15000;

/// Shorter sounds are a cough or a door.
const _shortestTalkMs = 300;

/// A voice is this much louder than the room, and never quieter than the other.
const _timesLouderThanRoom = 3;
const _quietestVoice = 500.0;

/// Takes the sound of the microphone, and knows when the sentence is over.
/// Works like the Ear in the Kevin app.
class SpokenSentence {
  final _sound = BytesBuilder();
  final _waiting = BytesBuilder();
  double _roomLoudness = 0;
  int _heardMs = 0;
  int _talkedMs = 0;
  int _quietMs = 0;

  /// Whether there is nothing more to wait for.
  bool get isOver {
    if (_heardMs >= _longestSentenceMs) return true;
    if (!hasWords) return _heardMs >= _longestSilenceMs;
    return _quietMs >= _quietAtTheEndMs;
  }

  /// Whether somebody talked long enough for a word.
  bool get hasWords => _talkedMs >= _shortestTalkMs;

  void add(Uint8List sound) {
    _sound.add(sound);
    _waiting.add(sound);
    final bytes = _waiting.takeBytes();
    var start = 0;
    while (start + _pieceBytes <= bytes.length) {
      _judge(_loudnessOf(Uint8List.sublistView(bytes, start, start + _pieceBytes)));
      start += _pieceBytes;
    }
    _waiting.add(Uint8List.sublistView(bytes, start));
  }

  void _judge(double loudness) {
    _heardMs += _pieceMs;
    if (_heardMs <= _learningMs) {
      final piecesHeard = _heardMs ~/ _pieceMs;
      _roomLoudness += (loudness - _roomLoudness) / piecesHeard;
      return;
    }
    if (loudness > max(_roomLoudness * _timesLouderThanRoom, _quietestVoice)) {
      _talkedMs += _pieceMs;
      _quietMs = 0;
    } else {
      _quietMs += _pieceMs;
      _learnRoom(loudness);
    }
  }

  /// Falls fast and rises slowly, because somebody who talks right away makes the
  /// room look loud.
  void _learnRoom(double loudness) {
    final share = loudness < _roomLoudness ? 0.3 : 0.05;
    _roomLoudness += (loudness - _roomLoudness) * share;
  }

  /// The average height of the sound wave.
  double _loudnessOf(Uint8List piece) {
    final samples = ByteData.sublistView(piece);
    var sumOfSquares = 0.0;
    for (var position = 0; position < piece.length; position += _bytesPerSample) {
      final sample = samples.getInt16(position, Endian.little);
      sumOfSquares += sample * sample;
    }
    return sqrt(sumOfSquares / (piece.length / _bytesPerSample));
  }

  /// Returns all of the sound as a .wav file.
  Uint8List toWav() {
    final sound = _sound.toBytes();
    final header = ByteData(44);
    _writeWord(header, 0, 'RIFF');
    header.setUint32(4, 36 + sound.length, Endian.little);
    _writeWord(header, 8, 'WAVE');
    _writeWord(header, 12, 'fmt ');
    header.setUint32(16, 16, Endian.little);
    // Plain samples, one channel.
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, samplesPerSecond, Endian.little);
    header.setUint32(28, samplesPerSecond * _bytesPerSample, Endian.little);
    header.setUint16(32, _bytesPerSample, Endian.little);
    header.setUint16(34, _bytesPerSample * 8, Endian.little);
    _writeWord(header, 36, 'data');
    header.setUint32(40, sound.length, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...sound]);
  }

  void _writeWord(ByteData header, int position, String word) {
    for (var index = 0; index < word.length; index++) {
      header.setUint8(position + index, word.codeUnitAt(index));
    }
  }
}
