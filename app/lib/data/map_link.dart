import 'models.dart';
import 'routes_api.dart';

/// Where another app wants to go: a point, or words like an address.
class MapLink {
  const MapLink({this.words = '', this.point, this.isTrip = false, this.mode = TravelMode.drive});

  /// An address or a name. With a [point], what is there.
  final String words;

  /// Null when only the words tell the place.
  final GeoPoint? point;

  /// Whether the person asked for directions, and not only for the place.
  final bool isTrip;
  final TravelMode mode;
}

/// A position, and sometimes a name for it, like "42.03,-93.63(Library)".
final _position = RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*(?:\((.*)\))?\s*$');

const _modes = {'w': TravelMode.walk, 'b': TravelMode.cycle};

/// Reads a link like "geo:0,0?q=1 Main St" or "google.navigation:q=1 Main St".
/// Any app can send one, so it returns null for all that it doesn't know.
MapLink? readMapLink(String link) {
  final colon = link.indexOf(':');
  final kind = link.substring(0, colon < 0 ? 0 : colon).toLowerCase();
  final rest = link.substring(colon + 1);
  final Map<String, String> values;
  try {
    values = Uri.splitQueryString(rest.substring(rest.indexOf('?') + 1));
  } on Object {
    // A "%" without a number after it. Dart answers with two kinds of errors.
    return null;
  }
  final wanted = (values['q'] ?? '').trim();
  if (kind == 'google.navigation') {
    return _readPlace(wanted, isTrip: true, mode: _modes[values['mode']] ?? TravelMode.drive);
  }
  if (kind != 'geo') return null;
  if (wanted.isNotEmpty) return _readPlace(wanted);
  return _readPlace(rest.split(RegExp('[?;]')).first);
}

MapLink? _readPlace(String text, {bool isTrip = false, TravelMode mode = TravelMode.drive}) {
  if (text.isEmpty) return null;
  final match = _position.firstMatch(text);
  if (match == null) return MapLink(words: text, isTrip: isTrip, mode: mode);
  final latitude = double.parse(match[1]!);
  final longitude = double.parse(match[2]!);
  if (latitude.abs() > 90 || longitude.abs() > 180) return null;
  return MapLink(
    words: match[3] ?? '',
    point: GeoPoint(latitude, longitude),
    isTrip: isTrip,
    mode: mode,
  );
}
