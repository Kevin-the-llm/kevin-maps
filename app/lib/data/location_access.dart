import 'package:permission_handler/permission_handler.dart';

/// Whether the app may know where the person is. Tests give their own.
abstract interface class LocationAccess {
  /// Looks without asking the person.
  Future<bool> isAllowed();

  /// Asks the person, unless they already answered.
  Future<bool> ask();
}

/// The permission that the phone or the browser keeps.
class DeviceLocationAccess implements LocationAccess {
  const DeviceLocationAccess();

  @override
  Future<bool> isAllowed() async => (await Permission.location.status).isGranted;

  @override
  Future<bool> ask() async => (await Permission.location.request()).isGranted;
}
