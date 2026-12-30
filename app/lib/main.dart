import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import 'data/trips.dart';
import 'ui/app.dart';
import 'ui/map_view.dart';

/// Another Kevin app can start this without a screen, to ask for the login.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  useOwnMapLibrary();
  final signIn = await KevinSignIn.start(signInSettings);
  runApp(KevinApp(signIn: signIn, trips: Trips()));
}
