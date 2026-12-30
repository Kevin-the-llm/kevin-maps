import 'dart:typed_data';

import 'kevin_api.dart';
import 'map_link.dart';
import 'maps_server.dart';
import 'models.dart';
import 'my_places.dart';
import 'places_api.dart';
import 'route_ahead.dart';
import 'routes_api.dart';
import 'search_api.dart';

/// What a tap on a place of an answer does: show it, or go there.
class KevinChoice {
  const KevinChoice({
    required this.place,
    this.addedTime,
    this.event,
    this.isTrip = false,
    this.stop,
    this.mode = TravelMode.drive,
  });

  /// The place in the list. For a stop on the way, [stop] is the same place.
  final FoundPlace place;

  /// How much longer the trip takes with it. Null for the other jobs.
  final Duration? addedTime;

  /// The event of the person's calendar that is there, or null.
  final CalendarPlace? event;

  /// Whether the person asked for a trip, and not only for the place.
  final bool isTrip;
  final AddedStop? stop;
  final TravelMode mode;
}

/// What the app says, and the places it found.
class KevinAnswer {
  const KevinAnswer(this.words, {this.choices = const [], this.destination, this.departure});

  final String words;
  final List<KevinChoice> choices;

  /// Where a trip with a stop goes. Null when the choice itself is the place.
  final FoundPlace? destination;

  /// When the person has to leave, if they asked for that.
  final Departure? departure;
}

/// When a trip has to start, so that it ends in time.
class Departure {
  const Departure({required this.event, required this.tripTime});

  final CalendarPlace event;
  final Duration tripTime;

  DateTime get leaveAt => event.start.subtract(tripTime);
}

/// Where a trip can end, and the event there if it is from the calendar.
typedef _Destination = ({FoundPlace place, CalendarPlace? event});

/// Does what Kevin understood, with the app's own search and directions. So every
/// place, distance and time comes from the map, and none from Kevin.
class AskKevin {
  const AskKevin({
    required this.kevinApi,
    required this.searchApi,
    required this.routesApi,
    required this.myPlaces,
    required this.center,
    required this.myLocation,
  });

  final KevinApi kevinApi;
  final SearchApi searchApi;
  final RoutesApi routesApi;
  final MyPlaces myPlaces;

  /// The middle of the map, which the search looks around.
  final GeoPoint center;

  /// Null when the app doesn't know where the person is.
  final GeoPoint? myLocation;

  /// Returns the words of a recorded sentence. Throws like [ask].
  Future<String> hear(Uint8List sound) => kevinApi.hear(sound);

  /// Throws the same as the servers' calls.
  Future<KevinAnswer> ask(String sentence) async {
    final wish = await kevinApi.read(sentence);
    return switch (wish.job) {
      KevinJob.find => _find(wish),
      KevinJob.along => _findAlong(wish),
      KevinJob.go => _go(wish),
      KevinJob.leave => _leave(wish),
      KevinJob.open => _findOpen(wish),
      KevinJob.nothing => const KevinAnswer('I can only find places and plan trips here.'),
    };
  }

  /// Finds what another app's link names. Kevin isn't asked. Throws like [ask].
  Future<KevinAnswer> open(MapLink link) {
    if (!link.isTrip) return _find(KevinWish(job: KevinJob.find, what: link.words));
    return _go(KevinWish(job: KevinJob.go, destination: link.words, mode: link.mode));
  }

  static const _needsLocation = KevinAnswer(
    'I need to know where you are for that. Tap “Show where I am” first.',
  );

  Future<KevinAnswer> _find(KevinWish wish) async {
    final places = await searchApi.search(wish.what, myLocation ?? center);
    if (places.isEmpty) return KevinAnswer('I found nothing for “${wish.what}”.');
    return KevinAnswer(
      'This is what I found for “${wish.what}”.',
      choices: [for (final place in places) KevinChoice(place: place)],
    );
  }

  /// Shows the hours of what the person asked for, those with known hours first.
  Future<KevinAnswer> _findOpen(KevinWish wish) async {
    final places = await searchApi.search(wish.what, myLocation ?? center);
    if (places.isEmpty) return KevinAnswer('I found nothing for “${wish.what}”.');
    final withHours = places.where((place) => place.hours != null).toList();
    final withoutHours = places.where((place) => place.hours == null).toList();
    return KevinAnswer(
      withHours.isEmpty
          ? 'I don’t know when they are open. Tap one, and I can look it up on the web.'
          : 'These are the usual hours. Holidays can differ.',
      choices: [
        for (final place in [...withHours, ...withoutHours]) KevinChoice(place: place),
      ],
    );
  }

