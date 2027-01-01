import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/ongoing_trip.dart';
import 'package:kevinmaps/data/parked_car.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';
import 'package:kevinmaps/data/trips.dart';

import '../ui/fake_guide.dart';
import 'memory_kept_values.dart';

const _start = GeoPoint(41.59, -93.61);
const _shop = GeoPoint(42.03, -93.63);

/// About 110 m from the shop.
const _nearShop = GeoPoint(42.031, -93.63);

void main() {
  late FakeTripGuide guide;
  late ParkedCar parkedCar;
  late Trips trips;

  setUp(() {
    parkedCar = ParkedCar(MemoryKeptValues());
    trips = Trips(parkedCar: parkedCar);
  });

  Future<void> startTrip(TravelMode mode) async {
    guide = FakeTripGuide();
    addTearDown(guide.sent.close);
    final routes = await const DemoRoutesApi().findRoutes(_start, _shop, mode);
    final trip = OngoingTrip(
      guide: guide,
      searchApi: const DemoSearchApi(),
      routesApi: const DemoRoutesApi(),
      route: routes.first,
      destination: const TripEnd(name: 'Shop', point: _shop),
      mode: mode,
    );
    await trips.start(trip);
  }

  Future<void> send(TripUpdate update) async {
    guide.sent.add(update);
    await pumpEventQueue();
  }

  Future<void> goTo(GeoPoint position) =>
      send(TripUpdate(phase: TripPhase.going, position: position));

  test('a drive that arrives parks the car there', () async {
    await startTrip(TravelMode.drive);
    await goTo(_shop);
    expect(parkedCar.spot, isNull);
    await send(const TripUpdate(phase: TripPhase.arrived));
    expect(parkedCar.spot!.point, _shop);
    trips.end();
    expect(parkedCar.spot!.point, _shop);
  });

  test('a drive that somebody ends near the destination parks the car too', () async {
    await startTrip(TravelMode.drive);
    await goTo(_nearShop);
    trips.end();
    expect(parkedCar.spot!.point, _nearShop);
  });

  test('a drive that ends on the way, and a walk, park no car', () async {
    await startTrip(TravelMode.drive);
    await goTo(_start);
    trips.end();
    expect(parkedCar.spot, isNull);
    await startTrip(TravelMode.walk);
    await goTo(_shop);
    await send(const TripUpdate(phase: TripPhase.arrived));
    expect(parkedCar.spot, isNull);
  });

  test('the next drive takes the car away, and a walk to it does not', () async {
    await parkedCar.park(_shop);
    await startTrip(TravelMode.walk);
    expect(parkedCar.spot, isNotNull);
    trips.end();
    await startTrip(TravelMode.drive);
    expect(parkedCar.spot, isNull);
    trips.end();
  });

  test('a restart keeps the spot, and two days later it is gone', () async {
    final kept = MemoryKeptValues();
    final parkedAt = DateTime(2027, 1, 2, 15);
    await ParkedCar(kept, now: () => parkedAt).park(_shop);
    final nextDay = ParkedCar(kept, now: () => DateTime(2027, 1, 3, 15));
    await nextDay.load();
    expect(nextDay.spot!.point.isSameAs(_shop), isTrue);
    expect(nextDay.spot!.parkedAt, parkedAt);
    final later = ParkedCar(kept, now: () => DateTime(2027, 1, 5));
    await later.load();
    expect(kept.values, isEmpty);
    expect(later.spot, isNull);
  });

  test('an app that stays open forgets the spot after two days too', () async {
    final kept = MemoryKeptValues();
    var time = DateTime(2027, 1, 2, 15);
    final car = ParkedCar(kept, now: () => time);
    await car.park(_shop);
    time = DateTime(2027, 1, 5);
    expect(car.spot, isNull);
    await pumpEventQueue();
    expect(kept.values, isEmpty);
  });

  test('forgetting leaves nothing on the phone', () async {
    final kept = MemoryKeptValues();
    final car = ParkedCar(kept);
    await car.park(_shop);
    await car.forget();
    expect(car.spot, isNull);
    expect(kept.values, isEmpty);
  });
}
