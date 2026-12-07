#!/bin/sh
# platform: host-agnostic
# usage: sh tests/link-opt-test.sh
#   build/link-opt/, which patches/0027 has every cross build copy in, is for the source
#   components/jdk/version pins: its source file's jdk-ref is that pin's REF@DIGEST, so an upstream
#   bump fails here until scripts/gen-link-opt.sh regenerates it on Mac OS X 10.9 (PORT.md ruling
#   R67). Its classlist is a Mac's: it lists sun/nio/fs/MacOSXFileSystem and BsdFileSystem and no
#   sun/nio/fs/Linux class, and was written on Mac OS X 10.9; the jli trace has [LF_RESOLVE] lines.
#   build/build-jdk.sh names it as MAVERGREEN_LINK_OPT_DIR and refuses a stale one.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"
fail() { echo "FAIL $*"; exit 1; }
lo="$MAVERICKS_ROOT/build/link-opt"
for f in classlist default_jli_trace.txt source; do [ -s "$lo/$f" ] || fail "build/link-opt/$f is missing or empty"; done
. "$MAVERICKS_ROOT/components/jdk/version"
got="$(sed -n 's/^jdk-ref=//p' "$lo/source")"
[ "$got" = "$REF@$DIGEST" ] \
  || fail "build/link-opt is for ${got:-nothing}, not $REF@$DIGEST: run sh scripts/gen-link-opt.sh IMAGE on Mac OS X 10.9 with an image built from the pin (JDK_LINK_OPT=bootstrap sh build/build-jdk.sh), and commit build/link-opt"
grep -q '^host=x86_64-macos10\.9' "$lo/source" || fail "build/link-opt was not written on Mac OS X 10.9: $(grep '^host=' "$lo/source")"
for c in sun/nio/fs/MacOSXFileSystem sun/nio/fs/BsdFileSystem; do
  grep -qx "$c" "$lo/classlist" || fail "build/link-opt/classlist lacks $c: it is not a Mac's"
done
if grep -q '^sun/nio/fs/Linux' "$lo/classlist"; then fail "build/link-opt/classlist lists Linux classes: $(grep '^sun/nio/fs/Linux' "$lo/classlist" | head -1)"; fi
grep -q '^\[LF_RESOLVE\]' "$lo/default_jli_trace.txt" || fail "build/link-opt/default_jli_trace.txt has no [LF_RESOLVE] line"
grep -q 'MAVERGREEN_LINK_OPT_DIR' "$MAVERICKS_ROOT/patches/0027-build-supplied-link-opt-data.patch" || fail "no patches/0027 hook reads MAVERGREEN_LINK_OPT_DIR"
grep -q 'MAVERGREEN_LINK_OPT_DIR="\$lo"' "$MAVERICKS_ROOT/build/build-jdk.sh" || fail "build/build-jdk.sh does not name build/link-opt as MAVERGREEN_LINK_OPT_DIR"
echo "PASS: link-opt ($REF, $(wc -l < "$lo/classlist" | tr -d ' ') classlist lines from Mac OS X 10.9)"
