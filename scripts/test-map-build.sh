#!/bin/sh
# Runs the map build's tests in the image that scripts/build-images.sh made,
# because the server's own image has none of the build's libraries.
#   scripts/test-map-build.sh VERSION
set -e
cd "$(dirname "$0")/.."

repository_name="${GITHUB_REPOSITORY:-kevin-the-llm/kevin-app-local}"
image="ghcr.io/kevin-the-llm/${repository_name#*/}-build:$1"

docker run --rm --volume "$PWD/server/tests:/app/tests:ro" "$image" \
    python -m unittest tests.test_monthly tests.test_osm_places
