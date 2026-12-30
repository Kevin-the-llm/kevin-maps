import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/demo_search_api.dart';
import '../data/http_search_api.dart';
import '../data/search_api.dart';
import 'look.dart';
import 'map_screen.dart';

const appTitle = 'Kevin Maps';

/// What the sign-in has to know about this app. Kevin's server lists the address
/// of this app's own server under the name in serviceName.
const signInSettings = SignInSettings(appName: appTitle, serviceName: 'maps');

/// The whole app: its theme, light and dark, and its first screen.
class KevinApp extends StatelessWidget {
  const KevinApp({super.key, required this.signIn, this.buildMap});

  final KevinSignIn signIn;

  /// Null for the real map. Tests give their own.
  final BuildMap? buildMap;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      theme: mapsTheme(Brightness.light),
      darkTheme: mapsTheme(Brightness.dark),
      home: SignInGate(
        signIn: signIn,
        buildApp: (context, session) =>
            _buildFirstScreen(HttpSearchApi(session), session.serviceAddress),
        buildDemo: (context) => _buildFirstScreen(const DemoSearchApi(), null),
      ),
    );
  }

  Widget _buildFirstScreen(SearchApi api, String? serverAddress) {
    return MapScreen(
      api: api,
      serverAddress: serverAddress,
      buildMap: buildMap,
      onSignOut: (context) => askToSignOut(context, signIn),
    );
  }
}
