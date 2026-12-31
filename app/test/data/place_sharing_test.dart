import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/place_reporter.dart';
import 'package:kevinmaps/data/place_sharing.dart';

import 'trip_sharing_test.dart' show FakeSharingApi, robin, sam;

const _here = GeoPoint(41.59, -93.61);
const _there = GeoPoint(41.7, -93.61);

/// Keeps the choice in memory. The test says when the phone reports.
class FakePlaceReporter implements PlaceReporter {
  String? choice;
  GeoPoint? position = _here;
  late Future<void> Function(GeoPoint position) report;

  @override
  void listen(Future<void> Function(GeoPoint position) report) => this.report = report;

  @override
  Future<String?> readChoice() async => choice;

  @override
  Future<void> start(String choice) async => this.choice = choice;

  @override
  Future<void> stop() async => choice = null;

  @override
  Future<GeoPoint?> find() async => position;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeSharingApi api;
  late FakePlaceReporter phone;
  late bool isSignedIn;

  setUp(() {
    api = FakeSharingApi();
    phone = FakePlaceReporter();
    isSignedIn = true;
  });

  /// Starts the app, as after the phone ended it.
  Future<PlaceSharing> startApp() async {
    final sharing = PlaceSharing(phone, () => isSignedIn ? api : null);
    await sharing.open();
    return sharing;
  }

  test('goes on after the phone ended the app, until the person stops', () async {
    final first = await startApp();
    expect(await first.share(const SharingChoice(people: [sam, robin])), isNull);

    final second = await startApp();
    expect(second.choice?.people.length, 2);
    expect(second.choice?.until, isNull);
    await phone.report(_there);
    expect(await second.stop(), isNull);
    await phone.report(_there);
    expect(api.heard, ['Sam Robin at 41.59', 'Sam Robin at 41.7', 'stop place']);
  });

  test('reports when the person opens the app, only while they share', () async {
    final screen = TestWidgetsFlutterBinding.instance;
    addTearDown(screen.resetInternalState);
    Future<void> openScreen() async {
      screen.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      screen.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await pumpEventQueue();
    }

    final sharing = await startApp();
    await openScreen();
    expect(api.heard, isEmpty);

    await sharing.share(const SharingChoice(people: [sam]));
    phone.position = _there;
    await openScreen();
    expect(api.heard, ['Sam at 41.59', 'Sam at 41.7']);

    phone.position = null;
    await openScreen();
    expect(api.heard.length, 2);
  });

  test('reports when the app starts on the screen, and not when it starts without one', () async {
    final screen = TestWidgetsFlutterBinding.instance;
    addTearDown(screen.resetInternalState);
    phone.choice = const SharingChoice(people: [sam]).toText();
    await startApp();
    expect(api.heard, isEmpty);

    screen.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
    api.heard.clear();
    await startApp();
    expect(api.heard, ['Sam at 41.59']);
  });

  test('ends in time, also when the phone reports late', () async {
    final sharing = await startApp();
    final past = DateTime.now().subtract(const Duration(minutes: 1));
    await sharing.share(SharingChoice(people: const [sam], until: past));
    expect(sharing.choice, isNull);
    await phone.report(_there);
    expect(phone.choice, isNull);
    expect(api.heard, ['Sam at 41.59']);
  });

  test('ends when nobody is signed in any more', () async {
    final sharing = await startApp();
    await sharing.share(const SharingChoice(people: [sam]));
    isSignedIn = false;
    await phone.report(_there);
    expect((phone.choice, sharing.choice), (null, null));
    expect(api.heard, ['Sam at 41.59']);
  });

  test('goes on after a report that got lost', () async {
    final sharing = await startApp();
    await sharing.share(const SharingChoice(people: [sam]));
    api.problem = const NotHome();
    await phone.report(_there);
    expect(sharing.choice, isNotNull);
    expect(await sharing.stop(), contains('for a day'));
    expect(phone.choice, isNull);
  });

  test('takes a place back that home may have heard of', () async {
    final sharing = await startApp();
    api.problem = const NotHome();
    expect(await sharing.share(const SharingChoice(people: [sam])), "Can't reach home right now.");
    await pumpEventQueue();
    expect((phone.choice, sharing.choice), (null, null));
    expect(api.heard, ['Sam at 41.59', 'stop place']);
  });

  test('says when the phone does not know where it is', () async {
    final sharing = await startApp();
    phone.position = null;
    final problem = await sharing.share(const SharingChoice(people: [sam]));
    expect(problem, contains("can't tell where you are"));
    expect(api.heard, isEmpty);
  });
}
