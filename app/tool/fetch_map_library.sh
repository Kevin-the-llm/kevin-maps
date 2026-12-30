#!/bin/sh
# Puts MapLibre GL JS into web/maplibre/, so the web build serves it from this
# host itself. The page's CSP blocks the CDN that maplibre_gl would load it from.
#
# Run before "flutter build web" (from app/):
#   tool/fetch_map_library.sh && flutter build web --no-web-resources-cdn
#
# The version has to be the kMapLibreJsVersion of the maplibre_gl_web package in
# pubspec.lock. test/platform/map_library_test.dart checks that.
set -eu
cd "$(dirname "$0")/.."
version=6.16.0
sha256=1504a18021fc6d9329a9dc7c949525822c8ae5e2fe3e3751df9262a13af5de4b
destination=web/maplibre
download_folder=$(mktemp -d)
trap 'rm -rf "$download_folder"' EXIT

archive="$download_folder/maplibre-gl.tgz"
curl -fsSL --retry 3 -o "$archive" "https://registry.npmjs.org/maplibre-gl/-/maplibre-gl-$version.tgz"
echo "$sha256  $archive" | sha256sum -c - >&2
tar -xzf "$archive" -C "$download_folder"

mkdir -p "$destination"
for file in maplibre-gl.mjs maplibre-gl-worker.mjs maplibre-gl.css; do
  cp "$download_folder/package/dist/$file" "$destination/$file"
done
cp "$download_folder/package/LICENSE.txt" "$destination/LICENSE.txt"
echo "MapLibre GL JS $version ready in $destination"
