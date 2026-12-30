#!/bin/sh
# platform: host-agnostic -- links the guest probe using the same cross or native compiler as the JDK
# usage: sh tests/accessibility/build.sh JDK_HOME OUTPUT_DYLIB
set -eu
[ "$#" = 2 ] || { echo "usage: $0 JDK_HOME OUTPUT_DYLIB" >&2; exit 2; }
MAVERICKS_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; export MAVERICKS_ROOT
. "$MAVERICKS_ROOT/build/toolchain.sh"
jdk_toolchain
# shellcheck disable=SC2086
$CC -dynamiclib -framework AppKit -framework Foundation -lobjc -I"$1/include" -I"$1/include/darwin" \
  "$MAVERICKS_ROOT/tests/accessibility/SwingAX.m" -o "$2"
