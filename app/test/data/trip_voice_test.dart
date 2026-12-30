import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/kevin_api.dart';

import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/trip_voice.dart';

import '../ui/fake_recorder.dart';

/// Has no connection.
class FarKevinApi implements KevinApi {
  const FarKevinApi();

  @override
  Future<String> hear(Uint8List sound) async => throw const NotHome();

  @override
  Future<List<CalendarPlace>> findEvents(String words, GeoPoint center) async =>
      throw const NotHome();

  @override
  Future<WebHours?> findHours(FoundPlace place) async => throw const NotHome();

  @override
  Future<KevinWish> read(String sentence) async => throw const NotHome();
}

/// Hears a question about what is open.
class OpenNowKevinApi extends FarKevinApi {
  const OpenNowKevinApi();

  @override
  Future<String> hear(Uint8List sound) async => 'Is there a pharmacy that is still open?';

  @override
  Future<KevinWish> read(String sentence) async =>
      const KevinWish(job: KevinJob.open, what: 'pharmacy');
}

void main() {
  test('a command is the whole sentence', () {
    expect(findTripCommand('Mute.'), TripCommand.mute);
    expect(findTripCommand('Hey Kevin, stop the trip, please!'), TripCommand.end);
    expect(findTripCommand('Turn the voice on'), TripCommand.unmute);
    expect(findTripCommand('Stop at a gas station'), isNull);
    expect(findTripCommand("Don't stop"), isNull);
    expect(findTripCommand(''), isNull);
  });

  test('without a connection it says so, and the trip goes on', () async {
    final voice = TripVoice(recorder: FakeRecorder(), kevinApi: const FarKevinApi());
    final request = await voice.understand(Uint8List(44));
    expect(request.problem, contains('No connection'));
  });

  test('a question about what is open looks along the route', () async {
    final voice = TripVoice(recorder: FakeRecorder(), kevinApi: const OpenNowKevinApi());
    final request = await voice.understand(Uint8List(44));
    expect(request.search, 'pharmacy');
  });
}
