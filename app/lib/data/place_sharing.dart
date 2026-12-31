import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'calls_in_turn.dart';
import 'models.dart';
import 'place_reporter.dart';
import 'sharing_api.dart';

/// With whom the person shares where they are, and how long.
class SharingChoice {
  const SharingChoice({required this.people, this.until});

  /// Reads what [toText] wrote.
  factory SharingChoice.fromText(String text) {
    final json = jsonDecode(text) as Map<String, Object?>;
    final until = json['until'] as String?;
    return SharingChoice(
      people: [
        for (final person in json['people'] as List<Object?>)
          Person.fromJson(person as Map<String, Object?>),
      ],
      until: until == null ? null : DateTime.parse(until).toLocal(),
    );
  }

  final List<Person> people;

  /// Null means until the person stops.
  final DateTime? until;

  bool get isOver => until != null && !DateTime.now().isBefore(until!);

  String toText() => jsonEncode({
    'people': [for (final person in people) person.toJson()],
    'until': until?.toUtc().toIso8601String(),
  });
}

/// Shares where the person is, for a while or until they stop. Goes on while the
/// app is closed. Tells its listeners when the choice changes.
class PlaceSharing extends ChangeNotifier {
  PlaceSharing(this._phone, this._findApi);

  final PlaceReporter _phone;

  /// Returns null while nobody is signed in.
  final SharingApi? Function() _findApi;

  final _calls = CallsInTurn();
  SharingChoice? _choice;

  /// Null while nothing is shared.
  SharingChoice? get choice {
    final choice = _choice;
    return choice == null || choice.isOver ? null : choice;
  }

  /// Starts to answer the phone, and goes on with the choice from the last time.
  Future<void> open() async {
    _phone.listen(_report);
    // The phone's side can come later than this one, with the first screen.
    AppLifecycleListener(onResume: () => unawaited(_reportNow()));
    await _readChoice();
    final isOnScreen = WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    if (isOnScreen) await _reportNow();
  }

  /// Shows the place to [choice]'s people, and to nobody else. Returns why it
  /// can't, or null.
  Future<String?> share(SharingChoice choice) async {
    final api = _findApi();
    if (api == null) return 'Sign in first.';
    final position = await _phone.find();
    if (position == null) return "Your phone can't tell where you are yet. Try again.";
    final problem = await _calls.run(() async {
      await api.sharePlace(choice.people, position, until: choice.until);
      await _phone.start(choice.toText());
      _choice = choice;
    });
    // The server can have heard it, though its answer got lost.
    if (problem != null && this.choice == null) unawaited(_calls.run(api.stopSharingPlace));
    notifyListeners();
    return problem;
  }

  /// Returns what the person has to know when home doesn't hear of it, or null.
  Future<String?> stop() async {
    final until = _choice?.until;
    final api = _findApi();
    // First on the phone, where a report that waits for its turn looks again.
    await forget();
    if (api == null || await _calls.run(api.stopSharingPlace) == null) return null;
    final end = until == null ? 'for a day' : 'until the end you chose';
    return "Your phone shares nothing more. Home doesn't know it yet, so your last place can "
        'show $end.';
  }

  /// Stops on this phone only.
  Future<void> forget() async {
    await _phone.stop();
    _choice = null;
    notifyListeners();
  }

  Future<void> _readChoice() async {
    final text = await _phone.readChoice();
    _choice = text == null ? null : SharingChoice.fromText(text);
    notifyListeners();
  }

  /// Reports when the person opens the app. Without "Allow all the time" the
  /// phone rarely gets another chance.
  Future<void> _reportNow() async {
    await _readChoice();
    if (_choice == null) return;
    final position = await _phone.find();
    if (position != null) await _report(position);
  }

  /// Sends where the phone is. The next report makes good one that gets lost.
  Future<void> _report(GeoPoint position) async {
    await _calls.run(() async {
      await _readChoice();
      final choice = _choice;
      final api = _findApi();
      if (choice == null) return;
      if (api == null || choice.isOver) {
        // The server ends it by itself.
        await forget();
        return;
      }
      await api.sharePlace(choice.people, position, until: choice.until);
    });
  }
}
