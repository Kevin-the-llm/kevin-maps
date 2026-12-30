import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/opening_hours.dart';
import 'package:kevinmaps/ui/opening_words.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('says when a place opens or closes', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (builderContext) {
            context = builderContext;
            return const SizedBox();
          },
        ),
      ),
    );
    final hours = OpeningHours(List.filled(7, const [(540, 1020)]));
    // December 30, 2026 is a Wednesday.
    String wordsAt(int hour) => openingText(context, hours, DateTime(2026, 12, 30, hour));
    expect(wordsAt(8), 'Closed. Opens at 9:00 AM');
    expect(wordsAt(12), 'Open until 5:00 PM');
    expect(wordsAt(20), 'Closed. Opens Thu, Dec 31, 9:00 AM');
    const allDay = [(0, 1440)];
    const closedOnSunday = OpeningHours([allDay, allDay, allDay, allDay, allDay, allDay, []]);
    String storeWordsAt(int day) =>
        openingText(context, closedOnSunday, DateTime(2026, 12, day, 12));
    // December 26 is a Saturday.
    expect(storeWordsAt(30), 'Open until Sun, Jan 3, 12:00 AM');
    expect(storeWordsAt(26), 'Open until 12:00 AM');
    final always = OpeningHours(List.filled(7, const [(0, 1440)]));
    expect(openingText(context, always, DateTime(2026)), 'Always open');
  });
}
