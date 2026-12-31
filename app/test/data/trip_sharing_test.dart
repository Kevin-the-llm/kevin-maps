import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/ongoing_trip.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/sharing_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';
import 'package:kevinmaps/data/trip_sharing.dart';

import '../ui/fake_guide.dart';
import 'fake_server.dart';

const sam = Person(id: 's1', name: 'Sam');
const robin = Person(id: 'r1', name: 'Robin');

/// Remembers what the server would hear, in order.
class FakeSharingApi implements SharingApi {
  FakeSharingApi({this.people = const [sam, robin]});

  final List<Person> people;
  final heard = <String>[];
  List<SharedPlace> sharedPlaces = const [];
  Exception? problem;

  /// Holds the answers back until it ends.
  Future<void> wait = Future.value();

  @override
  Future<List<Person>> findPeople() async => people;

  @override
  Future<void> shareTrip(List<Person> people, TripReport report) async {
    heard.add([for (final person in people) person.name].join(' '));
    await _answer();
  }

  @override
  Future<void> stopSharing() async {
    heard.add('stop');
    await _answer();
  }

  @override
  Future<void> sharePlace(List<Person> people, GeoPoint position, {DateTime? until}) async {
    final names = [for (final person in people) person.name].join(' ');
    heard.add('$names at ${position.latitude}');
    await _answer();
  }

  @override
  Future<void> stopSharingPlace() async {
    heard.add('stop place');
    await _answer();
  }

  @override
  Future<List<SharedPlace>> findSharedPlaces() async {
    await _answer();
    return sharedPlaces;
  }

  Future<void> _answer() async {
    await wait;
    final problem = this.problem;
    if (problem != null) throw problem;
  }
}

const _going = TripUpdate(
  phase: TripPhase.going,
  position: GeoPoint(41.59, -93.61),
  metersLeft: 13200,
  timeLeft: Duration(minutes: 17),
);

typedef _Send = Future<void> Function(TripUpdate update);

/// Tests with a trip that goes on, and its sharing.
void _testOnTrip(
  String name,
  Future<void> Function(WidgetTester tester, FakeSharingApi api, TripSharing sharing, _Send send)
  body,
) {
  testWidgets(name, (tester) async {
    final api = FakeSharingApi();
    final guide = FakeTripGuide();
    final trip = OngoingTrip(
      guide: guide,
      searchApi: const DemoSearchApi(),
      routesApi: const DemoRoutesApi(),
      route: const TripRoute(
        duration: Duration(minutes: 17),
        distanceKm: 13.2,
        roads: '',
        points: [GeoPoint(41.59, -93.61), GeoPoint(41.6, -93.7)],
      ),
      destination: const TripEnd(name: 'Dentist', point: GeoPoint(41.6, -93.7)),
      mode: TravelMode.drive,
    );
    await trip.start();
    final sharing = TripSharing(trip, api);
    Future<void> send(TripUpdate update) async {
      guide.sent.add(update);
      await tester.pump();
    }

    await send(_going);
    await body(tester, api, sharing, send);
    trip.dispose();
    // Lets the pause between two reports end.
    await tester.pump(timeBetweenReports);
  });
}

