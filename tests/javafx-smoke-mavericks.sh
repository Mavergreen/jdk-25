#!/bin/sh
# platform: macOS-only -- runs only on Mac OS X 10.9, in an Aqua session, with binary-backports installed
#   usage: JAVAFX_SMOKE_IN=<dir> [JDK_HOME=<dir>] sh tests/javafx-smoke-mavericks.sh
#          Runs tests/javafx-smoke/HelloFX.java the three ways a developer gets JavaFX 25, each twice
#          (the second from binary-backports' cache), on JDK_HOME (default /usr/local/mavergreen/jdk25):
#            maven   --module-path of Maven Central's mac jars (IN/jars)
#            fat     one jar of those jars and HelloFX, on the class path
#            sdk     --module-path of Gluon's SDK (IN/openjfx-*_osx-x64_bin-sdk.zip), whose natives
#                    sit beside its jars and are not the Maven builds
#          Then once more as a Mac with no accelerated OpenGL meets it (the mavericks-vm guest is one):
#            no-gl   maven with Prism's order mtl,sw: 10.9 has no Metal, so binary-backports declines
#                    libprism_mtl and JavaFX falls back to its software pipeline
#          JAVAFX_SMOKE_IN (IN) is what scripts/fetch-javafx-smoke.sh fetched; unset, it skips. A run passes when java exits 0 having
#          shown the window; upstream's natives crash on 10.9, so a pass means binary-backports'
#          answers loaded. Prints the Prism pipeline each run used. 77 off 10.9.
set -eu
if [ -z "${JAVAFX_SMOKE_IN:-}" ]; then echo "SKIP javafx-smoke-mavericks: JAVAFX_SMOKE_IN is unset"; exit 77; fi
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP javafx-smoke-mavericks: this is not Mac OS X 10.9"; exit 77
fi
IN="$(cd "$JAVAFX_SMOKE_IN" && pwd -P)"
here="$(cd "$(dirname "$0")" && pwd)"
J="${JDK_HOME:-/usr/local/mavergreen/jdk25}"
fail() { echo "FAIL javafx-smoke-mavericks: $*" >&2; exit 1; }
[ -x "$J/bin/java" ] || fail "no $J/bin/java"
[ -x /usr/local/mavergreen/bin/binary-backports-resolve ] || fail "binary-backports is not installed (no /usr/local/mavergreen/bin/binary-backports-resolve)"
v="$(sed -n 's/^VERSION=//p' "$here/../components/javafx-smoke/version")"
# platform: binary-backports refuses a cache under a directory others can write unless it is sticky, and $TMPDIR is
#   not always sticky (one 10.9 host's is mode 777); /tmp on Mac OS X 10.9 is root's, mode 1777
T="$(mktemp -d /tmp/javafx-smoke.XXXXXX)"
T="$(cd "$T" && pwd -P)"
trap 'rm -rf "$T"' EXIT
trap 'exit 1' HUP INT TERM

mkdir -p "$T/out" "$T/fat" "$T/sdk" "$T/home"
"$J/bin/javac" -d "$T/out" --module-path "$IN/jars" --add-modules javafx.controls \
  "$here/javafx-smoke/HelloFX.java" "$here/javafx-smoke/Launcher.java" || fail "javac"
for j in "$IN"/jars/*.jar; do (cd "$T/fat" && unzip -q -o "$j" -x 'META-INF/*' 'module-info.class') || fail "unzip $j"; done
cp "$T"/out/*.class "$T/fat/"
"$J/bin/jar" --create --file "$T/hellofx-fat.jar" --main-class Launcher -C "$T/fat" . || fail "jar"
unzip -q "$IN"/openjfx-*_osx-x64_bin-sdk.zip -d "$T/sdk"
sdklib="$(ls -d "$T"/sdk/*/lib)"

# platform: Mac OS X 10.9 has no timeout(1); a stuck window must not hold the job until its own timeout
run_limited() {
  "$@" > "$T/run.out" 2>&1 &
  pid=$!
  ( sleep 180; kill -9 "$pid" 2>/dev/null ) &
  dog=$!
  rc=0; wait "$pid" || rc=$?
  kill "$dog" 2>/dev/null || true
  return "$rc"
}

failed=0
one() {
  name=$1; want=$2; shift 2
  rc=0; run_limited "$J/bin/java" -Duser.home="$T/home" -Dprism.verbose=true --enable-native-access=ALL-UNNAMED "$@" --quit || rc=$?
  pipe="$(sed -n 's/^Prism pipeline name = //p' "$T/run.out" | tail -1)"
  if [ "$rc" -eq 0 ] && grep -q "^shown: JavaFX $v" "$T/run.out" && case "$pipe" in *"$want"*) true ;; *) false ;; esac; then
    echo "ok $name (${pipe:-no pipeline named})"
  else
    echo "not ok $name: exit $rc"; tail -n 20 "$T/run.out"; failed=$((failed + 1))
  fi
}
for n in 1 2; do
  one "maven $n" Pipeline --module-path "$IN/jars" --add-modules javafx.controls -cp "$T/out" HelloFX
  one "fat $n" Pipeline -jar "$T/hellofx-fat.jar"
  one "sdk $n" Pipeline --module-path "$sdklib" --add-modules javafx.controls -cp "$T/out" HelloFX
done
one "no-gl" SWPipeline -Dprism.order=mtl,sw --module-path "$IN/jars" --add-modules javafx.controls -cp "$T/out" HelloFX
answers="$(find "$T/home/Library/Caches/Mavergreen/binary-backports" -name libglass.dylib 2>/dev/null | wc -l | tr -d ' ')"
[ "$answers" -ge 2 ] || { echo "not ok: binary-backports answered libglass for $answers of 2 sources (Maven's, the SDK's)"; failed=$((failed + 1)); }
[ "$failed" -eq 0 ] || fail "$failed of 8 checks"
echo "PASS: javafx-smoke-mavericks (7 runs, one without accelerated OpenGL; binary-backports answered both Maven's and the SDK's natives)"
