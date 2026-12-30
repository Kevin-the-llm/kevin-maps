import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/my_places.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/ui/search_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Answers each search only when the test says so.
class SlowSearchApi implements SearchApi {
  final searches = <String, Completer<List<FoundPlace>>>{};

  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) {
    final answer = Completer<List<FoundPlace>>();
    searches[text] = answer;
    return answer.future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FoundPlace _placeNamed(String name) => FoundPlace(
  name: name,
  categoryName: 'Bakery',
  address: '1 Main St',
  city: 'Ames',
  state: 'IA',
  point: downtownDesMoines,
  distanceKm: 1,
);

void main() {
  late SlowSearchApi api;

  Future<void> openSearch(WidgetTester tester) async {
    api = SlowSearchApi();
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          api: api,
          myPlaces: MyPlaces(DemoPlacesApi()),
          center: downtownDesMoines,
        ),
      ),
    );
  }

  Future<void> typeAndWait(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(searchDelay);
  }

  testWidgets('a search waits until the typing stops', (tester) async {
    await openSearch(tester);
    await tester.enterText(find.byType(TextField), 'bak');
    await tester.pump(searchDelay ~/ 2);
    await typeAndWait(tester, 'bakery');
    expect(api.searches.keys, ['bakery']);
  });

  testWidgets('a late answer to an older search is dropped', (tester) async {
    await openSearch(tester);
    await typeAndWait(tester, 'old');
    await typeAndWait(tester, 'new');
    api.searches['new']!.complete([_placeNamed('New Bakery')]);
    await tester.pump();
    api.searches['old']!.complete([_placeNamed('Old Bakery')]);
    await tester.pump();
    expect(find.text('New Bakery'), findsOneWidget);
    expect(find.text('Old Bakery'), findsNothing);
    expect(find.text('1 Main St, Ames, IA'), findsOneWidget);
    expect(find.text('Near the middle of the map'), findsOneWidget);
  });

  testWidgets('clearing the search drops its results', (tester) async {
    await openSearch(tester);
    await typeAndWait(tester, 'bakery');
    api.searches['bakery']!.complete([_placeNamed('Main Bakery')]);
    await tester.pump();
    await tester.tap(find.byTooltip('Clear the search'));
    await tester.pump();
    expect(find.text('Main Bakery'), findsNothing);
  });

  testWidgets('a search that finds nothing says so', (tester) async {
    await openSearch(tester);
    await typeAndWait(tester, 'zzz');
    api.searches['zzz']!.complete([]);
    await tester.pump();
    expect(find.text('Nothing found.'), findsOneWidget);
  });

  testWidgets('without home, the person can try again', (tester) async {
    await openSearch(tester);
    await typeAndWait(tester, 'bakery');
    api.searches['bakery']!.completeError(const NotHome());
    await tester.pump();
    expect(find.text("Can't reach home right now."), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    api.searches['bakery']!.complete([_placeNamed('Main Bakery')]);
    await tester.pump();
    expect(find.text('Main Bakery'), findsOneWidget);
  });
}
