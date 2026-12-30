import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/data/ask_kevin.dart';
import 'package:kevinmaps/data/demo_places_api.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/my_places.dart';
import 'package:kevinmaps/data/places_api.dart';
import 'package:kevinmaps/data/routes_api.dart';

const _here = GeoPoint(41.59, -93.61);
const _house = FoundPlace(
  name: '7 Oak Street',
  categoryName: '',
  address: '7 Oak Street',
  city: 'Ames',
  state: 'IA',
  point: GeoPoint(42.03, -93.63),
  distanceKm: 0,
  isAddress: true,
);

final _placeJson = _house.toJson();

/// Understands every sentence the same way.
class FixedKevinApi implements KevinApi {
  const FixedKevinApi(this.wish, {this.heard = '', this.events = const []});

  final KevinWish wish;
  final String heard;
  final List<CalendarPlace> events;

  @override
  Future<List<CalendarPlace>> findEvents(String words, GeoPoint center) async => events;

  @override
  Future<WebHours?> findHours(FoundPlace place) async => null;

  @override
  Future<String> hear(Uint8List sound) async => heard;

  @override
  Future<KevinWish> read(String sentence) async => wish;
}

Future<KevinAnswer> _ask(
  KevinWish wish, {
  MyPlaces? myPlaces,
  GeoPoint? myLocation = _here,
  List<CalendarPlace> events = const [],
}) {
  final askKevin = AskKevin(
    kevinApi: FixedKevinApi(wish, events: events),
    searchApi: const DemoSearchApi(),
    routesApi: const DemoRoutesApi(),
    myPlaces: myPlaces ?? MyPlaces(DemoPlacesApi()),
    center: downtownDesMoines,
    myLocation: myLocation,
  );
  return askKevin.ask('A sentence');
}

void main() {
  test('reads the form as the server sends it', () {
    final wish = KevinWish.fromJson({'do': 'along', 'what': 'gas', 'to': 'home', 'mode': 'walk'});
    expect((wish.job, wish.mode), (KevinJob.along, TravelMode.walk));
    final other = KevinWish.fromJson({'do': '', 'what': '', 'to': '', 'mode': ''});
    expect((other.job, other.mode), (KevinJob.nothing, null));
  });

  test('finds places, or says that there are none', () async {
    final answer = await _ask(const KevinWish(job: KevinJob.find, what: 'coffee'));
    expect(answer.choices, hasLength(2));
    expect(answer.choices.first.isTrip, isFalse);
    final nothing = await _ask(const KevinWish(job: KevinJob.find, what: 'zoo'));
    expect(nothing.words, 'I found nothing for “zoo”.');
  });

  test("home is the person's own, and never a shop with that name", () async {
    const wish = KevinWish(job: KevinJob.go, destination: 'My home', mode: TravelMode.cycle);
    expect((await _ask(wish)).choices, isEmpty);

    final myPlaces = MyPlaces(DemoPlacesApi());
    await myPlaces.save(_house, PlaceLabel.home);
    final [choice] = (await _ask(wish, myPlaces: myPlaces)).choices;
    expect((choice.place.name, choice.isTrip, choice.mode), ('Home', true, TravelMode.cycle));
    expect(choice.place.point, _house.point);
  });

  test('an event of the calendar comes before the map', () async {
    final event = CalendarPlace(place: _house.named('Bakery class'), start: DateTime(2027));
    const wish = KevinWish(job: KevinJob.go, destination: 'the bakery');
    final answer = await _ask(wish, events: [event]);
    expect(answer.words, 'This is in your calendar.');
    expect(
      [for (final choice in answer.choices) choice.place.name],
      ['Bakery class', 'The Corner Bakery House'],
    );
    expect(answer.choices.first.event, event);
    expect(answer.choices.last.event, isNull);
  });

  test("a saved place comes before the calendar", () async {
    final myPlaces = MyPlaces(DemoPlacesApi());
    await myPlaces.save(_house, PlaceLabel.home);
    final event = CalendarPlace(place: _house.named('Party'), start: DateTime(2027));
    const wish = KevinWish(job: KevinJob.go, destination: 'home');
    final [choice] = (await _ask(wish, myPlaces: myPlaces, events: [event])).choices;
    expect(choice.place.name, 'Home');
  });

  test('shows the places with known hours first', () async {
    const wish = KevinWish(job: KevinJob.open, what: 'coffee');
    final answer = await _ask(wish);
    expect(answer.choices.first.place.hours, isNotNull);
    expect(answer.choices.last.place.hours, isNull);
    expect(answer.words, contains('usual hours'));
    const unknown = KevinWish(job: KevinJob.open, what: 'bakery');
    expect((await _ask(unknown)).words, contains('I don’t know'));
  });

  test('says when to leave for an event', () async {
    final event = CalendarPlace(place: _house.named('Dentist'), start: DateTime(2027, 1, 2, 15));
    const wish = KevinWish(job: KevinJob.leave, destination: 'the dentist');
    final answer = await _ask(wish, events: [event]);
    final departure = answer.departure!;
    expect(departure.leaveAt.add(departure.tripTime), event.start);
    expect(answer.choices.single.isTrip, isTrue);
    expect((await _ask(wish)).words, contains('no event'));
    expect((await _ask(wish, events: [event], myLocation: null)).words, contains('where you are'));
    final wholeDay = CalendarPlace(place: _house, start: DateTime(2027), isAllDay: true);
    expect((await _ask(wish, events: [wholeDay])).departure, isNull);
    expect((await _ask(wish, events: [wholeDay, event])).departure!.event, event);
  });

  test('reads an event as the server sends it', () {
    final json = {'title': 'Dentist', 'start': '2027-01-02T21:00:00Z', 'place': _placeJson};
    final event = CalendarPlace.fromJson(json);
    expect((event.place.name, event.isAllDay), ('Dentist', false));
    expect(event.start.toUtc(), DateTime.utc(2027, 1, 2, 21));
    expect(event.place.whereText, '7 Oak Street, Ames, IA');
    expect(CalendarPlace.fromJson({...json, 'start': '2027-01-02'}).isAllDay, isTrue);
  });

  test('a stop on the way keeps the trip', () async {
    const wish = KevinWish(job: KevinJob.along, what: 'gas', destination: 'the bakery');
    final answer = await _ask(wish);
    expect(answer.destination!.name, 'The Corner Bakery House');
    final [choice] = answer.choices;
    expect(choice.stop!.name, 'Riverside Gas');
    expect(choice.addedTime, const Duration(minutes: 2));
  });

  test('a stop on the way needs both ends of the trip', () async {
    const withoutEnd = KevinWish(job: KevinJob.along, what: 'gas');
    expect((await _ask(withoutEnd)).words, contains('Where are you going?'));
    const wish = KevinWish(job: KevinJob.along, what: 'gas', destination: 'bakery');
    expect((await _ask(wish, myLocation: null)).words, contains('where you are'));
  });

  test('says when it is something else', () async {
    final answer = await _ask(const KevinWish(job: KevinJob.nothing));
    expect(answer.words, contains('only find places'));
    expect(answer.choices, isEmpty);
  });
}
