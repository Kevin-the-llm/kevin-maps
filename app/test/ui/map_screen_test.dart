import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/ui/map_screen.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:kevinmaps/ui/search_screen.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_map.dart';

const _home = GeoPoint(42.03, -93.63);

/// Answers every search as if the login ended.
class SignedOutSearchApi implements SearchApi {
  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async => throw const SignInAgain();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _openMap(
  WidgetTester tester,
  FakeLocationAccess locationAccess, {
  SearchApi api = const DemoSearchApi(),
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: MapScreen(
        api: api,
        routesApi: const DemoRoutesApi(),
        placesApi: DemoPlacesApi(),
        serverAddress: null,
        onSignOut: (_) {},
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
  await tester.tap(find.text('Search places and addresses'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.pump(searchDelay);
  await tester.pumpAndSettle();
}

void main() {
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

    await tester.tap(find.text('Search places and addresses'));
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
