#!/bin/sh
# platform: macOS-only -- AppKit informal accessibility on 10.9, in this user's Aqua session
# usage: JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/accessibility-mavericks.sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
case "$(uname -r)" in 13.*) ;; *) echo "SKIP SwingAX needs OS X 10.9"; exit 77 ;; esac
[ -n "${JDK_HOME:-}" ] || { echo "SKIP SwingAX needs JDK_HOME"; exit 77; }
tmp="$(mktemp -d /private/tmp/swing-ax.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
if [ -z "${SWING_AX_LIB:-}" ]; then
    SWING_AX_LIB="$tmp/SwingAX.dylib"
    sh "$here/accessibility/build.sh" "$JDK_HOME" "$SWING_AX_LIB"
fi
set --
# spec: PORT.md R60 -- a locked screen prevents the test window from receiving focus.
if /usr/sbin/ioreg -n Root -d1 | tr '{}' '\n\n' | grep -F "\"kCGSSessionUserNameKey\"=\"$(id -un)\"" \
    | grep -F '"kCGSSessionOnConsoleKey"=Yes' | grep -qF '"CGSSessionScreenIsLocked"=Yes'; then
    set -- -Dswingax.locked=true
fi
"$JDK_HOME/bin/javac" -d "$tmp" "$here/accessibility/SwingAX.java"
"$JDK_HOME/bin/java" --enable-native-access=ALL-UNNAMED "$@" -cp "$tmp" SwingAX "$SWING_AX_LIB"
