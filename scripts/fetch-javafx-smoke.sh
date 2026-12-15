#!/bin/sh
# platform: host-agnostic -- runs on the CI runner, before the 10.9 guest starts, so the guest needs no network
#   usage: sh scripts/fetch-javafx-smoke.sh DIR
#          Fetches, verified against components/javafx-smoke/version, what tests/javafx-smoke-mavericks.sh
#          runs HelloFX with: Maven Central's javafx-base, -graphics and -controls mac jars into DIR/jars,
#          and Gluon's Mac x64 SDK zip into DIR. Test only: none of it ships.
set -eu
[ "$#" -eq 1 ] && [ -n "$1" ] || { echo "usage: sh $0 DIR" >&2; exit 2; }
here="$(cd "$(dirname "$0")/.." && pwd)"
[ -n "${SHIPYARD_SCRIPTS:-}" ] || { echo "fetch-javafx-smoke: SHIPYARD_SCRIPTS is unset" >&2; exit 1; }
. "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
pin() { sed -n "s/^$1=//p" "$here/components/javafx-smoke/version"; }
v="$(pin VERSION)"
mkdir -p "$1/jars"
for m in base graphics controls; do
  up="$(echo "$m" | tr '[:lower:]' '[:upper:]')"
  shipyard_fetch_verified "https://repo1.maven.org/maven2/org/openjfx/javafx-$m/$v/javafx-$m-$v-mac.jar" \
    "$(pin "${up}_SHA256")" "$1/jars" "javafx-$m-$v-mac.jar" >&2
done
shipyard_fetch_verified "https://download2.gluonhq.com/openjfx/$v/openjfx-${v}_osx-x64_bin-sdk.zip" \
  "$(pin SDK_SHA256)" "$1" "openjfx-${v}_osx-x64_bin-sdk.zip" >&2
