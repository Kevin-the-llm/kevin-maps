import 'models.dart';

const _stepsPerDegree = 1e6;

/// Reads the text that Valhalla packs a road's shape in. It has the steps from
/// point to point, latitude first, in millionths of a degree.
/// The format: https://developers.google.com/maps/documentation/utilities/polylinealgorithm
List<GeoPoint> decodePolyline(String text) {
  final steps = _readNumbers(text);
  final points = <GeoPoint>[];
  var latitude = 0;
  var longitude = 0;
  for (var index = 0; index + 1 < steps.length; index += 2) {
    latitude += steps[index];
    longitude += steps[index + 1];
    points.add(GeoPoint(latitude / _stepsPerDegree, longitude / _stepsPerDegree));
  }
  return points;
}

/// Each letter holds 5 bits of a number, the lowest first, and a sixth bit that
/// says whether more follow.
List<int> _readNumbers(String text) {
  final numbers = <int>[];
  var number = 0;
  var place = 1;
  for (final letter in text.codeUnits) {
    final bits = letter - 63;
    // Not a shift: on the web that would cut the number to 32 bits.
    number += (bits % 32) * place;
    place *= 32;
    if (bits < 32) {
      numbers.add(_withSign(number));
      number = 0;
      place = 1;
    }
  }
  return numbers;
}

/// An odd number stands for a negative one.
int _withSign(int number) => number.isOdd ? -(number + 1) ~/ 2 : number ~/ 2;

/// Packs points the way that [decodePolyline] reads them.
String encodePolyline(List<GeoPoint> points) {
  final text = StringBuffer();
  var latitude = 0;
  var longitude = 0;
  for (final point in points) {
    final nextLatitude = (point.latitude * _stepsPerDegree).round();
    final nextLongitude = (point.longitude * _stepsPerDegree).round();
    _writeNumber(text, nextLatitude - latitude);
    _writeNumber(text, nextLongitude - longitude);
    latitude = nextLatitude;
    longitude = nextLongitude;
  }
  return text.toString();
}

void _writeNumber(StringBuffer text, int step) {
  var number = step < 0 ? -step * 2 - 1 : step * 2;
  while (number >= 32) {
    text.writeCharCode(number % 32 + 32 + 63);
    number ~/= 32;
  }
  text.writeCharCode(number + 63);
}
