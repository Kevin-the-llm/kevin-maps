import 'dart:convert';

import 'package:flutter/services.dart';

/// Reads the map's style from the app's files. [isDark] picks the night colors.
///
/// [serverAddress] is where the tiles, letters and icons come from. The demo has
/// no server, so its map is only the color of the land. With a [satelliteYear],
/// the photos of that year show in place of the ground.
Future<String> loadMapStyle({
  required bool isDark,
  required String? serverAddress,
  int? satelliteYear,
}) async {
  // Light names on dark edges are the ones that people can read on a photo.
  final name = isDark || satelliteYear != null ? 'dark' : 'light';
  var style = await rootBundle.loadString('assets/map/$name.json');
  if (serverAddress == null) return _withoutServer(style);
  if (satelliteYear != null) style = _withPhotos(style, satelliteYear);
  return style.replaceAll('{server}', serverAddress);
}

/// Puts the photos under the names and the roads, and drops what would hide them.
String _withPhotos(String style, int year) {
  final parts = jsonDecode(style) as Map<String, Object?>;
  final sources = parts['sources'] as Map<String, Object?>;
  sources['photos'] = {
    'type': 'raster',
    'tiles': ['{server}/v1/map/satellite/{z}/{x}/{y}'],
    'tileSize': 512,
    'minzoom': 5,
    'maxzoom': 16,
    // Iowa. The home has no photos of its neighbors.
    'bounds': [-96.8, 40.3, -90.0, 43.6],
    'attribution': '<a href="https://www.usgs.gov">Photos: USGS, $year</a>',
  };
  final layers = (parts['layers'] as List<Object?>).cast<Map<String, Object?>>();
  parts['layers'] = [
    // Outside of Iowa, the map's own ground stays.
    for (final layer in layers)
      if (_isGround(layer)) layer,
    {'id': 'photos', 'type': 'raster', 'source': 'photos'},
    for (final layer in layers)
      if (!_isGround(layer) && !_isRoadEdge(layer)) _forPhotos(layer),
  ];
  return jsonEncode(parts);
}

/// Whether a layer is land, water or a building, and no road or name.
bool _isGround(Map<String, Object?> layer) {
  final id = layer['id'] as String;
  return layer['type'] != 'symbol' && !id.startsWith('roads_') && !id.startsWith('boundaries');
}

bool _isRoadEdge(Map<String, Object?> layer) => (layer['id'] as String).contains('_casing');

/// Lets the photo show through the roads, and makes the names white.
Map<String, Object?> _forPhotos(Map<String, Object?> layer) {
  final id = layer['id'] as String;
  final changes = <String, Object?>{};
  if (id.startsWith('roads_') && layer['type'] == 'line') {
    changes['line-color'] = '#FFFFFF';
    changes['line-opacity'] = 0.25;
  }
  // The numbers of highways have a sign of their own around them.
  if (layer['type'] == 'symbol' && id != 'roads_shields') {
    changes['text-color'] = '#FFFFFF';
    changes['text-halo-color'] = '#000000';
    changes['text-halo-width'] = 1.5;
  }
  final paint = layer['paint'] as Map<String, Object?>? ?? const {};
  return {
    ...layer,
    'paint': {...paint, ...changes},
  };
}

/// Keeps the background layer and drops everything that would need the server.
String _withoutServer(String style) {
  final layers = (jsonDecode(style) as Map<String, Object?>)['layers'] as List<Object?>;
  final background = layers.firstWhere((layer) => (layer as Map)['type'] == 'background');
  return jsonEncode({
    'version': 8,
    'sources': <String, Object?>{},
    'layers': [background],
  });
}
