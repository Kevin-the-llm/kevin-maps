import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/app_links.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/parked_car.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/data/sentence_recorder.dart';
import 'package:kevinmaps/data/sharing_api.dart';
import 'package:kevinmaps/data/trips.dart';
import 'package:kevinmaps/ui/ask_kevin_screen.dart';
import 'package:kevinmaps/ui/directions_screen.dart';
import 'package:kevinmaps/ui/map_screen.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:kevinmaps/ui/search_screen.dart';
import 'package:kevinmaps/ui/trip_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin_test.dart' show FixedKevinApi;
import '../data/memory_kept_values.dart';
import 'fake_map.dart';
import 'fake_recorder.dart';

const _home = GeoPoint(42.03, -93.63);

/// Answers every search as if the login ended.
class SignedOutSearchApi implements SearchApi {
  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async => throw const SignInAgain();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _startToSpeak(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Ask Kevin'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Say it'));
  await tester.pump();
}

/// Knows one house at every spot, and says so only when the test lets it.
class OneHouseSearchApi extends DemoSearchApi {
  final _mayAnswer = Completer<void>();

  void answer() => _mayAnswer.complete();

  @override
  Future<FoundPlace?> placeAt(GeoPoint point, String name) async {
    await _mayAnswer.future;
    return const FoundPlace(
      name: '12 Oak Street',
      categoryName: '',
      address: '12 Oak Street',
      city: 'Ames',
      state: 'IA',
      point: GeoPoint(42.0301, -93.63),
      distanceKm: 0.01,
      isAddress: true,
    );
  }
}

/// Another app, which opens one link.
class FakeAppLinks implements AppLinks {
  late void Function(String link) open;

  @override
  void listen(void Function(String link) open) => this.open = open;

  @override
  void stopListening() {}
}

Future<void> _openMap(
  WidgetTester tester,
  FakeLocationAccess locationAccess, {
  SearchApi api = const DemoSearchApi(),
  KevinApi kevinApi = const DemoKevinApi(),
  SentenceRecorder? recorder,
  AppLinks? links,
  SharingApi sharingApi = const DemoSharingApi(),
  ParkedCar? parkedCar,
  Future<int?> Function()? findSatelliteYear,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MapScreen(
        api: api,
        routesApi: const DemoRoutesApi(),
        placesApi: DemoPlacesApi(),
        kevinApi: kevinApi,
        sharingApi: sharingApi,
        serverAddress: null,
        recorder: recorder,
        links: links,
        parkedCar: parkedCar,
        findSatelliteYear: findSatelliteYear,
        onSignOut: (_) {},
        trips: Trips(),
        buildMap: FakeMap.new,
        locationAccess: locationAccess,
      ),
    ),
  );
  await tester.pump();
}

FakeMap _map(WidgetTester tester) => tester.widget<FakeMap>(find.byType(FakeMap));

Future<void> _tapLocate(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Show where I am'));
  await tester.pump();
}

