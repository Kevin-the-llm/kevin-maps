import 'dart:convert';

import 'package:flutter/services.dart';

/// Reads the map's style from the app's files. [isDark] picks the night colors.
///
/// [serverAddress] is where the tiles, letters and icons come from. The demo has
/// no server, so its map is only the color of the land.
Future<String> loadMapStyle({required bool isDark, required String? serverAddress}) async {
  final name = isDark ? 'dark' : 'light';
  final style = await rootBundle.loadString('assets/map/$name.json');
  if (serverAddress == null) return _withoutServer(style);
  return style.replaceAll('{server}', serverAddress);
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
