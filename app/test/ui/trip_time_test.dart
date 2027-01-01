import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/trip_time.dart';
import 'package:kevinmaps/ui/trip_time_dialog.dart';
import 'package:kevinmaps/ui/trip_time_words.dart';
import 'package:material_ui/material_ui.dart';

final _noon = DateTime(2027, 1, 2, 12);
const _halfHour = Duration(minutes: 30);

/// Returns what the app says about a trip of half an hour, at noon.
Future<String> _planText(WidgetTester tester, TripTime tripTime) async {
  late String words;
  final builder = Builder(
    builder: (context) {
      words = tripPlanText(context, tripTime, _halfHour, _noon);
      return const SizedBox();
    },
  );
  await tester.pumpWidget(MaterialApp(home: builder));
  return words;
}

void main() {
  testWidgets('says when to leave to be there in time', (tester) async {
    final tripTime = TripTime(time: DateTime(2027, 1, 2, 17, 30), isArrival: true);
    expect(await _planText(tester, tripTime), 'Leave at 5:00 PM and arrive at 5:30 PM.');
  });

  testWidgets('says when a trip on another day ends', (tester) async {
    final tripTime = TripTime(time: DateTime(2027, 1, 3, 23, 45), isArrival: false);
    expect(
      await _planText(tester, tripTime),
      'Leave at Sun, Jan 3, 11:45 PM and arrive at Mon, Jan 4, 12:15 AM.',
    );
  });

  testWidgets('says when it is too late', (tester) async {
    final tooSoon = DateTime(2027, 1, 2, 12, 10);
    expect(
      await _planText(tester, TripTime(time: tooSoon, isArrival: true)),
      "You can't make it by then. Leave now and arrive at 12:30 PM.",
    );
    final past = DateTime(2027, 1, 2, 11);
    expect(
      await _planText(tester, TripTime(time: past, isArrival: false)),
      'Leave now and arrive at 12:30 PM.',
    );
  });

  testWidgets('the dialog gives the day and the time, or now', (tester) async {
    TripTimeChoice? choice;
    final before = TripTime(time: DateTime(2099, 5, 6, 17, 30), isArrival: true);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              choice = await showDialog<TripTimeChoice>(
                context: context,
                builder: (_) => TripTimeDialog(tripTime: before),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave at'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect((choice!.tripTime!.time, choice!.tripTime!.isArrival), (before.time, false));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave now'));
    await tester.pumpAndSettle();
    expect(choice!.tripTime, isNull);
  });
}
