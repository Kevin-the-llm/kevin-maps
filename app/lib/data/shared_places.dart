import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'sharing_api.dart';

/// How often the app looks where the others are, while it is on the screen.
const timeBetweenLooks = Duration(seconds: 20);

const _shownStates = [AppLifecycleState.resumed, AppLifecycleState.inactive];

/// Where the others are who share it with this person. Looks again only while
/// the app is on the screen, and tells its listeners after each look.
class SharedPlaces extends ChangeNotifier {
  SharedPlaces(this._api);

  final SharingApi _api;
  AppLifecycleListener? _appListener;
  Timer? _timer;
  List<SharedPlace> _places = const [];
  bool _isLooking = false;
  bool _isClosed = false;

  List<SharedPlace> get places => _places;

  /// Returns where [person] is, or null when they don't share it any more.
  SharedPlace? placeOf(Person person) {
    for (final place in _places) {
      if (place.person.id == person.id) return place;
    }
    return null;
  }

  /// Starts to look.
  void open() {
    _appListener = AppLifecycleListener(onStateChange: _lookWhile);
    // Null without a screen: another Kevin app or the car can start this one.
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) _lookWhile(state);
  }

  @override
  void dispose() {
    _isClosed = true;
    _timer?.cancel();
    _appListener?.dispose();
    super.dispose();
  }

  void _lookWhile(AppLifecycleState state) {
    if (!_shownStates.contains(state)) {
      _timer?.cancel();
      return;
    }
    if (_timer?.isActive ?? false) return;
    _timer = Timer.periodic(timeBetweenLooks, (_) => unawaited(_look()));
    unawaited(_look());
  }

  Future<void> _look() async {
    if (_isLooking) return;
    _isLooking = true;
    try {
      _places = await _api.findSharedPlaces();
    } on NotHome {
      // The last positions stay, and their age tells how old they are.
    } on SignInAgain {
      // The next search asks to sign in again.
    } on ServerRefused {
      // An older server, or one without a store, can't share.
    } finally {
      _isLooking = false;
    }
    if (!_isClosed) notifyListeners();
  }
}
