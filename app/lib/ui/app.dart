import 'package:kevin_sign_in/kevin_sign_in.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_links.dart';
import '../data/car_desk.dart';
import '../data/demo_places_api.dart';
import '../data/demo_routes_api.dart';
import '../data/demo_search_api.dart';
import '../data/http_places_api.dart';
import '../data/http_routes_api.dart';
import '../data/http_search_api.dart';
import '../data/kevin_api.dart';
import '../data/location_access.dart';
import '../data/maps_server.dart';
import '../data/parked_car.dart';
import '../data/phone_alarm.dart';
import '../data/phone_trip_guide.dart';
import '../data/place_sharing.dart';
import '../data/places_api.dart';
import '../data/routes_api.dart';
import '../data/search_api.dart';
import '../data/sentence_recorder.dart';
import '../data/sharing_api.dart';
import '../data/trip_guide.dart';
import '../data/trips.dart';
import '../data/unwanted_roads.dart';
import 'look.dart';
import 'map_screen.dart';
import 'map_view.dart';

/// How long a sign-out waits for the server to hear that the sharing ended.
const _longestGoodbye = Duration(seconds: 5);

const appTitle = 'Kevin Maps';

/// What the sign-in has to know about this app. Kevin's server lists the address
/// of this app's own server under the name in serviceName.
///
/// Sharing ends with each sign-out. It also ends before a sign-in, because the
/// next person has to choose for themselves.
///
/// Where the car is parked goes away at the same times.
SignInSettings makeSignInSettings({PlaceSharing? placeSharing, ParkedCar? parkedCar}) =>
    SignInSettings(
      appName: appTitle,
      serviceName: 'maps',
      prepareFor: (_) async {
        await parkedCar?.forget();
        await placeSharing?.forget();
      },
      deleteKept: () async {
        await parkedCar?.forget();
        await placeSharing?.stop().timeout(_longestGoodbye, onTimeout: () => null);
      },
    );

/// What the car's screen can use, or null while nobody is signed in.
CarServices? carServices(KevinSession? session, UnwantedRoads unwantedRoads) {
  final guide = phoneTripGuide(session?.serviceAddress);
  if (session == null || guide == null) return null;
  final server = MapsServer(session);
  return CarServices(
    places: HttpPlacesApi(server),
    search: HttpSearchApi(server),
    routes: HttpRoutesApi(server, unwantedRoads),
    guide: guide,
  );
}

/// The whole app: its theme, light and dark, and its first screen.
class KevinApp extends StatelessWidget {
  const KevinApp({
    super.key,
    required this.signIn,
    required this.trips,
    required this.unwantedRoads,
    this.placeSharing,
    this.buildMap = MapView.new,
    this.locationAccess = const DeviceLocationAccess(),
  });

  final KevinSignIn signIn;
  final Trips trips;
  final UnwantedRoads unwantedRoads;

  /// Null on the website.
  final PlaceSharing? placeSharing;

  /// Tests give their own map and permission.
  final BuildMap buildMap;
  final LocationAccess locationAccess;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      theme: mapsTheme(Brightness.light),
      darkTheme: mapsTheme(Brightness.dark),
      home: SignInGate(
        signIn: signIn,
        buildApp: (context, session) {
          final server = MapsServer(session);
          return _buildFirstScreen(
            HttpSearchApi(server),
            HttpRoutesApi(server, unwantedRoads),
            HttpPlacesApi(server),
            HttpKevinApi(server),
            HttpSharingApi(server),
            session.serviceAddress,
            tripGuide: phoneTripGuide(session.serviceAddress),
            recorder: phoneSentenceRecorder(),
            alarm: phoneAlarm(),
            links: phoneLinks(),
            placeSharing: placeSharing,
            parkedCar: trips.parkedCar,
            findSatelliteYear: () =>
                server.load('/v1/map/satellite', (answer) => answer['year'] as int?),
            unwantedRoads: unwantedRoads,
          );
        },
        buildDemo: (context) => _buildFirstScreen(
          const DemoSearchApi(),
          const DemoRoutesApi(),
          DemoPlacesApi(),
          const DemoKevinApi(),
          const DemoSharingApi(),
          null,
        ),
      ),
    );
  }

  Widget _buildFirstScreen(
    SearchApi api,
    RoutesApi routesApi,
    PlacesApi placesApi,
    KevinApi kevinApi,
    SharingApi sharingApi,
    String? serverAddress, {
    TripGuide? tripGuide,
    SentenceRecorder? recorder,
    PhoneAlarm? alarm,
    AppLinks? links,
    PlaceSharing? placeSharing,
    ParkedCar? parkedCar,
    Future<int?> Function()? findSatelliteYear,
    UnwantedRoads? unwantedRoads,
  }) {
    return MapScreen(
      api: api,
      routesApi: routesApi,
      placesApi: placesApi,
      kevinApi: kevinApi,
      sharingApi: sharingApi,
      serverAddress: serverAddress,
      trips: trips,
      tripGuide: tripGuide,
      recorder: recorder,
      alarm: alarm,
      links: links,
      placeSharing: placeSharing,
      parkedCar: parkedCar,
      findSatelliteYear: findSatelliteYear,
      unwantedRoads: unwantedRoads,
      buildMap: buildMap,
      locationAccess: locationAccess,
      onSignOut: (context) => askToSignOut(context, signIn),
    );
  }
}
