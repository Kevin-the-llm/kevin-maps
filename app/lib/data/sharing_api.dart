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

/// The trip of somebody who shares it with this person.
class SharedTrip {
  const SharedTrip({required this.person, required this.report, required this.seenAt});

  /// Reads a trip as the server sends it. The server gives an age and not a
  /// time, because the phones' clocks can differ.
  factory SharedTrip.fromJson(Map<String, Object?> json) {
    final age = Duration(seconds: json['seconds_ago'] as int);
    return SharedTrip(
      person: Person.fromJson(json),
      report: TripReport.fromJson(json),
      seenAt: DateTime.now().subtract(age),
    );
  }

  final Person person;
  final TripReport report;

  /// When their phone sent the report.
  final DateTime seenAt;

  DateTime get arrival => seenAt.add(report.timeLeft);
}

/// Shares trips with people of the same household. Throws ServerRefused, or
/// NotHome when the server can't be reached.
abstract class SharingApi {
  /// Returns the others who use Kevin Maps.
  Future<List<Person>> findPeople();

  /// Shows the trip to [people], and to nobody else any more.
  Future<void> shareTrip(List<Person> people, TripReport report);

  Future<void> stopSharing();

  /// Returns the trips that others share with this person.
  Future<List<SharedTrip>> findSharedTrips();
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
  Future<List<SharedTrip>> findSharedTrips() => server.load('/v1/shared', (answer) {
    final trips = answer['trips'] as List<Object?>;
    return [for (final trip in trips) SharedTrip.fromJson(trip as Map<String, Object?>)];
  });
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
  Future<List<SharedTrip>> findSharedTrips() async => const [];
}
