import 'package:permission_handler/permission_handler.dart';

/// Whether the app may know where the person is. Tests give their own.
abstract interface class LocationAccess {
  /// Looks without asking the person.
  Future<bool> isAllowed();

  /// Asks the person, unless they already answered.
  Future<bool> ask();

  /// Whether the app may also know it while it is closed.
  Future<bool> isAlwaysAllowed();

  /// Opens Android's page where the person can allow it "all the time". Call
  /// [ask] first, because Android asks for one after the other.
  Future<bool> askAlways();
}

/// The permission that the phone or the browser keeps.
class DeviceLocationAccess implements LocationAccess {
  const DeviceLocationAccess();

  @override
  Future<bool> isAllowed() async => (await Permission.location.status).isGranted;

  @override
  Future<bool> ask() async => (await Permission.location.request()).isGranted;

  @override
  Future<bool> isAlwaysAllowed() async => (await Permission.locationAlways.status).isGranted;

  @override
  Future<bool> askAlways() async => (await Permission.locationAlways.request()).isGranted;
}