Future<void> _searchFor(WidgetTester tester, String text) async {
  await tester.tap(find.text('Search the map'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(searchDelay);
  await tester.pumpAndSettle();
}

Future<void> _askKevin(WidgetTester tester, String sentence) async {
  await tester.tap(find.byTooltip('Ask Kevin'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), sentence);
  await tester.testTextInput.receiveAction(TextInputAction.send);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a tap on a name on the map shows that place', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    _map(tester).onLabelTapped!(const MapLabel(name: 'Cedar Creek Coffee', point: _home));
    await tester.pumpAndSettle();
    expect(find.text('512 Elm Street, Des Moines, IA'), findsOneWidget);
    expect((_map(tester).move! as MoveToPoint).zoom, isNull);
  });

  testWidgets('all results show on the map, and a tap on one opens it', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    await _searchFor(tester, 'coffee');
    await tester.tap(find.text('Show on the map'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 places for "coffee"'), findsOneWidget);
    expect(_map(tester).choices, hasLength(2));
    expect(_map(tester).move, isA<MoveToFit>());

    _map(tester).onChoiceTapped!(1);
    await tester.pumpAndSettle();
    expect(find.text('Prairie Roasters'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear the results'));
    await tester.pumpAndSettle();
    expect(_map(tester).choices, isEmpty);
  });

  testWidgets('a single chosen place takes the other results off the map', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    await _searchFor(tester, 'coffee');
    await tester.tap(find.text('Show on the map'));
    await tester.pumpAndSettle();
    await _searchFor(tester, 'bakery');
    await tester.tap(find.text('The Corner Bakery House'));
    await tester.pumpAndSettle();
    expect(_map(tester).choices, isEmpty);
  });

  testWidgets('remembers the car, and finds the way back to it', (tester) async {
    final parkedCar = ParkedCar(MemoryKeptValues());
    await _openMap(tester, FakeLocationAccess(wasAllowed: true), parkedCar: parkedCar);
    Future<void> parkHere() async {
      await tester.tap(find.byTooltip('Menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I parked here'));
      await tester.pumpAndSettle();
    }

    await parkHere();
    expect(find.textContaining("I don't know where you are yet"), findsOneWidget);
    _map(tester).onMyLocation(_home);
    await parkHere();
    expect(_map(tester).parkedCar, _home);
    // The message covers the card for a moment.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Walk there'));
    await tester.pumpAndSettle();
    expect(find.text('Your car'), findsOneWidget);
    expect(find.byType(DirectionsScreen), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Forget where the car is'));
    await tester.pumpAndSettle();
    expect(_map(tester).parkedCar, isNull);
  });

  testWidgets('shows the photos from above, where the home has them', (tester) async {
    final access = FakeLocationAccess();
    await _openMap(tester, access, findSatelliteYear: () async => 2023);
    await tester.pumpAndSettle();
    expect(_map(tester).satelliteYear, isNull);
    await tester.tap(find.byTooltip('Show it from above'));
    await tester.pump();
    expect(_map(tester).satelliteYear, 2023);
    await tester.tap(find.byTooltip('Show the map'));
    await tester.pump();
    expect(_map(tester).satelliteYear, isNull);
  });

  testWidgets('a home without photos has no button for them', (tester) async {
    final access = FakeLocationAccess();
    await _openMap(
      tester,
      access,
      findSatelliteYear: () async => throw const ServerRefused('There is nothing here.'),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Show it from above'), findsNothing);
  });

  testWidgets('a held spot gets a pin at once, and then its address', (tester) async {
    final api = OneHouseSearchApi();
    await _openMap(tester, FakeLocationAccess(), api: api);
    _map(tester).onSpotHeld!(_home);
    await tester.pump();
    expect(find.text('Dropped pin'), findsOneWidget);
    api.answer();
    await tester.pumpAndSettle();
    expect(find.text('12 Oak Street'), findsOneWidget);
    expect(_map(tester).pin!.isSameAs(_home), isTrue);
  });

  testWidgets('a late answer about a spot does not replace another place', (tester) async {
    final api = OneHouseSearchApi();
    await _openMap(tester, FakeLocationAccess(), api: api);
    _map(tester).onSpotHeld!(_home);
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await tester.pump();
    api.answer();
    await tester.pumpAndSettle();
    expect(find.text('12 Oak Street'), findsNothing);
  });

  testWidgets('a place that Kevin found shows on the map', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    await _askKevin(tester, 'coffee');
    await tester.tap(find.text('Cedar Creek Coffee'));
    await tester.pumpAndSettle();
    expect(_map(tester).pin, isNotNull);
    expect(find.byTooltip('Close'), findsOneWidget);
  });

  testWidgets('a link of another app shows its place, and a tap plans the trip', (tester) async {
    final links = FakeAppLinks();
    await _openMap(tester, FakeLocationAccess(), links: links);
    // Whatever screen is open, the link comes first.
    await tester.tap(find.byTooltip('Ask Kevin'));
    await tester.pumpAndSettle();
    links.open('google.navigation:q=bakery&mode=w');
    await tester.pumpAndSettle();
    expect(find.text('Is this the right place?'), findsOneWidget);
    expect(find.byType(DirectionsScreen), findsNothing);
    await tester.tap(find.text('The Corner Bakery House'));
    await tester.pumpAndSettle();
    expect(find.byType(DirectionsScreen), findsOneWidget);

    links.open('geo:42.5,-93.5?q=42.03,-93.63(Library)');
    await tester.pumpAndSettle();
    expect(find.byType(DirectionsScreen), findsNothing);
    expect(find.text('Library'), findsOneWidget);
    expect(_map(tester).pin!.isSameAs(_home), isTrue);
  });

  testWidgets('a link that nobody can read closes nothing', (tester) async {
    final links = FakeAppLinks();
    await _openMap(tester, FakeLocationAccess(), links: links);
    await tester.tap(find.byTooltip('Ask Kevin'));
    await tester.pumpAndSettle();
    links.open('geo:95,0');
    await tester.pumpAndSettle();
    expect(find.text("Kevin Maps can't read that link."), findsOneWidget);
    expect(find.byType(AskKevinScreen), findsOneWidget);
  });

  testWidgets('a link does not end a trip', (tester) async {
    final links = FakeAppLinks();
    await _openMap(tester, FakeLocationAccess(), links: links);
    final trip = MaterialPageRoute<void>(
      settings: const RouteSettings(name: TripScreen.routeName),
      builder: (_) => const Scaffold(body: Text('A trip')),
    );
    unawaited(tester.state<NavigatorState>(find.byType(Navigator)).push(trip));
    await tester.pumpAndSettle();
    links.open('geo:0,0?q=bakery');
    await tester.pumpAndSettle();
    expect(find.text('A trip'), findsOneWidget);
    expect(find.textContaining('End this trip first'), findsOneWidget);
  });

  testWidgets('a trip that Kevin found opens the directions with its stop', (tester) async {
    const wish = KevinWish(job: KevinJob.along, what: 'gas', destination: 'bakery');
    await _openMap(
      tester,
      FakeLocationAccess(wasAllowed: true),
      kevinApi: const FixedKevinApi(wish),
    );
    _map(tester).onMyLocation(_home);
    await _askKevin(tester, 'Gas on the way to the bakery');
    expect(find.text('+2 min'), findsOneWidget);
    await tester.tap(find.text('Riverside Gas'));
    await tester.pumpAndSettle();
    expect(find.text('Riverside Gas'), findsOneWidget);
    expect(_map(tester).choices, hasLength(1));

    await tester.tap(find.byTooltip('Remove the stop'));
    await tester.pumpAndSettle();
    expect(find.text('Riverside Gas'), findsNothing);
    expect(_map(tester).choices, isEmpty);
    expect(find.text('Elm Street'), findsOneWidget);
  });

  testWidgets('a spoken sentence shows its words and is asked', (tester) async {
    const wish = KevinWish(job: KevinJob.find, what: 'coffee');
    final recorder = FakeRecorder();
    const kevinApi = FixedKevinApi(wish, heard: 'Find some coffee.');
    await _openMap(tester, FakeLocationAccess(), kevinApi: kevinApi, recorder: recorder);
    await _startToSpeak(tester);
    expect(find.text("I'm listening."), findsOneWidget);
    await tester.tap(find.byTooltip('Stop listening'));
    expect(recorder.isStopped, isTrue);
    recorder.hear(Uint8List(44));
    await tester.pumpAndSettle();
    expect(find.text('Find some coffee.'), findsOneWidget);
    expect(find.text('Cedar Creek Coffee'), findsOneWidget);
  });

  testWidgets('shows when an event of the calendar is', (tester) async {
    final places = await const DemoSearchApi().search('coffee', downtownDesMoines);
    final event = CalendarPlace(
      place: places.first.named('Dentist'),
      start: DateTime(2026, 12, 31, 15),
    );
    const wish = KevinWish(job: KevinJob.go, destination: 'the dentist');
    final kevinApi = FixedKevinApi(wish, events: [event]);
    await _openMap(tester, FakeLocationAccess(), kevinApi: kevinApi);
    await tester.tap(find.byTooltip('Ask Kevin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take me to the dentist'));
    await tester.pumpAndSettle();
    expect(find.text('Thu, Dec 31, 3:00 PM'), findsOneWidget);
    await tester.tap(find.text('Dentist'));
    await tester.pumpAndSettle();
    expect(find.byType(DirectionsScreen), findsOneWidget);
  });

  testWidgets('says why it heard nothing', (tester) async {
    final recorder = FakeRecorder();
    await _openMap(tester, FakeLocationAccess(), recorder: recorder);
    await _startToSpeak(tester);
    recorder.hear(null);
    await tester.pumpAndSettle();
    expect(find.textContaining("I didn't hear anything"), findsOneWidget);
  });

  testWidgets('without the microphone the person can still type', (tester) async {
    await _openMap(tester, FakeLocationAccess(), recorder: RefusedRecorder());
    await _startToSpeak(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining("I can't use the microphone"), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('Cedar Creek Coffee'), findsOneWidget);
  });

  testWidgets('the search closes when the login ends, so sign-in can show', (tester) async {
    await _openMap(tester, FakeLocationAccess(), api: SignedOutSearchApi());
    await _searchFor(tester, 'coffee');
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
  });

  testWidgets('the app asks for the location only after a tap', (tester) async {
    final locationAccess = FakeLocationAccess(allowsWhenAsked: true);
    await _openMap(tester, locationAccess);
    expect(locationAccess.wasAsked, isFalse);
    expect(_map(tester).showsMyLocation, isFalse);

    await _tapLocate(tester);
    expect(locationAccess.wasAsked, isTrue);
    expect(_map(tester).showsMyLocation, isTrue);
  });

  testWidgets('the map goes to the person once, and again after a tap', (tester) async {
    await _openMap(tester, FakeLocationAccess(wasAllowed: true));
    _map(tester).onMyLocation(_home);
    await tester.pump();
    final firstMove = _map(tester).move;
    expect((firstMove! as MoveToPoint).point, _home);

    _map(tester).onMyLocation(const GeoPoint(42.04, -93.63));
    await tester.pump();
    expect(_map(tester).move, same(firstMove));

    await _tapLocate(tester);
    expect((_map(tester).move! as MoveToPoint).point.latitude, 42.04);
  });

  testWidgets('a late position does not move the map off the chosen place', (tester) async {
    await _openMap(tester, FakeLocationAccess(wasAllowed: true));
    await _searchFor(tester, 'Cedar');
    await tester.tap(find.text('Cedar Creek Coffee'));
    await tester.pumpAndSettle();
    final placeMove = _map(tester).move;
    _map(tester).onMyLocation(_home);
    await tester.pump();
    expect(_map(tester).move, same(placeMove));
  });

  testWidgets('a tap goes to the person, even with a place chosen', (tester) async {
    await _openMap(tester, FakeLocationAccess(allowsWhenAsked: true));
    await _searchFor(tester, 'Cedar');
    await tester.tap(find.text('Cedar Creek Coffee'));
    await tester.pumpAndSettle();
    await _tapLocate(tester);
    _map(tester).onMyLocation(_home);
    await tester.pump();
    expect((_map(tester).move! as MoveToPoint).point, _home);
  });

  testWidgets('without the permission the app says how to allow it', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    await _tapLocate(tester);
    expect(find.textContaining('may not see where you are'), findsOneWidget);
    expect(_map(tester).showsMyLocation, isFalse);
  });

  testWidgets('a saved home is there before typing, and can be removed', (tester) async {
    await _openMap(tester, FakeLocationAccess());
    await _searchFor(tester, 'cedar');
    await tester.tap(find.text('Cedar Creek Coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved.'), findsOneWidget);

    await tester.tap(find.text('Search the map'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    // The search from before.
    expect(find.text('Cedar Creek Coffee'), findsOneWidget);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(_map(tester).pin?.latitude, 41.5905);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Your places'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove Home'));
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing saved yet'), findsOneWidget);
    expect(find.text('None'), findsOneWidget);
  });
}
