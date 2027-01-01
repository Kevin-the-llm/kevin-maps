import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'data/car_desk.dart';
import 'data/kept_values.dart';
import 'data/maps_server.dart';
import 'data/parked_car.dart';
import 'data/place_reporter.dart';
import 'data/place_sharing.dart';
import 'data/sharing_api.dart';
import 'data/trips.dart';
import 'data/unwanted_roads.dart';
import 'ui/app.dart';
import 'ui/map_view.dart';

/// Another Kevin app can start this without a screen, to ask for the login. So
/// can the car, to show a trip.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useOwnMapLibrary();
  late final KevinSignIn signIn;
  final placeSharing = _makePlaceSharing(() => signIn.session);
  // The website can't guide a drive, so it knows no end of one.
  final parkedCar = kIsWeb ? null : ParkedCar(DeviceKeptValues());
  signIn = await KevinSignIn.start(
    makeSignInSettings(placeSharing: placeSharing, parkedCar: parkedCar),
  );
  final trips = Trips(parkedCar: parkedCar);
  unawaited(parkedCar?.load());
  final unwantedRoads = UnwantedRoads(DeviceKeptValues());
  unawaited(unwantedRoads.load());
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    unawaited(CarDesk(trips, () => carServices(signIn.session, unwantedRoads)).open());
  }
  // After the sign-in: a report can wait that needs the login.
  unawaited(placeSharing?.open());
  runApp(
    KevinApp(
      signIn: signIn,
      trips: trips,
      unwantedRoads: unwantedRoads,
      placeSharing: placeSharing,
    ),
  );
}

/// Returns null on the website, which can't report while it is closed.
PlaceSharing? _makePlaceSharing(KevinSession? Function() findSession) {
  final phone = phonePlaceReporter();
  if (phone == null) return null;
  return PlaceSharing(phone, () {
    final session = findSession();
    return session == null ? null : HttpSharingApi(MapsServer(session));
  });
}
