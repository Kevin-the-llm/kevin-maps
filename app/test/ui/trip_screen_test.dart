import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:kevinmaps/data/demo_routes_api.dart';
import 'package:kevinmaps/data/demo_search_api.dart';
import 'package:kevinmaps/data/kevin_api.dart';
import 'package:kevinmaps/data/models.dart';
import 'package:kevinmaps/data/ongoing_trip.dart';
import 'package:kevinmaps/data/places_on_trip.dart';
import 'package:kevinmaps/data/road_news.dart';
import 'package:kevinmaps/data/routes_api.dart';
import 'package:kevinmaps/data/search_api.dart';
import 'package:kevinmaps/data/sharing_api.dart';
import 'package:kevinmaps/data/trip_guide.dart';
import 'package:kevinmaps/data/trip_voice.dart';
import 'package:kevinmaps/data/trips.dart';
import 'package:kevinmaps/ui/map_view.dart';
import 'package:kevinmaps/ui/road_event_sign.dart';
import 'package:kevinmaps/ui/speed_sign.dart';
import 'package:kevinmaps/ui/trip_gate.dart';
import 'package:kevinmaps/ui/trip_screen.dart';
import 'package:kevinmaps/ui/turn_banner.dart';
import 'package:material_ui/material_ui.dart';

import '../data/ask_kevin_test.dart' show FixedKevinApi;
import '../data/route_from_here_test.dart' show onEast4thStreet, readShortRoute;
import 'fake_guide.dart';
import 'fake_map.dart';
import 'fake_recorder.dart';

const _here = GeoPoint(41.59, -93.61);
const _dentist = TripEnd(name: 'Dentist', point: GeoPoint(41.6, -93.7));

/// Counts the questions, and answers like the demo or fails.
class CountingRoutesApi implements RoutesApi {
  CountingRoutesApi([this.problem]);

  final Exception? problem;
  int questions = 0;

  /// Holds the answers back until it ends.
  Future<void> wait = Future.value();
  List<GeoPoint> lastVia = const [];

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    TravelMode mode, {
    List<GeoPoint> via = const [],
  }) async {
    questions++;
    lastVia = via;
    await wait;
    final problem = this.problem;
    if (problem != null) throw problem;
    return const DemoRoutesApi().findRoutes(start, destination, mode);
  }

  @override
  Future<RoadNews> findNews(_, _) async => const RoadNews();
}

RoadEvent _event(RoadEventKind kind, String road, {double kmAhead = 3}) {
  return RoadEvent(id: road, kind: kind, road: road, summary: '', point: _here, kmAhead: kmAhead);
}

/// Has news about the route that the person drives, and finds one other route.
class NewsRoutesApi implements RoutesApi {
  NewsRoutesApi(this.drivenEvents, {this.freshEvents = const []});

  final List<RoadEvent> drivenEvents;
  final List<RoadEvent> freshEvents;
  int questions = 0;

  @override
  Future<RoadNews> findNews(_, _) async => RoadNews(isKnown: true, events: drivenEvents);

  @override
  Future<List<TripRoute>> findRoutes(
    GeoPoint start,
    GeoPoint destination,
    _, {
    List<GeoPoint> via = const [],
  }) async {
    questions++;
    return [
      TripRoute(
        duration: const Duration(minutes: 9),
        distanceKm: 13.2,
        roads: 'Oak Street',
        points: [start, destination],
        news: RoadNews(isKnown: true, events: freshEvents),
      ),
    ];
  }
}

/// Answers like the demo until the connection is gone.
class LosingSearchApi extends DemoSearchApi {
  bool isConnected = true;

  @override
  Future<List<PlaceAhead>> searchAlong(String text, List<GeoPoint> route, TravelMode mode) async {
    if (!isConnected) throw const NotHome();
    if (text != gasWords) return const [];
    final places = await super.searchAlong(text, route, mode);
    return [for (final found in places) found.withDistance(3)];
  }
}

