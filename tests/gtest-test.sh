#!/bin/sh
# platform: host-agnostic
# usage: sh tests/gtest-test.sh
set -eu
here="$(cd "$(dirname "$0")/.." && pwd)"
. "$here/build/msc.sh"
t="$(mktemp -d "${TMPDIR:-/tmp}/jdk-gtest.XXXXXX")"
trap 'rm -rf "$t"' EXIT
cache="$t/cache"
mkdir -p "$cache" "$t/googletest-1.2.3/googletest/include/gtest" "$t/googletest-1.2.3/googlemock/include/gmock"
echo header >"$t/googletest-1.2.3/googletest/include/gtest/gtest.h"
echo header >"$t/googletest-1.2.3/googlemock/include/gmock/gmock.h"
tgz="$cache/googletest-1.2.3.tar.gz"
tar -czf "$tgz" -C "$t" googletest-1.2.3
printf 'VERSION=1.2.3\nSHA256=%s\n' "$(shasum -a 256 "$tgz" | cut -d' ' -f1)" >"$t/pin"
get() { sh "$here/build/fetch-gtest.sh" "$cache" "$t/tree" "$t/pin"; }
get
test -s "$t/tree/googletest/include/gtest/gtest.h"
test -s "$t/tree/googlemock/include/gmock/gmock.h"
echo corrupted >>"$tgz"
if get >"$t/log" 2>&1; then echo "FAIL gtest accepted a changed archive"; exit 1; fi
grep -i 'mismatch\|failed\|checksum' "$t/log" >/dev/null || { cat "$t/log"; exit 1; }
echo "PASS gtest extracts the verified archive and refuses a changed cache"
