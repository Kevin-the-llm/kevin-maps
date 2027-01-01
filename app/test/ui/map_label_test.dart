import 'package:flutter_test/flutter_test.dart';
import 'package:kevinmaps/ui/map_view.dart';

Map<String, Object?> _feature(Map<String, Object?> properties) => {
  'type': 'Feature',
  'geometry': {
    'type': 'Point',
    'coordinates': [-93.63, 42.03],
  },
  'properties': properties,
};

void main() {
  test('reads the name and the place of a label', () {
    final label = readMapLabel(_feature({'kind': 'library', 'name': 'Ames Library'}))!;
    expect(label.name, 'Ames Library');
    expect(label.point.latitude, 42.03);
  });

  test('a bench has no name to show', () {
    expect(readMapLabel(_feature({'kind': 'bench'})), isNull);
    expect(readMapLabel(null), isNull);
  });
}
