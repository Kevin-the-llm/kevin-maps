import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/location_access.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/ongoing_trip.dart';
import 'package:kevinmaps/data/place_sharing.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/shared_places.dart';
import 'package:kevinmaps/data/sharing_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';
import 'package:kevinmaps/data/trips.dart';
import 'package:kevinmaps/ui/map_screen.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:kevinmaps/ui/share_place_screen.dart';
import 'package:kevinmaps/ui/sharing_words.dart';
import 'package:kevinmaps/ui/trip_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../data/place_sharing_test.dart' show FakePlaceReporter;
import '../data/shared_places_test.dart' show samsTripHome, showApp;
import '../data/trip_sharing_test.dart' show FakeSharingApi, robin, sam;
import 'fake_guide.dart';
import 'fake_map.dart';

const _here = GeoPoint(41.59, -93.61);
const _dentist = TripEnd(name: 'Dentist', point: GeoPoint(41.6, -93.7));

/// Opens a trip that goes on. [run] gets the guide, which sends its updates.
Future<void> _onTrip(
  WidgetTester tester,
  FakeSharingApi api,
  Future<void> Function(FakeTripGuide guide) run,
) async {
  final guide = FakeTripGuide();
  final routes = await const DemoRoutesApi().findRoutes(_here, _dentist.point, TravelMode.drive);
  final trip = OngoingTrip(
    guide: guide,
    searchApi: const DemoSearchApi(),
    routesApi: const DemoRoutesApi(),
    route: routes.first,
    destination: _dentist,
    mode: TravelMode.drive,
  );
  await trip.start();
  final screen = TripScreen(
    trip: trip,
    onEnd: () {},
    serverAddress: null,
    sharingApi: api,
    buildMap: FakeMap.new,
  );
  await tester.pumpWidget(MaterialApp(home: screen));
  guide.sent.add(
    const TripUpdate(phase: TripPhase.going, position: _here, timeLeft: Duration(minutes: 17)),
  );
  await tester.pumpAndSettle();
  await run(guide);
  await tester.pumpWidget(const SizedBox());
  trip.dispose();
  await guide.sent.close();
}

