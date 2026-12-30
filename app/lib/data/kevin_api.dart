import 'dart:convert';
import 'dart:typed_data';

import 'maps_server.dart';
import 'routes_api.dart';

/// What the app has to do. Kevin only chooses one of these.
enum KevinJob { find, along, go, nothing }

/// What a sentence asks for, as Kevin understood it.
class KevinWish {
  const KevinWish({required this.job, this.what = '', this.destination = '', this.mode});

  /// Reads the form as the server sends it.
  KevinWish.fromJson(Map<String, Object?> json)
    : job = _readJob(json['do'] as String),
      what = json['what'] as String,
      destination = json['to'] as String,
      mode = TravelMode.values.asNameMap()[json['mode'] as String];

  final KevinJob job;

  /// What to look for, like "coffee shop".
  final String what;

  /// Where the trip ends, in the person's own words, like "home".
  final String destination;

  /// Null when the person didn't say.
  final TravelMode? mode;

  static KevinJob _readJob(String text) {
    return switch (text) {
      'find' => KevinJob.find,
      'along' => KevinJob.along,
      'go' => KevinJob.go,
      _ => KevinJob.nothing,
    };
  }
}

/// Asks Kevin what a sentence means.
abstract class KevinApi {
  /// Throws ServerRefused, or NotHome when the server can't be reached.
  Future<KevinWish> read(String sentence);

  /// Returns the words in a .wav file, or none. Throws like [read].
  Future<String> hear(Uint8List sound);
}

/// The real Kevin, through the maps server.
class HttpKevinApi implements KevinApi {
  const HttpKevinApi(this.server);

  final MapsServer server;

  @override
  Future<KevinWish> read(String sentence) =>
      server.ask('/v1/kevin/ask', {'sentence': sentence}, KevinWish.fromJson);

  @override
  Future<String> hear(Uint8List sound) => server.ask('/v1/kevin/hear', {
    'sound': base64Encode(sound),
  }, (answer) => answer['text'] as String);
}

/// The demo has no Kevin, so it searches for the sentence itself.
class DemoKevinApi implements KevinApi {
  const DemoKevinApi();

  @override
  Future<KevinWish> read(String sentence) async => KevinWish(job: KevinJob.find, what: sentence);

  @override
  Future<String> hear(Uint8List sound) async => '';
}
