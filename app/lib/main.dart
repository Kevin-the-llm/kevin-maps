import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'data/car_desk.dart';
import 'data/trips.dart';
import 'ui/app.dart';
import 'ui/map_view.dart';

/// Another Kevin app can start this without a screen, to ask for the login. So
/// can the car, to show a trip.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useOwnMapLibrary();
  final signIn = await KevinSignIn.start(signInSettings);
  final trips = Trips();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    unawaited(CarDesk(trips, () => carServices(signIn.session)).open());
  }
  runApp(KevinApp(signIn: signIn, trips: trips));
}
