import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/road_news.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trip_news.dart';

const _start = GeoPoint(41.59, -93.61);

/// A route of 10 km, with a jam from kilometer 4 on.
TripNews _newsWithJam({required double kmLong}) {
  final jam = RoadEvent(
    kind: RoadEventKind.slow,
    road: 'I-235',
    summary: 'Cars go about 20 mph',
    point: _start,
    kmAhead: 4,
    addedTime: const Duration(minutes: 6),
    kmLong: kmLong,
  );
  return TripNews(
    TripRoute(
      duration: const Duration(minutes: 10),
      distanceKm: 10,
      roads: '',
      points: const [_start],
      news: RoadNews(isKnown: true, knowsTraffic: true, events: [jam]),
    ),
  );
}

void main() {
  test('a jam counts until it is behind the person', () {
    final news = _newsWithJam(kmLong: 2);
    expect(news.timeAdded(10000), const Duration(minutes: 6));
    expect(news.timeAdded(6000), const Duration(minutes: 6));
    expect(news.timeAdded(5000), const Duration(minutes: 3));
    expect(news.timeAdded(4000), Duration.zero);
    expect(news.timeAdded(100), Duration.zero);
  });

  test('without its length, a jam counts until the person gets there', () {
    final news = _newsWithJam(kmLong: 0);
    expect(news.timeAdded(6100), const Duration(minutes: 6));
    expect(news.timeAdded(5900), Duration.zero);
  });
}
