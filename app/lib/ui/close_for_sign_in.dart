import 'package:material_ui/material_ui.dart';

/// Goes back to the first screen when the login ended. The sign-in screen comes
/// there by itself, but under every other screen.
void closeForSignIn(BuildContext context) {
  Navigator.of(context).popUntil((route) => route.isFirst);
}
