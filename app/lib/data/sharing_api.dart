import 'maps_server.dart';
import 'models.dart';
import 'routes_api.dart';

/// Somebody else of the household.
class Person {
  const Person({required this.id, required this.name});

  /// Reads a person as the server sends them.
  Person.fromJson(Map<String, Object?> json)
    : id = json['id'] as String,
      name = json['name'] as String;

  /// Stands for the person on the server. It says nothing about them.
  final String id;
  final String name;

  Map<String, Object?> toJson() => {'id': id, 'name': name};
}

/// Where somebody is on a trip, and what is left of it.
class TripReport {
  const TripReport({
    required this.position,
    required this.destination,
    required this.timeLeft,
    required this.kmLeft,
  });

  /// Reads a report as the server sends it.
  factory TripReport.fromJson(Map<String, Object?> json) {
    final destination = json['destination'] as Map<String, Object?>;
    return TripReport(
      position: readPosition(json),
      destination: TripEnd(name: destination['name'] as String, point: readPosition(destination)),
      timeLeft: Duration(seconds: (json['seconds_left'] as num).round()),
      kmLeft: (json['km_left'] as num).toDouble(),
    );
  }

  final GeoPoint position;
  final TripEnd destination;

  /// With the traffic of then.
  final Duration timeLeft;
  final double kmLeft;

  /// Writes the report as the server reads it.
  Map<String, Object?> toJson() => {
    ...positionJson(position),
    'destination': {'name': destination.name, ...positionJson(destination.point)},
    'seconds_left': timeLeft.inSeconds,
    'km_left': kmLeft,
  };
}

/// Where somebody is who shares it with this person.
class SharedPlace {
  const SharedPlace({
    required this.person,
    required this.position,
    required this.seenAt,
    this.trip,
  });

  /// Reads a place as the server sends it. The server gives an age and not a
  /// time, because the phones' clocks can differ.
  factory SharedPlace.fromJson(Map<String, Object?> json) {
    final age = Duration(seconds: json['seconds_ago'] as int);
    return SharedPlace(
      person: Person.fromJson(json),
      position: readPosition(json),
      seenAt: DateTime.now().subtract(age),
      trip: json.containsKey('destination') ? TripReport.fromJson(json) : null,
    );
  }

  final Person person;
  final GeoPoint position;

  /// When their phone sent it.
  final DateTime seenAt;

  /// Null when they are not on a trip, or don't share it.
  final TripReport? trip;
}

/// Shares trips and places with people of the same household. Throws ServerRefused, or
/// NotHome when the server can't be reached.
abstract class SharingApi {
  /// Returns the others who use Kevin Maps.
  Future<List<Person>> findPeople();

  /// Shows the trip to [people], and to nobody else any more.
  Future<void> shareTrip(List<Person> people, TripReport report);

  Future<void> stopSharing();

  /// Shows where the person is to [people], and to nobody else any more. The
  /// server ends it at [until], or a day after the last report.
  Future<void> sharePlace(List<Person> people, GeoPoint position, {DateTime? until});

  Future<void> stopSharingPlace();

  /// Returns where the others are who share it with this person, each once.
  Future<List<SharedPlace>> findSharedPlaces();
}

/// The real sharing, through the maps server.
class HttpSharingApi implements SharingApi {
  const HttpSharingApi(this.server);

  final MapsServer server;

  @override
  Future<List<Person>> findPeople() => server.load('/v1/people', (answer) {
    final people = answer['people'] as List<Object?>;
    return [for (final person in people) Person.fromJson(person as Map<String, Object?>)];
  });

  @override
  Future<void> shareTrip(List<Person> people, TripReport report) {
    final body = {
      'with': [for (final person in people) person.id],
      ...report.toJson(),
    };
    return server.ask('/v1/shared/trip', body, (_) {});
  }

  @override
  Future<void> stopSharing() => server.ask('/v1/shared/trip/stop', const {}, (_) {});

  @override
  Future<void> sharePlace(List<Person> people, GeoPoint position, {DateTime? until}) {
    final body = {
      'with': [for (final person in people) person.id],
      ...positionJson(position),
      if (until != null) 'seconds_left': _secondsLeft(until),
    };
    return server.ask('/v1/shared/place', body, (_) {});
  }

  /// At most the server's limit. The day in November when the clocks go back is
  /// longer, and a later report tells the rest of it.
  int _secondsLeft(DateTime until) {
    final secondsLeft = until.difference(DateTime.now()).inSeconds;
    return secondsLeft.clamp(0, const Duration(days: 1).inSeconds);
  }

  @override
  Future<void> stopSharingPlace() => server.ask('/v1/shared/place/stop', const {}, (_) {});

  @override
  Future<List<SharedPlace>> findSharedPlaces() => server.load('/v1/shared', (answer) {
    final onTrips = _readPlaces(answer['trips'] as List<Object?>);
    // An older server knows only trips.
    final places = _readPlaces(answer['places'] as List<Object?>? ?? const []);
    // A trip tells more than the place of the same person.
    final idsOnTrips = {for (final place in onTrips) place.person.id};
    return [
      ...onTrips,
      for (final place in places)
        if (!idsOnTrips.contains(place.person.id)) place,
    ];
  });

  List<SharedPlace> _readPlaces(List<Object?> places) => [
    for (final place in places) SharedPlace.fromJson(place as Map<String, Object?>),
  ];
}

/// The demo has nobody to share with.
class DemoSharingApi implements SharingApi {
  const DemoSharingApi();

  @override
  Future<List<Person>> findPeople() async => const [];

  @override
  Future<void> shareTrip(List<Person> people, TripReport report) async {}

  @override
  Future<void> stopSharing() async {}

  @override
  Future<void> sharePlace(List<Person> people, GeoPoint position, {DateTime? until}) async {}

  @override
  Future<void> stopSharingPlace() async {}

  @override
  Future<List<SharedPlace>> findSharedPlaces() async => const [];
}
