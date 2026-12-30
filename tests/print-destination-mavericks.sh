#!/bin/sh
# platform: macOS-only -- CPrinterJob needs Aqua
# usage: JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/print-destination-mavericks.sh
set -eu
case "$(uname -r)" in 13.*) ;; *) exit 77 ;; esac
[ -n "${JDK_HOME:-}" ] || exit 77
here="$(cd "$(dirname "$0")" && pwd)"
"$JDK_HOME/bin/java" --add-opens java.desktop/sun.lwawt.macosx=ALL-UNNAMED \
  --add-opens java.desktop/sun.print=ALL-UNNAMED "$here/java/PrintDestination.java"
