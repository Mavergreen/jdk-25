#!/bin/sh
# platform: macOS-only -- run on 10.9 with a native JDK, the three upstream archives and Maven access
# usage: see docs/GRADLE-KOTLIN.md for the pinned distributions and big-job command
set -eu
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP gradle-kotlin: requires Mac OS X 10.9"
  exit 77
fi
if [ -z "${GRADLE_HOME:-}" ] || [ -z "${KOTLIN_HOME:-}" ] || [ -z "${KOTLIN_REPL_HOME:-}" ]; then
  echo "SKIP gradle-kotlin: set GRADLE_HOME, KOTLIN_HOME and KOTLIN_REPL_HOME"
  exit 77
fi
export JAVA_HOME="${JDK_HOME:-/usr/local/mavergreen/jdk25}"
export PATH="$JAVA_HOME/bin:$PATH"
G="$(cd "$GRADLE_HOME" && pwd -P)/bin/gradle"
K="$(cd "$KOTLIN_HOME" && pwd -P)"
REPL="$(cd "$KOTLIN_REPL_HOME" && pwd -P)/bin/kotlinc"
T="$(mktemp -d /private/tmp/gradle-kotlin.XXXXXX)"
export GRADLE_USER_HOME="$T/gradle"
cleanup() {
  if [ -d "$GRADLE_USER_HOME/daemon" ]; then "$G" --stop || :; fi
  rm -rf "$T"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
cd "$T"
mkdir "$GRADLE_USER_HOME" user
cat >"$GRADLE_USER_HOME/gradle.properties" <<'PROPERTIES'
org.gradle.java.installations.auto-download=false
org.gradle.jvmargs=-Xmx1024m -XX:ActiveProcessorCount=2
org.gradle.workers.max=2
kotlin.compiler.execution.strategy=in-process
PROPERTIES
"$JAVA_HOME/bin/java" -version
"$K/bin/kotlinc" -version
echo 'fun main() { println(40 + 2) }' > Hello.kt
"$K/bin/kotlinc" Hello.kt -include-runtime -d hello.jar
[ "$("$JAVA_HOME/bin/java" -jar hello.jar)" = 42 ]
"$K/bin/kotlinr" -e 'println(40 + 2)' > expression.log
grep -qx '42' expression.log
"$JAVA_HOME/bin/java" -Duser.home="$T/user" --enable-native-access=ALL-UNNAMED \
  -Djna.nosys=true -cp "$K/lib/kotlin-compiler.jar" com.sun.jna.Native > jna.log
cat jna.log
grep -q 'Prefix: darwin-x86-64' jna.log
printf '40 + 2\n:quit\n' | "$REPL" -J-Duser.home="$T/user" -Xrepl > repl.log
grep 'kotlin.Int = 42' repl.log
echo "PASS Kotlin jar, expression, JNA and legacy REPL"

gradle_run() {
  log="$1"; shift
  "$G" --daemon --watch-fs --info --console=plain "$@" > "$log" 2>&1 || {
    tail -80 "$log" >&2
    exit 1
  }
  grep 'BUILD SUCCESSFUL' "$log"
}
for type in java kotlin; do
  case "$type" in
    java) dsl=groovy; source=java/sample/App.java ;;
    kotlin) dsl=kotlin; source=kotlin/sample/App.kt ;;
  esac
  mkdir "$T/$type"
  cd "$T/$type"
  gradle_run "$T/$type-init.log" init --type "$type-application" --project-name "demo-$type" \
    --package sample --dsl "$dsl" --java-version 25 --use-defaults --no-incubating
  gradle_run "$T/$type-build.log" build test run
  grep -Fx 'Hello World!' "$T/$type-build.log"
  grep -F 'tests="1" skipped="0" failures="0" errors="0"' app/build/test-results/test/TEST-sample.AppTest.xml
  grep -F 'File system watching is ' "$T/$type-build.log"
  # spec: docs/GRADLE-KOTLIN.md -- the daemon must notice edits even without file events.
  file="app/src/main/$source"
  sed 's/Hello World!/Hello again!/' "$file" > "$T/changed"
  mv "$T/changed" "$file"
  gradle_run "$T/$type-rerun.log" --offline run
  grep -Fx 'Hello again!' "$T/$type-rerun.log"
  for job in build rerun; do
    sed -n 's/.*daemon (pid: \([0-9][0-9]*\)).*/\1/p' "$T/$type-$job.log" > "$T/$job.pid"
    [ -s "$T/$job.pid" ]
  done
  cmp "$T/build.pid" "$T/rerun.pid"
  echo "PASS $type application ($dsl DSL), tests and offline edit in daemon $(cat "$T/build.pid")"
done
