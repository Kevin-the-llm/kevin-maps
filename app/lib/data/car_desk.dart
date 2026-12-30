import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';

import 'maps_server.dart';
import 'models.dart';
import 'ongoing_trip.dart';
import 'places_api.dart';
import 'routes_api.dart';
import 'search_api.dart';
import 'trip_guide.dart';
import 'trips.dart';

/// What the car needs to find places and start a trip.
class CarServices {
  const CarServices({
    required this.places,
    required this.search,
    required this.routes,
    required this.guide,
  });

  final PlacesApi places;
  final SearchApi search;
  final RoutesApi routes;
  final TripGuide guide;
}

/// Answers the car's screen, also while the phone's app has no screen of its
/// own. CarLine.kt is the other side.
///
/// Each answer is a map. With "problem" it says why there is nothing else.
class CarDesk {
  CarDesk(this._trips, this._findServices);

  final Trips _trips;

  /// Returns null while nobody is signed in.
  final CarServices? Function() _findServices;

  static const _line = MethodChannel('io.github.kevin_the_llm.kevinmaps/car');

  /// Starts to answer. The car can already wait for it, or open the app later.
  Future<void> open() async {
    _line.setMethodCallHandler(answer);
    try {
      await _line.invokeMethod<void>('ready');
    } on MissingPluginException {
      // Another Kevin app started this one. The car says hello when it comes.
    }
  }

  Future<Map<String, Object?>> answer(MethodCall call) async {
    if (call.method == 'hello') return const {};
    final services = _findServices();
    if (services == null) return _problem('Sign in to Kevin Maps on your phone first.');
    try {
      return await _answerWith(services, call);
    } on NotHome {
      return _problem("Can't reach home right now.");
    } on SignInAgain {
      return _problem('Your login ended. Sign in again on your phone.');
    } on ServerRefused catch (refusal) {
      return _problem(refusal.message);
    }
  }

  Future<Map<String, Object?>> _answerWith(CarServices services, MethodCall call) async {
    final question = call.arguments as Map<Object?, Object?>? ?? const {};
    switch (call.method) {
      case 'places':
        return _describePlaces(await services.places.read());
      case 'search':
        final text = question['text'] as String;
        final found = await services.search.search(text, _readPosition(question));
        return {
          'places': [for (final place in found) _describe(place, place.name)],
        };
      case 'start':
        return _startTrip(services, question);
    }
    throw MissingPluginException('The car asked for ${call.method}');
  }

  /// Home and work come first, because the car shows only a few.
  Map<String, Object?> _describePlaces(PlaceLists lists) {
    return {
      'places': [
        for (final label in PlaceLabel.values)
          for (final saved in lists.saved)
            if (saved.label == label) _describe(saved.place, saved.title),
        for (final place in lists.recent) _describe(place, place.name),
      ],
    };
  }

  Map<String, Object?> _describe(FoundPlace place, String title) {
    return {
      'title': title,
      'where': place.whereText,
      // The car gives this back as it is, to go there.
      'place': jsonEncode(place.named(title).toJson()),
    };
  }

  /// Goes the best way by car. The driver can't compare ways while driving.
  Future<Map<String, Object?>> _startTrip(
    CarServices services,
    Map<Object?, Object?> question,
  ) async {
    final json = jsonDecode(question['place'] as String) as Map<String, Object?>;
    final place = FoundPlace.fromJson(json);
    const mode = TravelMode.drive;
    final routes = await services.routes.findRoutes(_readPosition(question), place.point, mode);
    final trip = OngoingTrip(
      guide: services.guide,
      searchApi: services.search,
      routesApi: services.routes,
      route: routes.first,
      otherRoutes: routes.sublist(1),
      destination: TripEnd(name: place.name, point: place.point),
      mode: mode,
    );
    final problem = await _trips.start(trip);
    return problem == null ? const {} : _problem(problem);
  }

  GeoPoint _readPosition(Map<Object?, Object?> question) =>
      GeoPoint(question['latitude'] as double, question['longitude'] as double);

  Map<String, Object?> _problem(String words) => {'problem': words};
}