Future<void> _tap(WidgetTester tester, Finder button) async {
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Opens the map while others share with this person.
Future<void> _openMap(
  WidgetTester tester,
  FakeSharingApi api, {
  PlaceSharing? placeSharing,
  LocationAccess? locationAccess,
}) async {
  showApp(tester, AppLifecycleState.resumed);
  final screen = MapScreen(
    api: const DemoSearchApi(),
    routesApi: const DemoRoutesApi(),
    placesApi: DemoPlacesApi(),
    kevinApi: const DemoKevinApi(),
    sharingApi: api,
    serverAddress: null,
    onSignOut: (_) {},
    trips: Trips(),
    buildMap: FakeMap.new,
    placeSharing: placeSharing,
    locationAccess: locationAccess ?? FakeLocationAccess(),
  );
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

FakeMap _map(WidgetTester tester) => tester.widget<FakeMap>(find.byType(FakeMap));

void main() {
  testWidgets('shares a trip with the chosen person, until the driver stops', (tester) async {
    final api = FakeSharingApi();
    await _onTrip(tester, api, (_) async {
      await _tap(tester, find.byTooltip('Share this trip'));
      expect(find.text('Choose who sees it'), findsOneWidget);
      await _tap(tester, find.text('Sam'));
      await _tap(tester, find.text('Share with Sam'));
      expect(find.text('Sam sees this trip until you arrive'), findsOneWidget);

      await _tap(tester, find.byTooltip('Change who sees this trip'));
      await _tap(tester, find.text('Stop sharing'));
      expect(find.textContaining('sees this trip'), findsNothing);
    });
    expect(api.heard, ['Sam', 'stop']);
  });

  testWidgets('says why it cannot share, and keeps the choice', (tester) async {
    final api = FakeSharingApi(people: const [sam])..problem = const NotHome();
    await _onTrip(tester, api, (_) async {
      await _tap(tester, find.byTooltip('Share this trip'));
      await _tap(tester, find.text('Share with Sam'));
      expect(find.text("Can't reach home right now."), findsOneWidget);
      expect(find.text('Share with Sam'), findsOneWidget);
    });
  });

  testWidgets('can stop without a connection', (tester) async {
    final api = FakeSharingApi(people: const [sam]);
    await _onTrip(tester, api, (_) async {
      await _tap(tester, find.byTooltip('Share this trip'));
      await _tap(tester, find.text('Share with Sam'));
      api.problem = const NotHome();
      await _tap(tester, find.byTooltip('Change who sees this trip'));
      await _tap(tester, find.text('Stop sharing'));
      expect(find.textContaining("Home doesn't know it yet"), findsOneWidget);
      await _tap(tester, find.byTooltip('Close'));
      expect(find.textContaining('sees this trip'), findsNothing);
    });
  });

  testWidgets('says when there is nobody to share with', (tester) async {
    await _onTrip(tester, FakeSharingApi(people: const []), (_) async {
      await _tap(tester, find.byTooltip('Share this trip'));
      expect(find.textContaining('Nobody else in your household'), findsOneWidget);
    });
  });

  testWidgets('the panel closes and sharing stops on arrival', (tester) async {
    final api = FakeSharingApi(people: const [sam]);
    await _onTrip(tester, api, (guide) async {
      await _tap(tester, find.byTooltip('Share this trip'));
      await _tap(tester, find.text('Share with Sam'));
      await _tap(tester, find.byTooltip('Change who sees this trip'));
      guide.sent.add(const TripUpdate(phase: TripPhase.arrived, position: _here));
      await tester.pumpAndSettle();
      expect(find.text('You have arrived'), findsOneWidget);
      expect(find.text('Stop sharing'), findsNothing);
      expect(api.heard, ['Sam', 'stop']);
    });
  });

  testWidgets('follows somebody on the way, until they stop to share', (tester) async {
    final api = FakeSharingApi()..sharedPlaces = [samsTripHome()];
    await _openMap(tester, api);
    expect(_map(tester).people.single.name, 'Sam');
    expect(find.text('Going home'), findsOneWidget);
    await _tap(tester, find.textContaining('Sam arrives at'));
    expect(find.text('12 min, 5.1 mi. Seen 20 seconds ago.'), findsOneWidget);
    final firstMove = _map(tester).move! as MoveToFit;
    expect(firstMove.points.first.latitude, 41.5);

    api.sharedPlaces = [samsTripHome(position: const GeoPoint(41.4, -93))];
    await tester.pump(timeBetweenLooks);
    await tester.pump();
    expect((_map(tester).move! as MoveToFit).points.first.latitude, 41.4);

    // The map stays where the person puts it.
    await tester.drag(find.byType(FakeMap), const Offset(40, 40), warnIfMissed: false);
    api.sharedPlaces = [samsTripHome(position: const GeoPoint(41.3, -93))];
    await tester.pump(timeBetweenLooks);
    await tester.pump();
    expect((_map(tester).move! as MoveToFit).points.first.latitude, 41.4);
    expect(_map(tester).people.single.point.latitude, 41.3);

    api.sharedPlaces = const [];
    await tester.pump(timeBetweenLooks);
    await tester.pump();
    expect(find.text('Sam stopped sharing'), findsOneWidget);
    expect(_map(tester).people, isEmpty);
    await _tap(tester, find.byTooltip('Back to the map'));
    expect(find.textContaining('Sam'), findsNothing);
  });

  testWidgets('shares a place all day, after asking Android for it', (tester) async {
    final api = FakeSharingApi();
    final phone = FakePlaceReporter();
    final locationAccess = FakeLocationAccess(allowsWhenAsked: true);
    await _openMap(
      tester,
      api,
      placeSharing: PlaceSharing(phone, () => api),
      locationAccess: locationAccess,
    );
    await _tap(tester, find.byTooltip('Menu'));
    await _tap(tester, find.text('People'));
    expect(find.text('Nobody sees where you are.'), findsOneWidget);
    await _tap(tester, find.text('Share where you are'));
    await _tap(tester, find.text('Robin'));
    await _tap(tester, find.text('Share with Robin'));
    expect(phone.choice, contains('Robin'));

    expect(find.text('Allow your location all the time'), findsOneWidget);
    await _tap(tester, find.text('Not now'));
    expect(find.text('Robin sees where you are'), findsOneWidget);
    expect(find.text('Until midnight'), findsOneWidget);
    await _tap(tester, find.text('Allow it all the time'));
    await _tap(tester, find.text('Open Android’s settings'));
    expect(find.text('Allow it all the time'), findsNothing);

    await _tap(tester, find.text('Stop'));
    expect(find.text('Nobody sees where you are.'), findsOneWidget);
    expect(phone.choice, isNull);
    expect(api.heard, ['Robin at 41.59', 'stop place']);
  });

  testWidgets('shows somebody who is not on a trip', (tester) async {
    final seenAt = DateTime.now().subtract(const Duration(hours: 2));
    const position = GeoPoint(41.5, -93);
    final api = FakeSharingApi()
      ..sharedPlaces = [SharedPlace(person: robin, position: position, seenAt: seenAt)];
    await _openMap(tester, api);
    expect(_map(tester).people.single.name, 'Robin');
    // The card below the map is only for somebody on the way.
    expect(find.text('Robin'), findsNothing);
    await _tap(tester, find.byTooltip('Menu'));
    await _tap(tester, find.text('People'));
    expect(find.textContaining('with the Kevin Maps app'), findsOneWidget);
    await _tap(tester, find.text('Robin'));
    expect(find.text('Seen 2 hours ago'), findsOneWidget);
    expect((_map(tester).move! as MoveToPoint).point.latitude, 41.5);
  });

  test('today ends at midnight', () {
    final evening = DateTime(2026, 12, 31, 18, 30);
    expect(SharingTime.today.endAfter(evening), DateTime(2027));
    expect(SharingTime.hour.endAfter(evening), DateTime(2026, 12, 31, 19, 30));
    expect(SharingTime.always.endAfter(evening), isNull);
  });

  test('puts names and times into words', () {
    const kim = Person(id: 'k1', name: 'Kim');
    expect(namesText(const [sam, robin]), 'Sam and Robin');
    expect(namesText(const [sam, robin, kim]), 'Sam, Robin and Kim');
    final trip = samsTripHome();
    final seenAt = trip.seenAt;
    expect(seenText(trip, seenAt), 'Seen just now');
    expect(seenText(trip, seenAt.add(const Duration(seconds: 90))), 'Seen 1 minute ago');
    expect(seenText(trip, seenAt.add(const Duration(minutes: 5))), 'Seen 5 minutes ago');
  });
}
