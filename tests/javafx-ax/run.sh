#!/bin/sh
# platform: macOS-only -- exercises JavaFX's AppKit accessibility surface in a Mavericks Aqua session
# usage: JAVAFX_SMOKE_IN=DIR [JDK_HOME=DIR] [FXAX_LIB=PATH] [FXAX_LOAD_COCOA=true] sh tests/javafx-ax/run.sh [--listen]
set -eu
case "$(uname -s)-$(uname -r)" in Darwin-13.*) ;; *) echo "SKIP FXAX needs 10.9"; exit 77 ;; esac
case "$#${1:-}" in 0|1--listen) ;; *) echo "usage: $0 [--listen]" >&2; exit 2 ;; esac
here="$(cd "$(dirname "$0")" && pwd)"
j="$(cd "${JDK_HOME:-/usr/local/mavergreen/jdk25}" && pwd)"
fx="$(cd "${JAVAFX_SMOKE_IN:?set JAVAFX_SMOKE_IN to the fetch-javafx-smoke.sh output}/jars" && pwd)"
tmp="$(mktemp -d /private/tmp/fxax.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
if [ "$#" = 0 ] && [ -n "${FXAX_LIB:-}" ]; then cp "$FXAX_LIB" "$tmp/FXAX.dylib"; fi
cd "$tmp"
export HOME="$tmp"
if [ "$#" = 0 ] && [ ! -f FXAX.dylib ]; then
    /usr/local/mavergreen/clang22/bin/clang -dynamiclib -framework AppKit -framework Foundation -lobjc \
        -I"$j/include" -I"$j/include/darwin" "$here/FXAX.m" -o FXAX.dylib
fi
"$j/bin/javac" --module-path "$fx" --add-modules javafx.controls -d . "$here/FXAX.java"
limit=90
if [ "$#" = 1 ]; then limit=0; fi
rc=0
/usr/bin/perl "$here/../lib/javafx-timeout.pl" "$limit" "$j/bin/java" -Dfxax.loadCocoa="${FXAX_LOAD_COCOA:-false}" -Duser.home="$tmp" --enable-native-access=ALL-UNNAMED,javafx.graphics \
    --module-path "$fx" --add-modules javafx.controls -cp . FXAX "$@" >run.log 2>&1 || rc=$?
if [ "$#" = 0 ]; then grep -q '^PASS FXAX ' run.log || rc=1; fi
cat run.log
exit "$rc"
