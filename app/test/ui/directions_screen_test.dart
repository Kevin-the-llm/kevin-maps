import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/my_places.dart';
import 'package:kevinmaps/data/road_news.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/unwanted_roads.dart';
import 'package:kevinmaps/ui/directions_screen.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:kevinmaps/ui/search_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../data/memory_kept_values.dart';
import 'fake_map.dart';

const _home = TripEnd(name: 'Where you are', point: GeoPoint(41.59, -93.61));
const _dentist = TripEnd(name: 'Dentist', point: GeoPoint(41.6, -93.7));

/// Drives and walks like the demo, but has no way to cycle.
class NoCyclingApi extends DemoRoutesApi {
  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) {
    if (mode == TravelMode.cycle) throw const ServerRefused('No way there on this map.');
    return super.findRoutes(start, destination, mode);
  }
}

const _closureOf63 = RoadEvent(
  kind: RoadEventKind.closed,
  road: 'US 63',
  summary: 'Closed',
  point: GeoPoint(41.6, -93.65),
  kmAhead: 2,
);
const _closureOfUnion = RoadEvent(
  kind: RoadEventKind.closed,
  road: 'Union Rd',
  summary: 'Closed',
  point: GeoPoint(41.6, -93.66),
  kmAhead: 3,
);

/// Has one route, over a closed road.
class ClosedRoadApi implements RoutesApi {
  @override
  Future<RoadNews> findNews(_, _) async => const RoadNews();

  @override
  Future<List<TripRoute>> findRoutes(_, _, _, {List<GeoPoint> via = const []}) async {
    return const [
      TripRoute(
        duration: Duration(minutes: 9),
        distanceKm: 5,
        roads: 'Elm Street',
        points: [GeoPoint(41.59, -93.61), GeoPoint(41.6, -93.7)],
        news: RoadNews(isKnown: true, events: [_closureOf63], avoided: [_closureOfUnion]),
      ),
    ];
  }
}

/// Answers every question as if the login ended.
class SignedOutRoutesApi implements RoutesApi {
  @override
  Future<RoadNews> findNews(_, _) async => const RoadNews();

  @override
  Future<List<TripRoute>> findRoutes(_, _, _, {List<GeoPoint> via = const []}) async =>
      throw const SignInAgain();
}

/// Answers only when the test says so.
class SlowRoutesApi implements RoutesApi {
  @override
  Future<RoadNews> findNews(_, _) async => const RoadNews();

  final answers = <(GeoPoint, TravelMode), Completer<List<TripRoute>>>{};

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) {
    final answer = Completer<List<TripRoute>>();
    answers[(start, mode)] = answer;
    return answer.future;
  }
}

