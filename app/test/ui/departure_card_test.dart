import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/ask_kevin.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/phone_alarm.dart';
import 'package:kevinmaps/ui/departure_card.dart';
import 'package:material_ui/material_ui.dart';

const _dentist = FoundPlace(
  name: 'Dentist',
  categoryName: '',
  address: '7 Oak Street',
  city: 'Ames',
  state: 'IA',
  point: GeoPoint(42.03, -93.63),
  distanceKm: 0,
);

/// Remembers the alarms. Has a clock app or not.
class FakeAlarm implements PhoneAlarm {
  FakeAlarm({this.hasClock = true});

  final bool hasClock;
  final alarms = <(DateTime, String)>[];

  @override
  Future<bool> set(DateTime time, String label) async {
    alarms.add((time, label));
    return hasClock;
  }
}

/// Shows a trip of 30 minutes to an event that starts after [timeLeft].
Future<Departure> _show(WidgetTester tester, Duration timeLeft, PhoneAlarm? alarm) async {
  final departure = Departure(
    event: CalendarPlace(place: _dentist, start: DateTime.now().add(timeLeft)),
    tripTime: const Duration(minutes: 30),
  );
  final card = DepartureCard(departure: departure, alarm: alarm);
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));
  return departure;
}

void main() {
  testWidgets('sets an alarm for when to leave', (tester) async {
    final alarm = FakeAlarm();
    final departure = await _show(tester, const Duration(hours: 2), alarm);
    expect(find.textContaining('30 min without traffic'), findsOneWidget);
    await tester.tap(find.textContaining('Set an alarm for'));
    await tester.pump();
    expect(alarm.alarms, [(departure.leaveAt, 'Leave for Dentist')]);
    expect(find.textContaining('The alarm is set for'), findsOneWidget);
  });

  testWidgets('says when the phone has no clock app', (tester) async {
    await _show(tester, const Duration(hours: 2), FakeAlarm(hasClock: false));
    await tester.tap(find.textContaining('Set an alarm for'));
    await tester.pump();
    expect(find.textContaining('took no alarm'), findsOneWidget);
  });

  testWidgets('it can be too late, or too early for an alarm', (tester) async {
    await _show(tester, const Duration(minutes: 20), FakeAlarm());
    expect(find.text('Leave now.'), findsOneWidget);
    expect(find.textContaining('Set an alarm'), findsNothing);
    await _show(tester, const Duration(days: 3), FakeAlarm());
    expect(find.textContaining('Leave on'), findsOneWidget);
    expect(find.textContaining('Set an alarm'), findsNothing);
  });

  testWidgets('sets no alarm when the time passed while the card was open', (tester) async {
    final leaveAt = DateTime(2027, 1, 2, 15, 5, 30);
    var now = DateTime(2027, 1, 2, 15, 4);
    final departure = Departure(
      event: CalendarPlace(place: _dentist, start: leaveAt),
      tripTime: Duration.zero,
    );
    final alarm = FakeAlarm();
    final card = DepartureCard(departure: departure, alarm: alarm, now: () => now);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));
    now = DateTime(2027, 1, 2, 15, 5, 10);
    await tester.tap(find.textContaining('Set an alarm for'));
    await tester.pump();
    expect(alarm.alarms, isEmpty);
    expect(find.text('It is time to leave now.'), findsOneWidget);
  });

  testWidgets('the website only says the time', (tester) async {
    await _show(tester, const Duration(hours: 2), null);
    expect(find.textContaining('Leave'), findsOneWidget);
    expect(find.textContaining('Set an alarm'), findsNothing);
  });
}
