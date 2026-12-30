import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/maps_server.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/opening_hours.dart';
import 'package:kevinmaps/ui/place_card.dart';
import 'package:material_ui/material_ui.dart';

const _alwaysOpen = OpeningHours([
  [(0, 1440)],
  [(0, 1440)],
  [(0, 1440)],
  [(0, 1440)],
  [(0, 1440)],
  [(0, 1440)],
  [(0, 1440)],
]);

FoundPlace _place({OpeningHours? hours, bool isAddress = false}) => FoundPlace(
  name: 'Oak Diner',
  categoryName: 'Diner',
  address: '1 Oak Street',
  city: 'Ames',
  state: 'IA',
  point: const GeoPoint(42.03, -93.63),
  distanceKm: 0,
  hours: hours,
  isAddress: isAddress,
);

/// Answers every look-up the same way.
class LookupKevinApi implements KevinApi {
  const LookupKevinApi(this.answer);

  final Future<WebHours?> Function() answer;

  @override
  Future<WebHours?> findHours(FoundPlace place) => answer();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _show(
  WidgetTester tester,
  FoundPlace place, [
  Future<WebHours?> Function()? answer,
]) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PlaceCard(
        place: place,
        kevinApi: LookupKevinApi(answer ?? () async => null),
        onDirections: () {},
        onSave: () {},
        onClose: () {},
      ),
    ),
  );
}

final _button = find.text('Look up the hours');

void main() {
  testWidgets('shows the hours from the web, and who says them', (tester) async {
    const found = WebHours(hours: _alwaysOpen, website: 'oak.example');
    await _show(tester, _place(), () async => found);
    await tester.tap(_button);
    await tester.pumpAndSettle();
    expect(find.text('Always open, says oak.example. Check before you go.'), findsOneWidget);

    await _show(tester, _place());
    expect(_button, findsOneWidget, reason: 'the next place starts without an answer');
  });

  testWidgets('says so when it does not work', (tester) async {
    final answers = <String, Future<WebHours?> Function()>{
      'I found no hours that I can trust.': () async => null,
      "I can't look up the hours right now.": () async => throw const ServerRefused('not found'),
      "Can't reach home right now.": () async => throw const NotHome(),
    };
    for (final MapEntry(key: words, value: answer) in answers.entries) {
      await _show(tester, _place(), answer);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.text(words), findsOneWidget);
    }
  });

  testWidgets('known hours and addresses need no look-up', (tester) async {
    await _show(tester, _place(hours: _alwaysOpen));
    expect(_button, findsNothing);
    await _show(tester, _place(isAddress: true));
    expect(_button, findsNothing);
  });
}