void main() {
  _testOnTrip('sends a report every 30 seconds until the person arrives', (
    tester,
    api,
    sharing,
    send,
  ) async {
    unawaited(sharing.shareWith([sam]));
    await tester.pump();
    await send(_going);
    expect(api.heard, ['Sam']);
    await tester.pump(timeBetweenReports);
    await send(_going);
    await send(_going);
    expect(api.heard, ['Sam', 'Sam']);
    await send(const TripUpdate(phase: TripPhase.arrived));
    expect(api.heard, ['Sam', 'Sam', 'stop']);
    expect(sharing.people, isEmpty);
    sharing.dispose();
    await tester.pump();
    expect(api.heard, hasLength(3));
  });

  _testOnTrip('a stop comes after the report that is on its way, and nothing after it', (
    tester,
    api,
    sharing,
    send,
  ) async {
    unawaited(sharing.shareWith([sam]));
    await tester.pump();
    final answer = Completer<void>();
    api.wait = answer.future;
    await tester.pump(timeBetweenReports);
    await send(_going);
    unawaited(sharing.stop());
    await tester.pump(timeBetweenReports);
    await send(_going);
    answer.complete();
    await tester.pump();
    expect(api.heard, ['Sam', 'Sam', 'stop']);
    sharing.dispose();
  });

  _testOnTrip('ending the trip stops a first report that is still on its way', (
    tester,
    api,
    sharing,
    send,
  ) async {
    final answer = Completer<void>();
    api.wait = answer.future;
    unawaited(sharing.shareWith([sam]));
    await tester.pump();
    sharing.dispose();
    answer.complete();
    await tester.pump();
    expect(api.heard, ['Sam', 'stop']);
  });

  _testOnTrip('without a connection it goes on later, but a stop holds', (
    tester,
    api,
    sharing,
    send,
  ) async {
    unawaited(sharing.shareWith([sam, robin]));
    await tester.pump();
    api.problem = const NotHome();
    await tester.pump(timeBetweenReports);
    await send(_going);
    expect(sharing.people, [sam, robin]);
    String? problem;
    unawaited(sharing.stop().then((answer) => problem = answer));
    await tester.pump();
    expect(problem, contains('30 minutes'));
    await tester.pump(timeBetweenReports);
    await send(_going);
    expect(api.heard, ['Sam Robin', 'Sam Robin', 'stop']);
    sharing.dispose();
  });

  _testOnTrip('takes a trip back that home may have heard of', (tester, api, sharing, send) async {
    api.problem = const NotHome();
    String? problem;
    unawaited(sharing.shareWith([sam]).then((answer) => problem = answer));
    await tester.pump();
    expect(problem, "Can't reach home right now.");
    expect(sharing.people, isEmpty);
    expect(api.heard, ['Sam', 'stop']);
    sharing.dispose();
  });

  test('writes and reads a trip as the server does', () async {
    final http = FakeHttp(200, '{"shared_with": 1}');
    const report = TripReport(
      position: GeoPoint(41.59, -93.61),
      destination: TripEnd(name: 'Dentist', point: GeoPoint(41.6, -93.7)),
      timeLeft: Duration(minutes: 12),
      kmLeft: 8.2,
    );
    await HttpSharingApi(serverWith(http)).shareTrip([sam], report);
    expect(http.url.path, '/v1/shared/trip');
    final sent = jsonDecode(http.body) as Map<String, Object?>;
    expect(sent['with'], ['s1']);
    expect(sent['seconds_left'], 720);

    // The form that server/kevinmaps/api/sharing_calls.py answers.
    final samsTrip = {'id': 's1', 'name': 'Sam', 'seconds_ago': 20, ...report.toJson()};
    final samsPlace = {
      'id': 's1',
      'name': 'Sam',
      'seconds_ago': 600,
      'latitude': 41.5,
      'longitude': -93.6,
    };
    final robinsPlace = {...samsPlace, 'id': 'r1', 'name': 'Robin'};
    final answer = {
      'trips': [samsTrip],
      'places': [samsPlace, robinsPlace],
    };
    final api = HttpSharingApi(serverWith(FakeHttp(200, jsonEncode(answer))));
    final places = await api.findSharedPlaces();
    expect([for (final place in places) place.person.name], ['Sam', 'Robin']);
    expect(places.first.trip?.destination.name, 'Dentist');
    expect(DateTime.now().difference(places.first.seenAt).inSeconds, closeTo(20, 1));
    expect((places.last.trip, places.last.position.latitude), (null, 41.5));
  });

  test('tells the server when the sharing of a place ends', () async {
    final http = FakeHttp(200, '{"shared_with": 1}');
    final api = HttpSharingApi(serverWith(http));
    const here = GeoPoint(41.59, -93.61);
    await api.sharePlace([sam], here, until: DateTime.now().add(const Duration(hours: 1)));
    expect(http.url.path, '/v1/shared/place');
    final sent = jsonDecode(http.body) as Map<String, Object?>;
    expect(sent['seconds_left'], closeTo(3600, 2));
    // The day when the clocks go back, which is longer than the server allows.
    await api.sharePlace([sam], here, until: DateTime.now().add(const Duration(hours: 25)));
    expect((jsonDecode(http.body) as Map)['seconds_left'], 86400);
    await api.sharePlace([sam], here);
    expect((jsonDecode(http.body) as Map).containsKey('seconds_left'), isFalse);
  });
}
