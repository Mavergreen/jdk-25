#!/bin/sh
# platform: host-agnostic -- runs the pinned boot JDK where it runs natively (x86_64 Linux, arm64 macOS 11+) or the installed Mavericks JDK on 10.9
# usage: sh tests/binary-backports-hook-test.sh
#   java.base's binary-backports hook (patches/0029) decides, per native library, whether to ask
#   /usr/local/mavergreen/bin/binary-backports-resolve for a 10.9-fixed copy (spec: .superpowers/specs/2026-12-09-native-refit-design.md).
#   Takes MavergreenBinaryBackports.java out of the patch (a new file, so its hunk is the whole file; that the
#   patch applies is tests/patches-apply-test.sh's job), compiles it and tests/java/BinaryBackportsHookTest.java
#   into java.base with any JDK 25, and runs the cases against stand-in resolvers. Exits 77 (skip) where
#   no JDK 25 runs, as tests/boot-jdk-test.sh does.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
fail() { echo "FAIL $*" >&2; exit 1; }
if [ ! -x /usr/local/mavergreen/jdk25/bin/java ] && [ "$(uname -s)/$(uname -m)" != Linux/x86_64 ]; then
  if [ "$(uname -s)" != Darwin ] || [ "$(uname -m)" != arm64 ] || [ "$(uname -r | cut -d. -f1)" -lt 20 ]; then
    echo "SKIP: the pinned boot JDKs run only on x86_64 Linux and arm64 macOS 11+ (or with /usr/local/mavergreen/jdk25 installed)"; exit 77
  fi
fi
. "$MAVERICKS_ROOT/build/toolchain.sh"
home="$(jdk_boot_jdk)" || fail "jdk_boot_jdk failed"
T="$(mktemp -d "${TMPDIR:-/tmp}/binary-backports-hook-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT

patch="$(ls "$MAVERICKS_ROOT"/patches/*-java-base-binary-backports-native-libraries.patch 2>/dev/null || true)"
src="$T/src/jdk/internal/loader"
mkdir -p "$src" "$T/out"
if [ -n "$patch" ]; then
  awk '/^\+\+\+ b\/.*\/MavergreenBinaryBackports\.java$/ { on = 1; next }
       on && /^@@/ { next }
       on && /^\+/ { print substr($0, 2); next }
       on { exit }' "$patch" > "$src/MavergreenBinaryBackports.java"
fi
cp "$MAVERICKS_ROOT/tests/java/BinaryBackportsHookTest.java" "$MAVERICKS_ROOT/tests/java/BinaryBackportsRecursionProbe.java" "$src/"
"$home/bin/javac" --patch-module "java.base=$T/src" -d "$T/out" "$src"/*.java > "$T/javac.out" 2>&1 \
  || { cat "$T/javac.out" >&2; fail "could not compile MavergreenBinaryBackports and BinaryBackportsHookTest"; }
# platform: Linux -- sun.jnu.encoding follows the locale there (UTF-8 on macOS always), and one case's path is not ASCII
[ "$(uname -s)" = Linux ] && { LC_ALL=C.UTF-8; export LC_ALL; }
rc=0
"$home/bin/java" --patch-module "java.base=$T/out" --add-exports java.base/jdk.internal.loader=ALL-UNNAMED \
  -m java.base/jdk.internal.loader.BinaryBackportsHookTest || rc=1
# spec: .superpowers/specs/2026-12-09-native-refit-design.md -- the hook never re-enters itself (BinaryBackportsRecursionProbe.java)
"$home/bin/java" --patch-module "java.base=$T/out" \
  -Djava.nio.file.spi.DefaultFileSystemProvider='jdk.internal.loader.BinaryBackportsRecursionProbe$Provider' \
  -m java.base/jdk.internal.loader.BinaryBackportsRecursionProbe || rc=1
exit "$rc"
