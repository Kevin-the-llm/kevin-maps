// The website's own copy of MapLibre GL JS must be the version that maplibre_gl
// is written against. After an upgrade of maplibre_gl this fails: put the new
// version and its checksum in tool/fetch_map_library.sh.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Finds a package's folder in the list that "flutter pub get" writes.
Uri _folderOf(String packageName) {
  final config = File('.dart_tool/package_config.json');
  final packages = (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
  final package = packages.firstWhere((entry) => (entry as Map)['name'] == packageName) as Map;
  return Uri.parse('${package['rootUri']}/');
}

void main() {
  test("the website's map library is the version that the package wants", () {
    final loader = File.fromUri(_folderOf('maplibre_gl_web').resolve('lib/src/js_loader.dart'));
    final wanted = RegExp(r"kMapLibreJsVersion = '([^']+)'").firstMatch(loader.readAsStringSync());
    final script = File('tool/fetch_map_library.sh').readAsStringSync();
    final fetched = RegExp(r'^version=(.+)$', multiLine: true).firstMatch(script);
    expect(fetched![1], wanted![1]);
  });
}
