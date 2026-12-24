#!/usr/bin/env bash
# Builds the website: the same app as the phone, for browsers.
#
#   scripts/build-web.sh [env file] [base path]
#
# The env file defaults to app/env/prod.example.json (public values only) and
# the base path to /loyabhagat/, where GitHub Pages serves this repository.
# The result is app/build/web. Needs Flutter, npm and python3.
set -euo pipefail
cd "$(dirname "$0")/../app"

env_file=${1:-env/prod.example.json}
base=${2:-/loyabhagat/}

flutter pub get
flutter build web --release --no-web-resources-cdn --no-wasm-dry-run \
  --base-href "$base" --dart-define-from-file="$env_file"

# The map library comes from the npm registry in the exact version the map
# plugin asks for, and is served with the site instead of from a public CDN.
plugin=$(python3 - <<'PY'
import json, urllib.parse
packages = json.load(open('.dart_tool/package_config.json'))['packages']
root = next(p['rootUri'] for p in packages if p['name'] == 'maplibre_gl_web')
print(urllib.parse.unquote(urllib.parse.urlparse(root).path))
PY
)
version=$(sed -n "s/^const kMapLibreJsVersion = '\(.*\)';$/\1/p" "$plugin/lib/src/js_loader.dart")
[ -n "$version" ] || { echo "Could not find the map library version in $plugin" >&2; exit 1; }
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
(cd "$tmp" && npm pack --silent "maplibre-gl@$version" >/dev/null && tar -xzf ./*.tgz)
mkdir -p build/web/maplibre
cp "$tmp"/package/dist/maplibre-gl{,-shared,-worker}.mjs "$tmp"/package/dist/maplibre-gl.css \
  "$tmp"/package/LICENSE.txt build/web/maplibre/

touch build/web/.nojekyll
echo "Built app/build/web with maplibre-gl $version"
