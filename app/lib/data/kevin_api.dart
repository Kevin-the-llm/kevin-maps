import 'dart:convert';
import 'dart:typed_data';

import 'maps_server.dart';
import 'models.dart';
import 'opening_hours.dart';
import 'routes_api.dart';

/// What the app has to do. Kevin only chooses one of these.
enum KevinJob { find, along, go, leave, open, nothing }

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
      'leave' => KevinJob.leave,
      'open' => KevinJob.open,
      _ => KevinJob.nothing,
    };
  }
}

/// A coming event of the person's calendar, and its place on the map.
class CalendarPlace {
  const CalendarPlace({required this.place, required this.start, this.isAllDay = false});

  /// Reads an event as the server sends it.
  factory CalendarPlace.fromJson(Map<String, Object?> json) {
    final start = json['start'] as String;
    final place = FoundPlace.fromJson(json['place'] as Map<String, Object?>);
    return CalendarPlace(
      place: place.named(json['title'] as String),
      start: DateTime.parse(start).toLocal(),
      // An event for the whole day has a date without a time.
      isAllDay: !start.contains('T'),
    );
  }

  /// Has the event's title as its name.
  final FoundPlace place;
  final DateTime start;
  final bool isAllDay;
}

/// A business's hours, as a page on the web says them.
class WebHours {
  const WebHours({required this.hours, required this.website});

  final OpeningHours hours;

  /// Who says it, like "library.example".
  final String website;
}

/// Asks Kevin what a sentence means, and what else he can find out.
abstract class KevinApi {
  /// Throws ServerRefused, or NotHome when the server can't be reached.
  Future<KevinWish> read(String sentence);

  /// Returns the words in a .wav file, or none. Throws like [read].
  Future<String> hear(Uint8List sound);

  /// Returns the person's coming events with these [words] and a place on the
  /// map, the next one first. No words find the next events. Throws like [read].
  Future<List<CalendarPlace>> findEvents(String words, GeoPoint center);

  /// Looks a place's hours up on the web. Returns null when nothing there says
  /// them clearly. Throws like [read].
  Future<WebHours?> findHours(FoundPlace place);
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

  @override
  Future<List<CalendarPlace>> findEvents(String words, GeoPoint center) =>
      server.ask('/v1/calendar/places', {'words': words, ...positionJson(center)}, _readEvents);

  @override
  Future<WebHours?> findHours(FoundPlace place) => server.ask('/v1/places/hours', {
    'name': place.name,
    ...positionJson(place.point),
  }, _readHours);

  WebHours? _readHours(Map<String, Object?> answer) {
    final hours = OpeningHours.fromJson(answer['hours']);
    if (hours == null) return null;
    return WebHours(hours: hours, website: Uri.parse(answer['url'] as String).host);
  }

  List<CalendarPlace> _readEvents(Map<String, Object?> answer) {
    final events = answer['events'] as List<Object?>;
    return [for (final event in events) CalendarPlace.fromJson(event as Map<String, Object?>)];
  }
}

/// The demo has no Kevin, so it searches for the sentence itself.
class DemoKevinApi implements KevinApi {
  const DemoKevinApi();

  @override
  Future<KevinWish> read(String sentence) async => KevinWish(job: KevinJob.find, what: sentence);

  @override
  Future<String> hear(Uint8List sound) async => '';

  @override
  Future<List<CalendarPlace>> findEvents(String words, GeoPoint center) async => const [];

  @override
  Future<WebHours?> findHours(FoundPlace place) async => null;
}
