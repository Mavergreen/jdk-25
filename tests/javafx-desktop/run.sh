#!/bin/sh
# platform: macOS-only -- needs a disposable Mavericks guest logged in to Aqua
# usage: JAVAFX_DISPOSABLE_GUEST=1 JAVAFX_SMOKE_IN=DIR sh tests/javafx-desktop/run.sh
#   Replaces the system clipboard and moves and clicks the pointer.
set -eu
case "$(uname -s)-$(uname -r)-${JAVAFX_DISPOSABLE_GUEST:-0}" in
    Darwin-13.*-1) ;;
    *) echo "SKIP FXDesktop needs a disposable Mavericks guest"; exit 77 ;;
esac
here="$(cd "$(dirname "$0")" && pwd -P)"
jdk="$(cd "${JDK_HOME:-/usr/local/mavergreen/jdk25}" && pwd -P)"
fx="$(cd "${JAVAFX_SMOKE_IN:?set JAVAFX_SMOKE_IN}/jars" && pwd -P)"
tmp="$(mktemp -d /private/tmp/fx-desktop.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
pid=
trap 'if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; wait "$pid" || true; fi; exit 1' HUP INT TERM
if [ -n "${FXDESKTOP_LIB:-}" ]; then
    cp "$FXDESKTOP_LIB" "$tmp/FXDesktop.dylib"
else
    /usr/local/mavergreen/clang22/bin/clang -dynamiclib -framework AppKit -framework Foundation -lobjc \
        -I"$jdk/include" -I"$jdk/include/darwin" "$here/FXDesktop.m" -o "$tmp/FXDesktop.dylib"
fi
cd "$tmp"
export HOME="$tmp"
touch "space é.txt"
"$jdk/bin/javac" --module-path "$fx" --add-modules javafx.controls -d . "$here/FXDesktop.java"
result=0
for mode in UNIFIED EXTENDED write-url read-url write-file read-file drag-url drag-file; do
    rc=0
    preview=false
    if [ "$mode" = EXTENDED ]; then preview=true; fi
    /usr/bin/perl "$here/../lib/javafx-timeout.pl" 45 "$jdk/bin/java" -Djavafx.enablePreview="$preview" -Duser.home="$tmp" --module-path "$fx" --add-modules javafx.controls \
        --enable-native-access=ALL-UNNAMED,javafx.graphics -cp . FXDesktop "$mode" >"$mode.log" 2>&1 &
    pid=$!
    wait "$pid" || rc=$?
    pid=
    if [ "$rc" -ne 0 ] || ! grep -qx "PASS FXDesktop $mode" "$mode.log"; then
        cat "$mode.log"
        echo "FAIL FXDesktop $mode (exit $rc)" >&2
        case "$mode:$rc" in drag-*|*:124) exit 1 ;; esac
        result=1
    else
        grep -E 'FXDesktop|public\.(file-url|url)| output=| types=' "$mode.log"
    fi
done
exit "$result"
