import 'kept_values.dart';

/// A kind of road that a driver can avoid. The names are the ones that the
/// server knows.
enum RoadKind { tolls, highways }

/// The kinds of road that this person avoids, on every trip by car until they
/// change it. The car's screen uses it too.
class UnwantedRoads {
  UnwantedRoads(this._kept);

  final KeptValues _kept;
  static const _name = 'unwanted_roads';

  Set<RoadKind> _kinds = const {};

  Set<RoadKind> get kinds => _kinds;

  /// Reads the choice from the last time.
  Future<void> load() async {
    final names = (await _kept.read(_name) ?? '').split(',');
    _kinds = {
      for (final kind in RoadKind.values)
        if (names.contains(kind.name)) kind,
    };
  }

  Future<void> setAvoided(RoadKind kind, {required bool isAvoided}) async {
    _kinds = {..._kinds};
    if (isAvoided) {
      _kinds.add(kind);
    } else {
      _kinds.remove(kind);
    }
    await _kept.write(_name, [for (final kind in _kinds) kind.name].join(','));
  }
}
