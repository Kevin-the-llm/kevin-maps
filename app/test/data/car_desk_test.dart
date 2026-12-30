import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/car_desk.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/places_api.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/data/trips.dart';

import '../ui/trip_screen_test.dart' show FakeTripGuide;

const _here = {'latitude': 41.59, 'longitude': -93.61};

FoundPlace _place(String name) {
  return FoundPlace(
    name: name,
    categoryName: '',
    address: '100 Elm Street',
    city: 'Ames',
    state: 'IA',
    point: const GeoPoint(42.03, -93.63),
    distanceKm: 2,
  );
}

class _AwaySearchApi extends DemoSearchApi {
  const _AwaySearchApi();

  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async => throw const NotHome();
}

List<Object?> _titles(Map<String, Object?> answer) {
  return [
    for (final place in answer['places'] as List<Object?>) (place as Map<String, Object?>)['title'],
  ];
}

void main() {
  late Trips trips;
  late FakeTripGuide guide;
  late DemoPlacesApi places;

  CarDesk makeDesk({SearchApi search = const DemoSearchApi()}) {
    final services = CarServices(
      places: places,
      search: search,
      routes: const DemoRoutesApi(),
      guide: guide,
    );
    return CarDesk(trips, () => services);
  }

  setUp(() {
    trips = Trips();
    guide = FakeTripGuide();
    places = DemoPlacesApi();
    addTearDown(guide.sent.close);
  });

  test('opens before the car comes, and answers its hello later', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final desk = CarDesk(trips, () => null);
    await desk.open();
    expect(await desk.answer(const MethodCall('hello')), isEmpty);
  });

  test('home and work come first, and the last searches at the end', () async {
    await places.addRecent(_place('Bakery'));
    await places.save(_place('Grandma'), PlaceLabel.other);
    await places.save(_place('Office'), PlaceLabel.work);
    await places.save(_place('Our house'), PlaceLabel.home);
    final answer = await makeDesk().answer(const MethodCall('places'));
    expect(_titles(answer), ['Home', 'Work', 'Grandma', 'Bakery']);
  });

  test('a tap in the car starts the trip', () async {
    await places.save(_place('Our house'), PlaceLabel.home);
    final desk = makeDesk();
    final answer = await desk.answer(const MethodCall('places'));
    final home = (answer['places'] as List<Object?>).single as Map<String, Object?>;
    expect(home['where'], '100 Elm Street, Ames, IA');

    final started = await desk.answer(MethodCall('start', {..._here, 'place': home['place']}));
    addTearDown(trips.end);
    expect(started, isEmpty);
    expect(trips.current!.destination.name, 'Home');
    expect(trips.current!.destination.point.isSameAs(const GeoPoint(42.03, -93.63)), isTrue);
  });

  test('says why a trip cannot start', () async {
    guide.startProblem = PlatformException(code: 'no_location', message: 'location is off');
    final question = {..._here, 'place': jsonEncode(_place('Bakery').toJson())};
    final answer = await makeDesk().answer(MethodCall('start', question));
    expect(answer, {'problem': "Can't start the trip: location is off."});
    expect(trips.current, isNull);
  });

  test('says why it finds nothing', () async {
    final search = MethodCall('search', {..._here, 'text': 'coffee'});
    expect(_titles(await makeDesk().answer(search)), isNotEmpty);
    final away = makeDesk(search: const _AwaySearchApi());
    expect(await away.answer(search), {'problem': "Can't reach home right now."});
    final signedOut = CarDesk(trips, () => null);
    expect(await signedOut.answer(search), {
      'problem': 'Sign in to Kevin Maps on your phone first.',
    });
  });
}