TripUpdate _going({
  bool isOffRoute = false,
  int stopsLeft = 1,
  double metersLeft = 13200,
  GeoPoint position = _here,
  double? heading = 90,
  double? metersPerSecond,
  List<Lane> lanes = const [],
}) {
  return TripUpdate(
    phase: TripPhase.going,
    position: position,
    heading: heading,
    metersPerSecond: metersPerSecond,
    isOffRoute: isOffRoute,
    stopsLeft: stopsLeft,
    metersToTurn: 80,
    metersLeft: metersLeft,
    lanes: lanes,
    timeLeft: const Duration(minutes: 17),
    turn: const Turn(text: 'East 6th Street', type: 'TURN', direction: 'LEFT'),
    turnAfter: const Turn(text: 'Grand Avenue', type: 'TURN', direction: 'RIGHT'),
  );
}

Future<String?> _openTrip(
  WidgetTester tester,
  FakeTripGuide guide, {
  RoutesApi? routesApi,
  TripRoute? route,
  List<TripRoute> otherRoutes = const [],
  SearchApi searchApi = const DemoSearchApi(),
  TripVoice? voice,
  SharingApi sharingApi = const DemoSharingApi(),
}) async {
  addTearDown(guide.sent.close);
  final routes = await const DemoRoutesApi().findRoutes(_here, _dentist.point, TravelMode.drive);
  final trip = OngoingTrip(
    guide: guide,
    searchApi: searchApi,
    routesApi: routesApi ?? CountingRoutesApi(),
    route: route ?? routes.first,
    otherRoutes: otherRoutes,
    destination: _dentist,
    mode: TravelMode.drive,
  );
  final trips = Trips();
  await tester.pumpWidget(
    MaterialApp(
      home: TripGate(
        trips: trips,
        buildTrip: (trip) => TripScreen(
          trip: trip,
          serverAddress: null,
          sharingApi: sharingApi,
          voice: voice,
          buildMap: FakeMap.new,
          onEnd: trips.end,
        ),
        child: const Scaffold(body: Text('The map')),
      ),
    ),
  );
  final problem = await trips.start(trip);
  await tester.pumpAndSettle();
  return problem;
}

Future<void> _send(WidgetTester tester, FakeTripGuide guide, TripUpdate update) async {
  guide.sent.add(update);
  await tester.pump();
  await tester.pump();
}

/// Says a sentence during a trip. Kevin understands it as [wish].
Future<FakeTripGuide> _say(
  WidgetTester tester,
  String sentence, {
  KevinWish wish = const KevinWish(job: KevinJob.nothing),
}) async {
  final guide = FakeTripGuide();
  final recorder = FakeRecorder();
  final voice = TripVoice(
    recorder: recorder,
    kevinApi: FixedKevinApi(wish, heard: sentence),
  );
  await _openTrip(tester, guide, voice: voice);
  await _send(tester, guide, _going());
  await tester.tap(find.byTooltip('Say it to Kevin'));
  await tester.pump();
  expect(find.text("I'm listening."), findsOneWidget);
  expect(guide.isMuted, isTrue);
  recorder.hear(Uint8List(44));
  await tester.pumpAndSettle();
  return guide;
}

FakeMap _map(WidgetTester tester) => tester.widget<FakeMap>(find.byType(FakeMap));

