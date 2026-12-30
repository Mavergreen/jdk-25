#!/bin/sh
# platform: macOS-only -- manual JavaFX media and WebKit probes on 10.9 in Aqua
# usage: JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/javafx-optional/run.sh <sdk-lib-dir>
set -eu
case "$(uname -s)-$(uname -r)" in Darwin-13.*) ;; *) echo "SKIP needs OS X 10.9"; exit 77 ;; esac
[ "$#" = 1 ] || { echo "usage: $0 <sdk-lib-dir>" >&2; exit 2; }
lib="$(cd "$1" && pwd -P)"
here="$(cd "$(dirname "$0")" && pwd -P)"
jdk="$(cd "${JDK_HOME:-/usr/local/mavergreen/jdk25}" && pwd -P)"
tmp="$(mktemp -d /private/tmp/fx-optional.XXXXXX)"
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
cd "$tmp"
"$jdk/bin/javac" --module-path "$lib" --add-modules javafx.media,javafx.web -d "$tmp" "$here/OptionalFX.java"
result=0
for probe in media web; do
    access=javafx.graphics,javafx.media
    if [ "$probe" = web ]; then access=$access,javafx.web; fi
    mkdir "$tmp/$probe"
    cd "$tmp/$probe"
    status=0
    HOME="$PWD" /usr/bin/perl "$here/../lib/javafx-timeout.pl" 90 "$jdk/bin/java" -Duser.home="$PWD" --module-path "$lib" --add-modules "javafx.$probe" \
        -Djavafx.verbose=true --enable-native-access="$access" -cp "$tmp" OptionalFX "$probe" \
        >run.log 2>&1 || status=$?
    if [ "$status" = 0 ] && grep "^PASS $probe " run.log; then continue; fi
    cat run.log
    echo "FAIL $probe (exit $status)" >&2
    result=1
done
exit "$result"
