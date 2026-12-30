// The QA test: the real app, used the way a person would, on a test phone and
// in a browser. scripts/qa-phone.sh and scripts/qa-website.sh run it.
//
// Add each new screen as a step in main, in the order a person gets there.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:kevinmaps/main.dart' as app;
import 'package:material_ui/material_ui.dart';

/// The words on the screen, so a failed run says where it stopped.
String _wordsOnScreen() {
  final words = <String>[];
  for (final element in find.byType(Text).evaluate()) {
    final text = element.widget as Text;
    if (text.data != null) words.add(text.data!);
  }
  return words.join(' | ');
}

/// Fails with [reason]. A release build of the website drops the words of an
/// error, so test_driver/integration_test.dart gets them separately.
Never _failWith(String reason) {
  _report(reason);
  fail(reason);
}

/// Gives test_driver/integration_test.dart the [reason] to print if the run fails.
/// Null clears it, so a run that passes prints nothing.
void _report(String? reason) {
  IntegrationTestWidgetsFlutterBinding.instance.reportData = {'reason': reason};
}

/// Waits until [finder] finds something, and fails with its name if it never
/// does. Not pumpAndSettle, which fails while a spinner turns.
Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  const timeout = Duration(seconds: 60);
  final deadline = DateTime.now().add(timeout);
  // Another error can come before the wait or right after it.
  _report('An error around the wait for this: $finder');
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      _failWith(
        'Not on the screen after ${timeout.inSeconds} seconds: $finder. '
        'It shows: ${_wordsOnScreen()}',
      );
    }
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Starts the app and waits for the sign-in screen.
Future<void> _openApp(WidgetTester tester) async {
  await app.main();
  await _waitFor(tester, find.widgetWithText(TextField, 'Password'));
}

/// Goes past sign-in with the demo, because no server runs during this test.
Future<void> _openDemo(WidgetTester tester) async {
  final demoButton = find.textContaining('Try the demo');
  await tester.ensureVisible(demoButton);
  await tester.tap(demoButton);
  await _waitFor(tester, find.text('Search the map'));
}

/// Types [text] in a field. Not enterText: in a browser the page's own field
/// stays empty then, and empties this one again.
Future<void> _type(WidgetTester tester, Finder field, String text) async {
  await tester.tap(field);
  await tester.pump();
  final editable = find.descendant(of: field, matching: find.byType(EditableText));
  tester
      .state<EditableTextState>(editable)
      .userUpdateTextEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        SelectionChangedCause.keyboard,
      );
  await tester.pump();
}

/// Searches the demo's made-up places, and shows one on the map.
Future<void> _searchForCoffee(WidgetTester tester) async {
  await tester.tap(find.text('Search the map'));
  await _waitFor(tester, find.byType(TextField));
  await _type(tester, find.byType(TextField), 'coffee');
  final result = find.text('Cedar Creek Coffee');
  await _waitFor(tester, result);
  await tester.tap(result);
  await _waitFor(tester, find.byTooltip('Close'));
  // The map still slides in, and a tap on a moving button can miss it.
  await tester.pump(const Duration(milliseconds: 500));
}

/// Asks Kevin, who only searches in the demo.
Future<void> _askKevin(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Ask Kevin'));
  await _waitFor(tester, find.byType(TextField));
  await _type(tester, find.byType(TextField), 'bakery');
  await tester.tap(find.byTooltip('Ask'));
  final result = find.text('The Corner Bakery House');
  await _waitFor(tester, result);
  await tester.tap(result);
  await _waitFor(tester, find.byTooltip('Close'));
  // The screen still moves, and a tap on a moving line can miss it.
  await tester.pump(const Duration(milliseconds: 500));
}

/// Some browsers let this test see a location, and then the trip starts there.
bool _isStartLine(Widget widget) {
  if (widget is! Text) return false;
  return widget.data == 'Choose the start' || widget.data == 'Where you are';
}

/// Asks for the way to the place on the map, from another made-up place.
Future<void> _openDirections(WidgetTester tester) async {
  await tester.tap(find.text('Directions'));
  final startLine = find.byWidgetPredicate(_isStartLine);
  await _waitFor(tester, startLine);
  // The screen still moves, and a tap on a moving line can miss it.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(startLine);
  await _waitFor(tester, find.byType(TextField));
  await _type(tester, find.byType(TextField), 'bakery');
  final start = find.text('The Corner Bakery House');
  await _waitFor(tester, start);
  await tester.tap(start);
  await _waitFor(tester, find.text('Grand Avenue'));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.byTooltip('Back'));
  await _waitFor(tester, find.byTooltip('Menu'));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Signs out, which goes back to the sign-in screen.
Future<void> _signOut(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Menu'));
  await _waitFor(tester, find.text('Sign out'));
  // The menu still moves, and a tap on a moving line can miss it.
  await tester.pump(const Duration(milliseconds: 500));
  await tester.tap(find.text('Sign out'));
  await _waitFor(tester, find.widgetWithText(TextField, 'Password'));
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a person opens the app, searches the demo, asks the way and signs out', (
    tester,
  ) async {
    await _openApp(tester);
    await _openDemo(tester);
    await _askKevin(tester);
    await _searchForCoffee(tester);
    await _openDirections(tester);
    await _signOut(tester);
    _report(null);
  }, timeout: const Timeout(Duration(minutes: 10)));
}