void main() {
  testWidgets('a tap on the next turn lists the turns still to come', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide, route: readShortRoute());
    await _send(tester, guide, _going(metersLeft: 300));
    await tester.tap(find.byType(TurnBanner));
    await tester.pump();
    expect(find.text('Drive west on East Walnut Street.'), findsNothing);
    expect(find.text('Turn left onto East 4th Street.'), findsOneWidget);
    expect(find.byTooltip('Search along the route'), findsNothing);

    await _send(tester, guide, _going(metersLeft: 20));
    expect(find.text('Turn left onto East 4th Street.'), findsNothing);
    expect(find.text('You have arrived at your destination.'), findsOneWidget);
    await tester.tap(find.byTooltip('Close the turns'));
    await tester.pump();
    expect(find.text('End'), findsOneWidget);
  });

  testWidgets('shows the speed limit of this part of the road', (tester) async {
    final guide = FakeTripGuide();
    const route = TripRoute(
      duration: Duration(minutes: 17),
      distanceKm: 13.2,
      roads: '',
      points: [_here, _here],
      json: {
        'speed_limits': [
          {'meters_from_end': 13200, 'mph': 35},
          {'meters_from_end': 12200, 'mph': null},
          {'meters_from_end': 11200, 'mph': 55},
        ],
      },
    );
    await _openTrip(tester, guide, route: route);
    await _send(tester, guide, _going(metersPerSecond: 15.5));
    expect(find.bySemanticsLabel('Speed limit 35'), findsOneWidget);
    expect(find.text('35'), findsNWidgets(2));

    await _send(tester, guide, _going(metersLeft: 12000, metersPerSecond: 15.5));
    expect(find.textContaining('LIMIT'), findsNothing);
    expect(find.text('35'), findsOneWidget);
    await _send(tester, guide, _going(metersLeft: 11000));
    expect(find.text('55'), findsOneWidget);
    expect(find.text('mph'), findsNothing);
    await _send(tester, guide, _going(metersLeft: 11000, isOffRoute: true));
    expect(find.text('55'), findsNothing);
  });

  testWidgets('shows which lanes to take', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    expect(find.bySemanticsLabel('Lane to take'), findsNothing);
    const lanes = [
      Lane(leadsToTurn: false, direction: 'STRAIGHT'),
      Lane(leadsToTurn: true, direction: 'SLIGHT_RIGHT'),
      Lane(leadsToTurn: true, direction: 'SLIGHT_RIGHT'),
    ];
    await _send(tester, guide, _going(lanes: lanes));
    expect(find.byIcon(Icons.turn_slight_right), findsNWidgets(2));
    expect(find.byIcon(Icons.straight), findsOneWidget);
  });

  testWidgets('warns only when they go clearly too fast', (tester) async {
    Future<Color?> showSpeed(double metersPerSecond) async {
      await tester.pumpWidget(
        MaterialApp(home: SpeedSign(limit: 55, metersPerSecond: metersPerSecond)),
      );
      return tester.widget<Material>(find.byType(Material).last).color;
    }

    // 59 and 63 miles per hour.
    final usualColor = await showSpeed(26.4);
    final warningColor = await showSpeed(28.2);
    final colors = Theme.of(tester.element(find.byType(SpeedSign))).colorScheme;
    expect(usualColor, isNot(colors.error));
    expect(warningColor, colors.error);
  });

  test('reads an update as the phone writes it', () {
    final update = TripUpdate.fromMap({
      'phase': 'going',
      'latitude': 41.59,
      'longitude': -93.61,
      'heading': null,
      'metersPerSecond': 15.5,
      'isOffRoute': false,
      'metersToTurn': 80.0,
      'metersLeft': 13200.0,
      'secondsLeft': 1020.4,
      'stopsLeft': 1,
      'turn': {'text': 'East 6th Street', 'type': 'TURN', 'direction': 'LEFT'},
      'lanes': [
        {'leadsToTurn': false, 'direction': 'straight'},
        {'leadsToTurn': true, 'direction': 'slight right'},
      ],
      'turnAfter': null,
    });
    expect(update.timeLeft, const Duration(minutes: 17));
    expect(update.heading, isNull);
    expect(update.metersPerSecond, 15.5);
    expect([for (final lane in update.lanes) lane.leadsToTurn], [false, true]);
    expect(update.lanes.last.direction, 'SLIGHT_RIGHT');
    expect(update.turn?.direction, 'LEFT');
    expect(update.turnAfter, isNull);
    expect(TripUpdate.fromMap({'phase': 'stopped'}).position, isNull);
  });

  testWidgets('shows the next turn and what is left', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, const TripUpdate(phase: TripPhase.stopped));
    expect(find.text('Starting the trip'), findsOneWidget);

    await _send(tester, guide, _going());
    expect(find.text('250 ft'), findsOneWidget);
    expect(find.text('East 6th Street'), findsOneWidget);
    expect(find.text('Grand Avenue'), findsOneWidget);
    expect(find.text('17 min, 8.2 mi'), findsOneWidget);
    expect((_map(tester).move! as MoveWithPerson).heading, 90);

    await tester.tap(find.byTooltip('Mute the voice'));
    expect(guide.isMuted, isTrue);
  });

  testWidgets('the map draws the route again only when it changes', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    final drawnRoutes = _map(tester).routes;
    await _send(tester, guide, _going());
    expect(_map(tester).routes, same(drawnRoutes));

    await _send(tester, guide, _going(isOffRoute: true));
    expect(_map(tester).routes, isNot(same(drawnRoutes)));
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('goes around a road that closed during the trip', (tester) async {
    final guide = FakeTripGuide();
    // The other route never met the closure, so its own news say nothing of it.
    final api = NewsRoutesApi([_event(RoadEventKind.closed, 'US 63')]);
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going(metersLeft: 3200));
    await tester.pump(timeBetweenRoadNews);
    await tester.pumpAndSettle();
    expect(guide.newRoutes.single.roads, 'Oak Street');
    expect(find.text('US 63 is closed ahead. This way goes around it.'), findsOneWidget);
    expect(find.byType(RoadEventSign), findsNothing);
  });

  testWidgets('stays on the route when no way goes around the closure', (tester) async {
    final guide = FakeTripGuide();
    final closure = _event(RoadEventKind.closed, 'US 63');
    final api = NewsRoutesApi([closure], freshEvents: [closure]);
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going(metersLeft: 3200));
    await tester.pump(timeBetweenRoadNews);
    await tester.pumpAndSettle();
    expect(guide.newRoutes, isEmpty);
    expect(find.byType(RoadEventSign), findsOneWidget);
  });

  testWidgets('shows what newly happens ahead, and nothing behind', (tester) async {
    final guide = FakeTripGuide();
    final api = NewsRoutesApi([
      _event(RoadEventKind.closed, 'IA 5', kmAhead: 0.1),
      _event(RoadEventKind.crash, 'I-29'),
    ]);
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going(metersLeft: 3000));
    expect(find.byType(RoadEventSign), findsNothing);
    await tester.pump(timeBetweenRoadNews);
    await tester.pumpAndSettle();
    expect(api.questions, 0);
    expect(find.text('Crash on I-29, 1.7 mi'), findsOneWidget);
    expect(_map(tester).routes.single.news.events.last.road, 'I-29');
  });

  testWidgets('a hand on the map stops following until asked again', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    await tester.drag(find.byType(FakeMap), const Offset(0, 100));
    await tester.pump();
    final moveBefore = _map(tester).move;
    await _send(tester, guide, _going(position: onEast4thStreet));
    expect(_map(tester).move, same(moveBefore));
    // The arrow still goes on.
    expect(_map(tester).tripPlace!.point, onEast4thStreet);

    await tester.tap(find.byTooltip('Follow me again'));
    await tester.pump();
    expect(_map(tester).move, isNot(same(moveBefore)));
  });

  testWidgets('a tap on the map does not stop following', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    await tester.tap(find.byType(FakeMap));
    await _send(tester, guide, _going(position: onEast4thStreet));
    expect(find.byTooltip('Follow me again'), findsNothing);
    expect((_map(tester).move! as MoveWithPerson).point, onEast4thStreet);
  });

  testWidgets('the arrow keeps its direction while the person stands still', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    await _send(tester, guide, _going(heading: null));
    expect(_map(tester).isOnTrip, isTrue);
    expect(_map(tester).tripPlace!.heading, 90);
  });

  testWidgets('off the route it gets a new one, and does not ask too often', (tester) async {
    final guide = FakeTripGuide();
    final api = CountingRoutesApi();
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going(isOffRoute: true));
    await _send(tester, guide, _going(isOffRoute: true));
    expect(api.questions, 1);
    expect(guide.newRoutes, hasLength(1));

    await tester.pump(timeBetweenNewRoutes);
    await _send(tester, guide, _going(isOffRoute: true));
    expect(api.questions, 2);
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('without a connection it goes on with a saved route', (tester) async {
    final guide = FakeTripGuide();
    final savedRoute = readShortRoute();
    await _openTrip(
      tester,
      guide,
      routesApi: CountingRoutesApi(const NotHome()),
      otherRoutes: [savedRoute],
    );
    expect(guide.savedRoutes, hasLength(2));
    expect(guide.savedRoutes.last, savedRoute);

    await _send(tester, guide, _going(isOffRoute: true, position: onEast4thStreet, heading: 165));
    expect(guide.newRoutes.single.steps, savedRoute.steps.sublist(1));
    expect(find.textContaining('so no new route'), findsNothing);
    expect(find.text('No connection. This is another way there.'), findsOneWidget);
    // Saving again would delete the map that is on the phone.
    expect(guide.savedRoutes, hasLength(2));
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('back on the road ahead without a connection, the trip goes on', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(
      tester,
      guide,
      route: readShortRoute(),
      routesApi: CountingRoutesApi(const NotHome()),
    );
    final backOnRoute = _going(isOffRoute: true, position: onEast4thStreet, heading: 165);
    await _send(tester, guide, backOnRoute);
    expect(guide.newRoutes, hasLength(1));
    expect(find.textContaining('No connection'), findsNothing);
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('a traffic jam ahead makes the arrival later', (tester) async {
    final guide = FakeTripGuide();
    const jam = RoadEvent(
      id: 'slow-1',
      kind: RoadEventKind.slow,
      road: 'I-235',
      summary: '',
      point: _here,
      kmAhead: 3,
      addedTime: Duration(minutes: 8),
      kmLong: 2,
    );
    await _openTrip(tester, guide, routesApi: NewsRoutesApi([jam]));
    await _send(tester, guide, _going());
    expect(find.textContaining('17 min, '), findsOneWidget);
    await tester.pump(timeBetweenRoadNews);
    await tester.pump();
    expect(find.textContaining('25 min, '), findsOneWidget);
  });

  testWidgets('off the route without a connection it invents no turn', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide, routesApi: CountingRoutesApi(const NotHome()));
    await _send(tester, guide, _going(isOffRoute: true));
    expect(find.textContaining('No connection, so no new route.'), findsOneWidget);
    expect(find.byType(TurnBanner), findsNothing);
    expect(guide.newRoutes, isEmpty);

    await _send(tester, guide, _going());
    expect(find.byType(TurnBanner), findsOneWidget);
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('a login that ended does not end the trip', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide, routesApi: CountingRoutesApi(const SignInAgain()));
    await _send(tester, guide, _going(isOffRoute: true));
    expect(find.byType(TripScreen), findsOneWidget);
    expect(find.textContaining('Your login ended'), findsOneWidget);
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('one tap adds a stop, and a new route keeps it until it is passed', (tester) async {
    final guide = FakeTripGuide();
    final api = CountingRoutesApi();
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going());
    await tester.tap(find.byTooltip('Search along the route'));
    await tester.pump();
    await tester.tap(find.text('Gas'));
    await tester.pumpAndSettle();
    expect(_map(tester).choices, hasLength(1));
    expect(find.text('+2 min'), findsOneWidget);

    await tester.tap(find.text('Riverside Gas'));
    await tester.pumpAndSettle();
    expect(guide.newRoutes, hasLength(1));
    expect(api.lastVia, hasLength(1));
    expect(_map(tester).choices, isEmpty);

    await _send(tester, guide, _going(isOffRoute: true, stopsLeft: 2));
    expect(api.lastVia, hasLength(1));
    await tester.pump(timeBetweenNewRoutes);
    await _send(tester, guide, _going(isOffRoute: true));
    expect(api.lastVia, isEmpty);
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('a spoken search shows places to tap', (tester) async {
    const wish = KevinWish(job: KevinJob.find, what: gasWords);
    final guide = await _say(tester, 'Find me some gas.', wish: wish);
    expect(find.text('Riverside Gas'), findsOneWidget);
    expect(guide.isMuted, isFalse);
  });

  testWidgets('mute works without Kevin', (tester) async {
    final guide = await _say(tester, 'Mute.');
    expect(guide.isMuted, isTrue);
    expect(find.byTooltip('Turn the voice on'), findsOneWidget);
  });

  testWidgets('stop ends the trip', (tester) async {
    await _say(tester, 'Hey Kevin, stop!');
    expect(find.text('The map'), findsOneWidget);
  });

  testWidgets('says what the driver can ask when Kevin has no job', (tester) async {
    final guide = await _say(tester, 'Tell me a joke.');
    expect(find.textContaining('You can say'), findsOneWidget);
    expect(find.byTooltip('Say it to Kevin'), findsOneWidget);
    expect(guide.isMuted, isFalse);
  });

  testWidgets('closing the microphone turns it off and the voice on', (tester) async {
    final guide = FakeTripGuide();
    final recorder = FakeRecorder();
    const kevinApi = FixedKevinApi(KevinWish(job: KevinJob.nothing));
    final voice = TripVoice(recorder: recorder, kevinApi: kevinApi);
    await _openTrip(tester, guide, voice: voice);
    await _send(tester, guide, _going());
    await tester.tap(find.byTooltip('Say it to Kevin'));
    await tester.pump();
    await tester.tap(find.byTooltip('Close the microphone'));
    await tester.pump();
    expect(recorder.isStopped, isTrue);
    recorder.hear(null);
    await tester.pump();
    expect(guide.isMuted, isFalse);
  });

  testWidgets('a stop added while a new route is on its way is not lost', (tester) async {
    final guide = FakeTripGuide();
    final slowAnswer = Completer<void>();
    final api = CountingRoutesApi()..wait = slowAnswer.future;
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going(isOffRoute: true));
    await tester.tap(find.byTooltip('Search along the route'));
    await tester.pump();
    await tester.tap(find.text('Gas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riverside Gas'));
    await tester.pump();
    expect(api.questions, 1);

    slowAnswer.complete();
    await tester.pumpAndSettle();
    expect(guide.newRoutes, hasLength(2));
    expect(api.lastVia, hasLength(1));
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('a stop passed while a new route is on its way does not come back', (tester) async {
    final guide = FakeTripGuide();
    final api = CountingRoutesApi();
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going());
    await tester.tap(find.byTooltip('Search along the route'));
    await tester.pump();
    await tester.tap(find.text('Gas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riverside Gas'));
    await tester.pumpAndSettle();

    final slowAnswer = Completer<void>();
    api.wait = slowAnswer.future;
    await _send(tester, guide, _going(isOffRoute: true, stopsLeft: 2));
    expect(api.lastVia, hasLength(1));
    await _send(tester, guide, _going());
    slowAnswer.complete();
    await tester.pumpAndSettle();
    expect(api.lastVia, isEmpty);
    expect(guide.newRoutes, hasLength(2));
    await tester.pump(timeBetweenNewRoutes);
  });

  testWidgets('an added stop can be taken back', (tester) async {
    final guide = FakeTripGuide();
    final api = CountingRoutesApi();
    await _openTrip(tester, guide, routesApi: api);
    await _send(tester, guide, _going());
    await tester.tap(find.byTooltip('Search along the route'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'riverside');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riverside Gas'));
    await tester.pumpAndSettle();
    await _send(tester, guide, _going(stopsLeft: 2));
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(guide.newRoutes, hasLength(2));
    expect(api.lastVia, isEmpty);
  });

  testWidgets('without a connection it still finds gas, and shows where it is', (tester) async {
    final guide = FakeTripGuide();
    final searchApi = LosingSearchApi();
    final routesApi = CountingRoutesApi(const NotHome());
    await _openTrip(tester, guide, routesApi: routesApi, searchApi: searchApi);
    await _send(tester, guide, _going());
    searchApi.isConnected = false;
    await tester.tap(find.byTooltip('Search along the route'));
    await tester.pump();
    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);

    await tester.tap(find.text('Gas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riverside Gas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Riverside Gas stays on the map.'), findsOneWidget);
    expect(_map(tester).choices, hasLength(1));
    expect(guide.newRoutes, isEmpty);
  });

  testWidgets('says when the person is there, and stays until they close it', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    await _send(tester, guide, const TripUpdate(phase: TripPhase.arrived));
    await _send(tester, guide, const TripUpdate(phase: TripPhase.stopped));
    expect(guide.isStopped, isTrue);
    expect(find.text('You have arrived'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('The map'), findsOneWidget);
  });

  testWidgets('ending the trip in its notification closes the screen', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await _send(tester, guide, _going());
    await _send(tester, guide, const TripUpdate(phase: TripPhase.stopped));
    await tester.pumpAndSettle();
    expect(find.byType(TripScreen), findsNothing);
  });

  testWidgets('a new trip takes the place of the one before', (tester) async {
    final firstGuide = FakeTripGuide();
    final trips = Trips();
    final route = (await const DemoRoutesApi().findRoutes(
      _here,
      _dentist.point,
      TravelMode.drive,
    )).first;
    OngoingTrip makeTrip(FakeTripGuide guide, String destination) {
      addTearDown(guide.sent.close);
      return OngoingTrip(
        guide: guide,
        searchApi: const DemoSearchApi(),
        routesApi: const DemoRoutesApi(),
        route: route,
        destination: TripEnd(name: destination, point: _dentist.point),
        mode: TravelMode.drive,
      );
    }

    // The car started it before the phone's app opened.
    await trips.start(makeTrip(firstGuide, 'Bakery'));
    await tester.pumpWidget(
      MaterialApp(
        home: TripGate(
          trips: trips,
          buildTrip: (trip) => Scaffold(body: Text(trip.destination.name)),
          child: const Scaffold(body: Text('The map')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bakery'), findsOneWidget);

    await trips.start(makeTrip(FakeTripGuide(), 'Dentist'));
    await tester.pumpAndSettle();
    expect(firstGuide.isStopped, isTrue);
    expect(find.text('Dentist'), findsOneWidget);
    trips.end();
    await tester.pumpAndSettle();
    expect(find.text('The map'), findsOneWidget);
  });

  testWidgets('the back gesture asks first', (tester) async {
    final guide = FakeTripGuide();
    await _openTrip(tester, guide);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('End the trip?'), findsOneWidget);
    await tester.tap(find.text('Go on'));
    await tester.pumpAndSettle();
    expect(find.byType(TripScreen), findsOneWidget);
    expect(guide.isStopped, isFalse);
  });

  testWidgets('says why a trip cannot start', (tester) async {
    final guide = FakeTripGuide()
      ..startProblem = PlatformException(code: 'no_location', message: 'location is off');
    expect(await _openTrip(tester, guide), "Can't start the trip: location is off.");
    expect(find.byType(TripScreen), findsNothing);
  });
}
