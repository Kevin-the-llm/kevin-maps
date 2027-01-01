import 'package:shared_preferences/shared_preferences.dart';

/// Keeps small texts on this phone or in this browser. Tests give their own.
abstract interface class KeptValues {
  /// Returns null when nothing is kept under [name].
  Future<String?> read(String name);
  Future<void> write(String name, String value);
  Future<void> remove(String name);
}

/// Keeps them in the app's own settings file, which no other app can read and
/// no backup holds.
class DeviceKeptValues implements KeptValues {
  final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read(String name) => _preferences.getString(name);

  @override
  Future<void> write(String name, String value) => _preferences.setString(name, value);

  @override
  Future<void> remove(String name) => _preferences.remove(name);
}
