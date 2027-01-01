import 'package:kevinmaps/data/kept_values.dart';

/// Keeps the values as long as the test runs.
class MemoryKeptValues implements KeptValues {
  final values = <String, String>{};

  @override
  Future<String?> read(String name) async => values[name];

  @override
  Future<void> write(String name, String value) async => values[name] = value;

  @override
  Future<void> remove(String name) async => values.remove(name);
}
