import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/places_on_trip.dart';
import 'package:kevinmaps/data/route_ahead.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/search_api.dart';

/// 100 km to the north, with a point about every 111 m.
final _route = [for (var step = 0; step <= 900; step++) GeoPoint(41 + step / 1000, -93.6)];
const _routeMeters = 100188.0;

/// Has a gas station every 10 km, and gives the next three like the server.
class GasEveryTenKm implements SearchApi {
  GasEveryTenKm({this.answersLeft = 1000});

  int answersLeft;
  int questions = 0;

  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async => const [];

  @override
  Future<FoundPlace?> placeAt(GeoPoint point, String name) async => null;

  @override
  Future<List<PlaceAhead>> searchAlong(String text, List<GeoPoint> route, TravelMode mode) async {
    questions++;
    if (answersLeft == 0) throw const NotHome();
    answersLeft--;
    if (text != gasWords) return const [];
    final start = (route.first.latitude - 41) * 111.32;
    final end = (route.last.latitude - 41) * 111.32;
    return [
      for (var km = 10; km < 100; km += 10)
        if (km > start && km <= end) _gasAt(km, km - start),
    ].take(3).toList();
  }

  PlaceAhead _gasAt(int km, double distanceKm) {
    final place = FoundPlace(
      name: 'Gas $km',
      categoryName: 'Gas station',
      address: '',
      city: '',
      state: 'IA',
      point: GeoPoint(41 + km / 111.32, -93.6),
      distanceKm: distanceKm,
    );
    return PlaceAhead(place: place, addedTime: const Duration(minutes: 2));
  }
}

List<String> _names(List<PlaceAhead>? places) => [for (final found in places!) found.place.name];

void main() {
  test('the stretches cover the route and overlap a little', () {
    final stretches = routeStretches(_route, 40000);
    expect(stretches, hasLength(3));
    expect(stretches.first.metersFromEnd, closeTo(_routeMeters, 1));
    expect(stretches.last.points.last, _route.last);
    for (var index = 1; index < stretches.length; index++) {
      final endBefore = stretches[index - 1].points.last.latitude;
      expect(stretches[index].points.first.latitude, lessThan(endBefore));
    }
  });

  test('gives the next places from where the person is now', () async {
    final places = PlacesOnTrip(GasEveryTenKm(), _route, TravelMode.drive);
    await places.load();
    expect(_names(places.find(gasWords, _routeMeters)), ['Gas 10', 'Gas 20', 'Gas 30']);

    // 45 km into the trip.
    final later = places.find(gasWords, _routeMeters - 45000);
    expect(_names(later), ['Gas 50', 'Gas 60', 'Gas 70']);
    expect(later!.first.place.distanceKm, closeTo(5, 0.01));
    expect(places.find(restroomWords, _routeMeters), isEmpty);
    expect(places.find('zoo', _routeMeters), isNull);
  });

  test('keeps what it has when the connection ends, and knows what is missing', () async {
    final places = PlacesOnTrip(GasEveryTenKm(answersLeft: 1), _route, TravelMode.drive);
    addTearDown(places.cancel);
    await places.load();
    expect(_names(places.find(gasWords, _routeMeters)), ['Gas 10']);
    expect(places.find(gasWords, 20000), isNull);
    expect(places.find(restroomWords, _routeMeters), isNull);
  });

  testWidgets('goes on after a short loss of the connection', (tester) async {
    final searchApi = GasEveryTenKm(answersLeft: 1);
    final places = PlacesOnTrip(searchApi, _route, TravelMode.drive);
    await places.load();
    expect(places.find(gasWords, 20000), isNull);

    searchApi.answersLeft = 1000;
    await tester.pump(timeBetweenPlaceQuestions);
    await tester.pump();
    expect(_names(places.find(gasWords, 20000)), ['Gas 90']);
    expect(_names(places.find(gasWords, _routeMeters)), ['Gas 10', 'Gas 20', 'Gas 30']);
  });

  testWidgets('does not ask again after the trip ended', (tester) async {
    final searchApi = GasEveryTenKm(answersLeft: 1);
    final places = PlacesOnTrip(searchApi, _route, TravelMode.drive);
    await places.load();
    final questionsBefore = searchApi.questions;
    places.cancel();
    await tester.pump(timeBetweenPlaceQuestions * 2);
    expect(searchApi.questions, questionsBefore);
  });

  test('uses the places of the route before until it has its own', () async {
    final before = PlacesOnTrip(GasEveryTenKm(), _route, TravelMode.drive);
    await before.load();
    before.cancel();
    final withoutConnection = GasEveryTenKm(answersLeft: 0);
    final places = PlacesOnTrip(withoutConnection, _route, TravelMode.drive, before: before);
    await places.load();
    places.cancel();
    expect(_names(places.find(gasWords, _routeMeters)), ['Gas 10', 'Gas 20', 'Gas 30']);
  });

  test('stops asking when the trip ends', () async {
    final searchApi = GasEveryTenKm();
    final places = PlacesOnTrip(searchApi, _route, TravelMode.drive);
    final loading = places.load();
    places.cancel();
    await loading;
    expect(searchApi.questions, 1);
  });
}
