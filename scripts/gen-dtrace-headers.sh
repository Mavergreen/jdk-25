#!/bin/sh
# platform: macOS-only -- runs Mac OS X 10.9's own /usr/sbin/dtrace -h
#   usage: sh scripts/gen-dtrace-headers.sh
#          Writes build/dtrace/hotspot.h, hotspot_jni.h and hs_private.h, the headers hotspot's
#          DTrace probes compile against, as make/hotspot/gensrc/GensrcDtrace.gmk makes them on a
#          macosx target: each src/hotspot/os/posix/dtrace/*.d of the pinned, patched source,
#          preprocessed by 10.9's /usr/bin/clang with -D_LP64 -x c and the pinned 10.9 SDK, then
#          /usr/sbin/dtrace -h. build/dtrace/sources.sha256 records the SHA-256 of each .d it
#          read, which build/build-jdk.sh (jdk_dtrace_check) holds the source to before a Linux
#          build uses the headers. Run it when that check fails, and commit build/dtrace/.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
die() { echo "gen-dtrace-headers: $*" >&2; exit 1; }
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  die "this is not Mac OS X 10.9: the headers come from its own dtrace"
fi
[ -x /usr/sbin/dtrace ] || die "no /usr/sbin/dtrace"
. "$MAVERICKS_ROOT/build/toolchain.sh"
[ -x /usr/bin/clang ] || die "no /usr/bin/clang (the Command Line Tools)"
sdk="$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh")" || die "fetch_sdk.sh failed"
mkdir -p "$(jdk_build_root)" && w="$(mktemp -d "$(jdk_build_root)/gen-dtrace.XXXXXX")" || die "could not make a work directory"
trap 'rm -rf "$w"' EXIT
sh "$MAVERICKS_ROOT/build/fetch-jdk.sh" "$w/src" > /dev/null || die "build/fetch-jdk.sh failed"
sh "$SHIPYARD_SCRIPTS/apply_patches.sh" "$w/src" "$MAVERICKS_ROOT/patches" > /dev/null || die "apply_patches.sh failed"
d="$w/src/src/hotspot/os/posix/dtrace"
out="$MAVERICKS_ROOT/build/dtrace"
mkdir -p "$out"
: > "$w/sums"
for f in "$d"/*.d; do
  n="$(basename "$f" .d)"
  # spec: make/hotspot/gensrc/GensrcDtrace.gmk -- $(CPP) $(DTRACE_CPP_FLAGS) $(SYSROOT_CFLAGS) on a macosx
  #       target, then $(DTRACE) -h -o $@ -s, DTRACE_FLAGS being empty
  #       (preprocessing a .d file expands its macros only, so the Command Line Tools' clang serves)
  /usr/bin/clang -E -D_LP64 -x c -isysroot "$sdk" "$f" > "$w/$n.h.d" || die "could not preprocess $n.d"
  /usr/sbin/dtrace -h -o "$w/$n.h" -s "$w/$n.h.d" || die "dtrace -h failed on $n.d"
  cp "$w/$n.h" "$out/$n.h"
  printf '%s  %s\n' "$(shasum -a 256 "$f" | cut -d' ' -f1)" "$n.d" >> "$w/sums"
done
cp "$w/sums" "$out/sources.sha256"
echo "gen-dtrace-headers: wrote $(wc -l < "$out/sources.sha256" | tr -d ' ') headers to $out"
