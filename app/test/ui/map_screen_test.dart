import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/ui/map_screen.dart';
import 'package:kevinmaps/ui/search_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Answers every search as if the login ended.
class SignedOutSearchApi implements SearchApi {
  @override
  Future<List<FoundPlace>> search(String text, GeoPoint center) async => throw const SignInAgain();
}

void main() {
  testWidgets('the search closes when the login ends, so sign-in can show', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MapScreen(
          api: SignedOutSearchApi(),
          serverAddress: null,
          onSignOut: (_) {},
          buildMap: (_, _) => const SizedBox.expand(),
        ),
      ),
    );
    await tester.tap(find.text('Search places and addresses'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'coffee');
    await tester.pump(searchDelay);
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
  });
}
