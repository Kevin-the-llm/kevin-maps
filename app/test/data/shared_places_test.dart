import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/shared_places.dart';
import 'package:kevinmaps/data/sharing_api.dart';

import 'trip_sharing_test.dart' show FakeSharingApi, sam;

/// The trip home of Sam, who was seen 20 seconds ago.
SharedPlace samsTripHome({GeoPoint position = const GeoPoint(41.5, -93)}) {
  return SharedPlace(
    person: sam,
    position: position,
    trip: TripReport(
      position: position,
      destination: const TripEnd(name: 'Home', point: GeoPoint(41, -93)),
      timeLeft: const Duration(minutes: 12),
      kmLeft: 8.2,
    ),
    seenAt: DateTime.now().subtract(const Duration(seconds: 20)),
  );
}

/// Puts the app on the screen, or takes it away.
void showApp(WidgetTester tester, AppLifecycleState state) =>
    tester.binding.handleAppLifecycleStateChanged(state);

/// Counts how often the app looks.
class CountingSharingApi extends FakeSharingApi {
  int looks = 0;

  @override
  Future<List<SharedPlace>> findSharedPlaces() {
    looks++;
    return super.findSharedPlaces();
  }
}

void main() {
  testWidgets('looks only while the app is on the screen', (tester) async {
    // As when another Kevin app starts this one without a screen.
    expect(tester.binding.lifecycleState, isNull);
    final api = CountingSharingApi();
    final shared = SharedPlaces(api)..open();
    await tester.pump(timeBetweenLooks * 3);
    expect(api.looks, 0);

    showApp(tester, AppLifecycleState.resumed);
    await tester.pump(timeBetweenLooks);
    expect(api.looks, 2);
    // A call or the list of open apps lies over it for a moment.
    showApp(tester, AppLifecycleState.inactive);
    showApp(tester, AppLifecycleState.resumed);
    expect(api.looks, 2);

    showApp(tester, AppLifecycleState.inactive);
    showApp(tester, AppLifecycleState.hidden);
    await tester.pump(timeBetweenLooks * 3);
    expect(api.looks, 2);
    showApp(tester, AppLifecycleState.inactive);
    expect(api.looks, 3);
    shared.dispose();
  });

  testWidgets('without a connection the last positions stay', (tester) async {
    showApp(tester, AppLifecycleState.resumed);
    final api = FakeSharingApi()..sharedPlaces = [samsTripHome()];
    final shared = SharedPlaces(api)..open();
    await tester.pump();
    api.problem = const NotHome();
    await tester.pump(timeBetweenLooks);
    expect(shared.placeOf(sam), isNotNull);

    api.problem = null;
    api.sharedPlaces = const [];
    await tester.pump(timeBetweenLooks);
    expect(shared.placeOf(sam), isNull);
    shared.dispose();
  });
}
