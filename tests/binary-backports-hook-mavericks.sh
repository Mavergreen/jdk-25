#!/bin/sh
# platform: macOS-only -- runs only on Mac OS X 10.9; needs sudo to place a stand-in resolver
# usage: JDK_HOME=<dir> sh tests/binary-backports-hook-mavericks.sh
#   JDK_HOME's java offers a library loaded from outside the JDK to /usr/local/mavergreen/bin/binary-backports-resolve
#   and loads its answer (patches/0029, PORT.md ruling R69). Installs a root-owned stand-in resolver
#   there with sudo -n, putting back whatever was there on exit. The original is a copy of JDK_HOME's
#   libj2pcsc and the answer a copy of its libj2gss: both need only libSystem, so they load from any
#   directory, and tests/java/BinaryBackportsSmoke.java tells them apart by an exported symbol. Cases:
#     JNI, stand-in answers   -> fixed      FFM, stand-in answers -> fixed
#     JNI, stand-in exits 3   -> orig       JNI, no resolver      -> orig
#     JNI, -Dmavergreen.binaryBackports=false with the answering stand-in -> orig
#     JNI and FFM, stand-in answers a file dyld cannot load    -> orig (the original is tried next)
#   Exit 0 when all pass, 1 when one fails, 2 on bad usage or no sudo -n, 77 off Mac OS X 10.9 or with
#   JDK_HOME unset.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
if [ -z "${JDK_HOME:-}" ]; then echo "SKIP binary-backports-hook-mavericks: JDK_HOME is unset"; exit 77; fi
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP binary-backports-hook-mavericks: this is not Mac OS X 10.9"; exit 77
fi
[ -x "$JDK_HOME/bin/java" ] || { echo "binary-backports-hook-mavericks: no $JDK_HOME/bin/java" >&2; exit 2; }
sudo -n true 2>/dev/null || { echo "binary-backports-hook-mavericks: needs sudo -n to place the stand-in resolver" >&2; exit 2; }

resolver=/usr/local/mavergreen/bin/binary-backports-resolve
T="$(mktemp -d "${TMPDIR:-/tmp}/binary-backports-hook-mavericks.XXXXXX")"
T="$(cd "$T" && pwd -P)"
if [ -e "$resolver" ] || [ -L "$resolver" ]; then
  sudo -n mv "$resolver" "$T/resolver.saved"
fi
cleanup() {
  sudo -n rm -f "$resolver"
  if [ -e "$T/resolver.saved" ] || [ -L "$T/resolver.saved" ]; then sudo -n mv "$T/resolver.saved" "$resolver"; fi
  rm -rf "$T"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

mkdir -p "$T/orig" "$T/fixed"
cp "$JDK_HOME/lib/libj2pcsc.dylib" "$T/orig/libfixture.dylib"
cp "$JDK_HOME/lib/libj2gss.dylib" "$T/fixed/libfixture.dylib"
mkdir -p "$T/broken"; echo 'not a Mach-O file' > "$T/broken/libfixture.dylib"

stand_in() {
  printf '#!/bin/sh\n%s\n' "$1" > "$T/stand-in"
  sudo -n install -o root -g wheel -m 755 "$T/stand-in" "$resolver"
}
failed=0
expect() {
  want="$1"; what="$2"; opt="$3"; mode="$4"
  got="$("$JDK_HOME/bin/java" --enable-native-access=ALL-UNNAMED $opt "$here/java/BinaryBackportsSmoke.java" "$mode" "$T/orig/libfixture.dylib" 2>"$T/err" | tail -1)" || true
  if [ "$got" = "$want" ]; then
    echo "ok $what"
  else
    echo "not ok $what: got '$got', want '$want'"; sed 's/^/    | /' "$T/err"; failed=$((failed + 1))
  fi
}

stand_in "echo '$T/fixed/libfixture.dylib'"
expect fixed "JNI, stand-in answers" "" jni
expect fixed "FFM, stand-in answers" "" ffm
expect orig "JNI, -Dmavergreen.binaryBackports=false" -Dmavergreen.binaryBackports=false jni
stand_in "echo '$T/broken/libfixture.dylib'"
expect orig "JNI, stand-in answers a file that will not load" "" jni
expect orig "FFM, stand-in answers a file that will not load" "" ffm
stand_in "exit 3"
expect orig "JNI, stand-in exits 3" "" jni
sudo -n rm -f "$resolver"
expect orig "JNI, no resolver" "" jni

if [ "$failed" -ne 0 ]; then echo "FAIL binary-backports-hook-mavericks: $failed of 7 cases" >&2; exit 1; fi
echo "PASS: binary-backports-hook-mavericks (7 cases)"
