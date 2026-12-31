#!/bin/sh
# platform: host-agnostic
# usage: sh build/fetch-gtest.sh CACHE DEST [PIN]
#   Fetch and unpack GoogleTest for the HotSpot test image only.
set -eu
[ "$#" -ge 2 ] && [ "$#" -le 3 ] || exit 2
here="$(cd "$(dirname "$0")/.." && pwd)"
. "$here/build/msc.sh"
. "$SHIPYARD/mavericks_fetch.sh"
pin=${3:-"$here/components/googletest/version"}
v="$(sed -n 's/^VERSION=//p' "$pin")"
sha="$(sed -n 's/^SHA256=//p' "$pin")"
case "$v" in ''|*[!0-9.]*) echo "bad GoogleTest version in $pin" >&2; exit 1 ;; esac
archive="googletest-$v.tar.gz"
shipyard_fetch_verified "https://codeload.github.com/google/googletest/tar.gz/refs/tags/v$v" \
    "$sha" "$1" "$archive" >&2 || { echo "GoogleTest fetch or checksum failed" >&2; exit 1; }
mkdir -p "$2"
tar -xzf "$1/$archive" --strip-components=1 -C "$2"
test -s "$2/googletest/include/gtest/gtest.h"
test -s "$2/googlemock/include/gmock/gmock.h"