Future<void> _addStop(WidgetTester tester, String search, String name) async {
  await tester.tap(find.text('Add a stop'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), search);
  await tester.pump(searchDelay);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

/// Opens the directions on top of another screen, as in the app.
Future<void> _openDirections(
  WidgetTester tester, {
  RoutesApi routesApi = const DemoRoutesApi(),
  TripEnd? start = _home,
  StartTrip? startTrip,
  UnwantedRoads? unwantedRoads,
}) async {
  await tester.pumpWidget(const MaterialApp(home: Text('The map')));
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  unawaited(
    navigator.push<void>(
      MaterialPageRoute(
        builder: (_) => DirectionsScreen(
          searchApi: const DemoSearchApi(),
          myPlaces: MyPlaces(DemoPlacesApi()),
          routesApi: routesApi,
          serverAddress: null,
          start: start,
          destination: _dentist,
          showsMyLocation: false,
          startTrip: startTrip,
          unwantedRoads: unwantedRoads,
          buildMap: FakeMap.new,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

FakeMap _map(WidgetTester tester) => tester.widget<FakeMap>(find.byType(FakeMap));

void main() {
  testWidgets('shows the routes, and the chosen one on the map', (tester) async {
    await _openDirections(tester);
    expect(find.text('Elm Street'), findsOneWidget);
    expect(find.text('41 min'), findsOneWidget);
    expect(_map(tester).routes, hasLength(2));
    expect(_map(tester).move, isA<MoveToFit>());

    await tester.tap(find.text('Grand Avenue'));
    await tester.pump();
    expect(_map(tester).chosenRoute, 1);

    await tester.tap(find.byIcon(Icons.directions_walk));
    await tester.pumpAndSettle();
    expect(_map(tester).chosenRoute, 0);
    expect(find.text('45 min'), findsOneWidget);
  });

  testWidgets('tells what is closed on the way, and what it goes around', (tester) async {
    await _openDirections(tester, routesApi: ClosedRoadApi());
    expect(find.text('Closed: US 63'), findsOneWidget);
    expect(find.textContaining('Goes around closed roads: Union Rd.'), findsOneWidget);
  });

  testWidgets('one way to travel without a route leaves the others', (tester) async {
    await _openDirections(tester, routesApi: NoCyclingApi());
    expect(find.text('–'), findsOneWidget);
    expect(find.text('Elm Street'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.directions_bike));
    await tester.pumpAndSettle();
    expect(find.text('No way there on this map.'), findsOneWidget);
    expect(_map(tester).routes, isEmpty);
  });

  testWidgets('without a location the person chooses the start', (tester) async {
    await _openDirections(tester, start: null);
    expect(find.text('Choose both ends of the trip.'), findsOneWidget);
    await tester.tap(find.text('Choose the start'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'bakery');
    await tester.pump(searchDelay);
    await tester.pumpAndSettle();
    await tester.tap(find.text('The Corner Bakery House'));
    await tester.pumpAndSettle();
    expect(find.text('Elm Street'), findsOneWidget);
  });

  testWidgets('a late answer for the old ends is dropped', (tester) async {
    final api = SlowRoutesApi();
    await _openDirections(tester, routesApi: api);
    await tester.tap(find.byTooltip('Swap start and destination'));
    await tester.pump();
    final oldRoutes = await const DemoRoutesApi().findRoutes(
      _home.point,
      _dentist.point,
      TravelMode.drive,
    );
    api.answers[(_home.point, TravelMode.drive)]!.complete(oldRoutes);
    await tester.pump();
    expect(_map(tester).routes, isEmpty);
    api.answers[(_dentist.point, TravelMode.drive)]!.complete(oldRoutes);
    await tester.pump();
    expect(_map(tester).routes, hasLength(2));
  });

  testWidgets('closes when the login ends, so sign-in can show', (tester) async {
    await _openDirections(tester, routesApi: SignedOutRoutesApi());
    await tester.pumpAndSettle();
    expect(find.text('The map'), findsOneWidget);
    expect(find.byType(DirectionsScreen), findsNothing);
  });

  testWidgets('avoiding highways asks for new routes, by car only', (tester) async {
    final api = SlowRoutesApi();
    final unwantedRoads = UnwantedRoads(MemoryKeptValues());
    await _openDirections(tester, routesApi: api, unwantedRoads: unwantedRoads);
    final firstQuestion = api.answers[(_home.point, TravelMode.drive)];
    await tester.tap(find.text('Avoid highways'));
    await tester.pump();
    expect(unwantedRoads.kinds, {RoadKind.highways});
    expect(api.answers[(_home.point, TravelMode.drive)], isNot(same(firstQuestion)));

    await tester.tap(find.byIcon(Icons.directions_walk));
    await tester.pump();
    expect(find.text('Avoid highways'), findsNothing);
  });

  testWidgets('the trip goes by the stops in the order that the person wants', (tester) async {
    final here = TripEnd(name: _home.name, point: _home.point, isMyLocation: true);
    late List<AddedStop> started;
    Future<String?> startTrip(_, _, _, _, List<AddedStop> stops) async {
      started = stops;
      return null;
    }

    await _openDirections(tester, start: here, startTrip: startTrip);
    await _addStop(tester, 'bakery', 'The Corner Bakery House');
    await _addStop(tester, 'gas', 'Riverside Gas');
    await _addStop(tester, 'cedar', 'Cedar Creek Coffee');
    expect(_map(tester).choices, hasLength(3));

    await tester.tap(find.byTooltip('Remove the stop').last);
    await tester.pumpAndSettle();
    final drag = find.byIcon(Icons.drag_handle);
    await tester.timedDrag(drag.last, const Offset(0, -60), const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect([for (final stop in started) stop.name], ['Riverside Gas', 'The Corner Bakery House']);

    await tester.tap(find.byTooltip('Swap start and destination'));
    await tester.pumpAndSettle();
    expect(_map(tester).choices.first.latitude, 41.5772);
  });

  testWidgets('tells when to leave for a time that the person chose', (tester) async {
    await _openDirections(tester);
    await tester.tap(find.text('Leave now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    // Nobody can be there this minute.
    expect(find.textContaining("You can't make it by then."), findsOneWidget);
    expect(find.textContaining('Arrive by'), findsOneWidget);
  });

  testWidgets('a trip can start only where the person is', (tester) async {
    final started = <TripRoute>[];
    Future<String?> startTrip(TripRoute route, _, _, _, _) async {
      started.add(route);
      return "Can't start the trip: location is off.";
    }

    await _openDirections(tester, startTrip: startTrip);
    expect(find.text('Start'), findsNothing);
    final here = TripEnd(name: _home.name, point: _home.point, isMyLocation: true);
    await _openDirections(tester, start: here);
    expect(find.text('Start'), findsNothing);

    await _openDirections(tester, start: here, startTrip: startTrip);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(started, hasLength(1));
    expect(find.text("Can't start the trip: location is off."), findsOneWidget);
  });
}
