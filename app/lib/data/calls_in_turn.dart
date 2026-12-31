import 'dart:async';

import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';

/// Makes one call to the server after the other, so that a slow report can't
/// arrive after the call that ends the sharing.
class CallsInTurn {
  /// Ends when the last call is done.
  Future<void> _lastCall = Future.value();

  /// Returns why the call did not work, or null.
  Future<String?> run(Future<void> Function() call) async {
    final callBefore = _lastCall;
    final thisCall = Completer<void>();
    _lastCall = thisCall.future;
    await callBefore;
    try {
      await call();
      return null;
    } on NotHome {
      return "Can't reach home right now.";
    } on SignInAgain {
      return "Your login ended, so Kevin Maps can't share. Sign in again.";
    } on ServerRefused catch (refusal) {
      return refusal.message;
    } finally {
      thisCall.complete();
    }
  }
}