  Future<KevinAnswer> _go(KevinWish wish) async {
    final ends = await _findDestinations(wish.destination);
    if (ends.isEmpty) return KevinAnswer(_notFoundWords(wish.destination));
    final isInCalendar = ends.first.event != null;
    return KevinAnswer(
      isInCalendar ? 'This is in your calendar.' : 'Is this the right place?',
      choices: [
        for (final (:place, :event) in ends)
          KevinChoice(
            place: place,
            event: event,
            isTrip: true,
            mode: wish.mode ?? TravelMode.drive,
          ),
      ],
    );
  }

  Future<KevinAnswer> _leave(KevinWish wish) async {
    final start = myLocation;
    if (start == null) return _needsLocation;
    final events = await _findEvents(_withoutSmallWords(wish.destination));
    // An event for the whole day has no time to be there.
    final event = events.where((event) => !event.isAllDay).firstOrNull;
    if (event == null) {
      return const KevinAnswer('I found no event with a time and a place in your calendar.');
    }
    final mode = wish.mode ?? TravelMode.drive;
    final routes = await routesApi.findRoutes(start, event.place.point, mode);
    return KevinAnswer(
      '',
      choices: [KevinChoice(place: event.place, event: event, isTrip: true, mode: mode)],
      departure: Departure(event: event, tripTime: routes.first.duration),
    );
  }

  Future<KevinAnswer> _findAlong(KevinWish wish) async {
    final start = myLocation;
    if (start == null) return _needsLocation;
    if (wish.destination.isEmpty) {
      return KevinAnswer('Where are you going? Say it like “${wish.what} on the way home”.');
    }
    final ends = await _findDestinations(wish.destination);
    if (ends.isEmpty) return KevinAnswer(_notFoundWords(wish.destination));
    final destination = ends.first.place;
    final mode = wish.mode ?? TravelMode.drive;
    final routes = await routesApi.findRoutes(start, destination.point, mode);
    final route = routes.first;
    final points = routeAhead(route.points, start, double.infinity);
    final places = await searchApi.searchAlong(wish.what, points, mode);
    final way = 'on the way to ${destination.name}';
    if (places.isEmpty) return KevinAnswer('I found no “${wish.what}” $way.');
    return KevinAnswer(
      'This is $way.',
      destination: destination,
      choices: [
        for (final found in places)
          KevinChoice(
            place: found.place,
            addedTime: found.addedTime,
            isTrip: true,
            mode: mode,
            stop: AddedStop(
              name: found.place.name,
              point: found.place.point,
              metersFromEnd: (route.distanceKm - found.place.distanceKm) * 1000,
            ),
          ),
      ],
    );
  }

  /// Returns the places that the words can mean, the likely one first. Looks in
  /// the person's own places before all others, because "work" means theirs.
  Future<List<_Destination>> _findDestinations(String words) async {
    final wanted = _withoutSmallWords(words);
    for (final saved in myPlaces.saved) {
      if (_withoutSmallWords(saved.title) != wanted) continue;
      return [(place: saved.place.named(saved.title), event: null)];
    }
    // Some shop is called "Home", and that is never the one.
    if (_isLabel(wanted)) return const [];
    final event = (await _findEvents(wanted)).firstOrNull;
    final places = await searchApi.search(wanted, myLocation ?? center);
    return [
      if (event != null) (place: event.place, event: event),
      // The words can be a shop's name too, with an event there by chance.
      if (places.isNotEmpty && !_isAt(event, places.first)) (place: places.first, event: null),
    ];
  }

  /// Returns the person's coming events with these words, like "dentist".
  Future<List<CalendarPlace>> _findEvents(String words) async {
    try {
      return await kevinApi.findEvents(words, myLocation ?? center);
    } on ServerRefused {
      // An older server knows no calendar, and the map can still have the place.
      return const [];
    }
  }

  bool _isAt(CalendarPlace? event, FoundPlace place) =>
      event != null && event.place.point.isSameAs(place.point);

  String _notFoundWords(String destination) {
    if (_isLabel(_withoutSmallWords(destination))) {
      return "I don't know where that is yet. Find it on the map, tap Save and choose it there.";
    }
    return 'I can’t find “$destination” on the map.';
  }

  bool _isLabel(String words) => words == PlaceLabel.home.name || words == PlaceLabel.work.name;

  String _withoutSmallWords(String text) =>
      text.toLowerCase().replaceFirst(RegExp('^(my|the) '), '').trim();
}
