import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/trips.dart';
import 'package:kevinmaps/data/unwanted_roads.dart';
import 'package:kevinmaps/ui/app.dart';
import 'package:kevinmaps/ui/trip_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'data/trips_test.dart' show makeTrip;
import 'data/memory_kept_values.dart';
import 'ui/fake_map.dart';
import 'ui/fake_guide.dart';

void main() {
  testWidgets('the app opens on sign-in, and the demo on the map', (tester) async {
    final signIn = KevinSignIn.inMemory(makeSignInSettings());
    addTearDown(signIn.dispose);
    await tester.pumpWidget(
      KevinApp(
        unwantedRoads: UnwantedRoads(MemoryKeptValues()),
        signIn: signIn,
        trips: Trips(),
        buildMap: FakeMap.new,
        locationAccess: FakeLocationAccess(),
      ),
    );
    expect(find.text(appTitle), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);

    await tester.tap(find.textContaining('Try the demo'));
    await tester.pumpAndSettle();
    expect(find.text('Pin at null'), findsOneWidget);

    await tester.tap(find.text('Search the map'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    await tester.tap(find.text('Cedar Creek Coffee'));
    await tester.pumpAndSettle();
    expect(find.text('Pin at 41.5905'), findsOneWidget);
    expect(find.text('512 Elm Street, Des Moines, IA'), findsOneWidget);

    expect(find.text('Call'), findsOneWidget);
    expect(find.text('Website'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Pin at null'), findsOneWidget);

    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Password'), findsOneWidget);
  });

  testWidgets('a trip and its screen go away with the login', (tester) async {
    final signIn = KevinSignIn.inMemory(makeSignInSettings());
    addTearDown(signIn.dispose);
    final trips = Trips();
    await tester.pumpWidget(
      KevinApp(
        unwantedRoads: UnwantedRoads(MemoryKeptValues()),
        signIn: signIn,
        trips: trips,
        buildMap: FakeMap.new,
        locationAccess: FakeLocationAccess(),
      ),
    );
    signIn.startDemo();
    await tester.pumpAndSettle();
    final guide = FakeTripGuide();
    await trips.start(await makeTrip(guide));
    await tester.pumpAndSettle();
    expect(find.byType(TripScreen), findsOneWidget);

    await signIn.signOut();
    await tester.pumpAndSettle();
    expect(find.byType(TripScreen), findsNothing);
    expect(find.text('Password'), findsOneWidget);
    expect(guide.isStopped, isTrue);
  });
}
