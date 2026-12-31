import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'ongoing_trip.dart';
import 'sharing_api.dart';
import 'trip_guide.dart';

/// How often the others get a new position. GPS is on during a trip anyway, so
/// only the message costs battery.
const timeBetweenReports = Duration(seconds: 30);

/// Shares one trip while it goes on. Tells its listeners when the people change.
class TripSharing extends ChangeNotifier {
  TripSharing(this._trip, this._api) {
    _trip.addListener(_tripChanged);
  }

  final OngoingTrip _trip;
  final SharingApi _api;

  /// Runs while it is too early for the next report.
  Timer? _reportPause;

  /// Ends when the last call is done, so that no report comes after the stop.
  Future<void> _lastCall = Future.value();
  List<Person> _people = const [];

  /// Whether the first report to new people is on its way.
  bool _isSharing = false;
  bool _isClosed = false;

  /// Who sees the trip now.
  List<Person> get people => _people;

  Future<List<Person>> findPeople() => _api.findPeople();

  /// Shows the trip to [people], and to nobody else. Returns why it can't, or null.
  Future<String?> shareWith(List<Person> people) async {
    final report = _makeReport();
    if (report == null) return 'The trip is over.';
    _isSharing = true;
    final problem = await _inTurn(() async {
      await _api.shareTrip(people, report);
      if (_isClosed) return;
      _people = people;
      _startPause();
    });
    _isSharing = false;
    if (_isClosed) return problem;
    // The server can have heard it, though its answer got lost.
    if (problem != null && _people.isEmpty) unawaited(_stop());
    // The person can have arrived in the meantime.
    _tripChanged();
    notifyListeners();
    return problem;
  }

  /// Returns what the person has to know when home doesn't hear of it, or null.
  Future<String?> stop() async {
    final call = _stop();
    notifyListeners();
    if (await call == null) return null;
    return "Your phone shares nothing more. Home doesn't know it yet, so your last position "
        'can show for 30 minutes.';
  }

  /// Stops to share. The trip can go on.
  @override
  void dispose() {
    _isClosed = true;
    _trip.removeListener(_tripChanged);
    if (_people.isNotEmpty || _isSharing) unawaited(_stop());
    _reportPause?.cancel();
    super.dispose();
  }

  /// Sends no more reports, also when the server can't be reached. It forgets
  /// the last one by itself after a while.
  Future<String?> _stop() {
    _people = const [];
    return _inTurn(_api.stopSharing);
  }

  void _tripChanged() {
    if (_people.isEmpty) return;
    if (_trip.update?.phase == TripPhase.arrived) {
      unawaited(_stop());
      notifyListeners();
      return;
    }
    if (_reportPause?.isActive ?? false) return;
    _startPause();
    final report = _makeReport();
    if (report != null) unawaited(_inTurn(() => _sendReport(report)));
  }

  /// A report that gets lost is made good by the next one.
  Future<void> _sendReport(TripReport report) async {
    // The person can have stopped while this waited for its turn.
    if (_people.isNotEmpty) await _api.shareTrip(_people, report);
  }

  void _startPause() {
    _reportPause?.cancel();
    _reportPause = Timer(timeBetweenReports, () {});
  }

  /// Returns null when the trip is not going on.
  TripReport? _makeReport() {
    final update = _trip.update;
    final position = update?.position;
    if (update == null || position == null) return null;
    return TripReport(
      position: position,
      destination: _trip.destination,
      timeLeft: _trip.timeLeft,
      kmLeft: update.metersLeft / 1000,
    );
  }

  /// One call waits for the other. Returns why it did not work, or null.
  Future<String?> _inTurn(Future<void> Function() call) async {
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
      return "Your login ended, so Kevin Maps can't share until the trip ends.";
    } on ServerRefused catch (refusal) {
      return refusal.message;
    } finally {
      thisCall.complete();
    }
  }
}
