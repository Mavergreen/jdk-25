#!/bin/sh
# platform: macOS-only -- runs only on Mac OS X 10.9: installs the pkg with sudo installer and runs it
#   usage: JDK_VERSION=<FULL> [PREVIOUS_PKG=<path>] sh tests/smoke-mavericks.sh PKG
#          The on-target acceptance for build/package-pkg.sh's jdk-<FULL>.pkg, run on the 10.9 box (it
#          changes the system: it installs over /usr/local/mavergreen/jdk25 and
#          /Library/Java/JavaVirtualMachines/mavergreen-jdk25.jdk). In order:
#            upgrade leg: with a tag in components/previous-release/version, installs that release's
#              pkg from PREVIOUS_PKG (default: previous/jdk-<tag>.pkg beside PKG, where CI's runner put
#              it with scripts/fetch-previous-release.sh, so this guest needs no gh or token), checks its
#              manifest version is the tag, plants a stale file in its .jdk bundle, then installs PKG
#              over it and checks the stale file is gone, the manifest version and
#              /usr/libexec/java_home -v 25; a missing pkg, one named for another tag or one whose
#              manifest says another version fails; only `none` prints "skip upgrade: no previous release
#              pinned" and installs PKG alone, and an unreadable, empty or malformed pin fails;
#            the manifest version is JDK_VERSION, and the postinstall wrote lib/server/classes.jsa;
#            the installed keytool -list -cacerts holds the ca-certs-roots that the build-info-jdk25.txt
#              beside PKG records, ISRG Root X1 among them;
#            JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/smoke-runtime.sh --network, where 77 is a
#              failure: on this box the JDK must run;
#            JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/zgc-reserve-mavericks.sh, ZGC started 400 times;
#            JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/binary-backports-hook-mavericks.sh, a JNI and an FFM load
#              take a stand-in binary-backports-resolve's answer (PORT.md ruling R69);
#            JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/smoke-gui.sh, headful under a console login;
#              its 77 (no window server, as in the mavericks-vm guest) is reported and passes;
#            java-25 -version and javac-25 -version from /usr/local/mavergreen/bin;
#            /usr/libexec/java_home -v 25 is the .jdk's Contents/Home, and /usr/bin/java -version
#              reports the installed version;
#            tests/smoke-usr-bin.sh: java_home -V, /usr/bin/java, javac and jar, jshell from java_home -v 25,
#              JAVA_HOME=$(java_home -v 25) /usr/bin/java, and Jar Launcher (skipped without a window
#              server), with no Apple "install Java" prompt or installer process; 77 is a failure;
#            the integration probe: java_home -V, java_home -v 25, /usr/bin/java -version,
#              JAVA_HOME=... /usr/bin/javac -version and JAVA_VERSION=1.6 /usr/bin/java -version (Apple's
#              Java 6, where it is installed), each command, exit status and output appended to
#              $SMOKE_OUT/integration-probe.log (default: the current directory). It records, and
#              asserts nothing yet.
#          Exit 0 when every assertion passes, 1 naming the first that fails, 2 on bad usage, 77 off
#          Mac OS X 10.9 or given neither PKG nor JDK_VERSION (run-repo-tests runs it bare).
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"
prefix=/usr/local/mavergreen/jdk25
home=/Library/Java/JavaVirtualMachines/mavergreen-jdk25.jdk/Contents/Home
farm=/usr/local/mavergreen/bin
fail() { echo "FAIL $*" >&2; exit 1; }

if [ "$#" -eq 0 ] && [ -z "${JDK_VERSION:-}" ]; then
  echo "SKIP smoke-mavericks: no pkg given (usage: JDK_VERSION=<FULL> sh $0 PKG)"; exit 77
fi
[ "$#" -eq 1 ] && [ -n "${JDK_VERSION:-}" ] || { echo "usage: JDK_VERSION=<FULL> sh $0 PKG" >&2; exit 2; }
pkg="$1"
[ -f "$pkg" ] || { echo "smoke-mavericks: no such pkg: $pkg" >&2; exit 2; }
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP smoke-mavericks: this is not Mac OS X 10.9"; exit 77
fi
out="${SMOKE_OUT:-$(pwd)}"
probe="$out/integration-probe.log"
work="$(mktemp -d "${TMPDIR:-/tmp}/smoke-mavericks.XXXXXX")"
trap 'rm -rf "$work"' EXIT

install_pkg() {
  echo "== sudo installer -pkg $1 -target /"
  sudo installer -pkg "$1" -target / || fail "installer refused $1"
}
installed_version() { /usr/libexec/PlistBuddy -c 'Print :version' "$prefix/mavergreen.plist" 2>/dev/null || true; }

# spec: PORT.md ruling R52 -- the leg runs once the pin names a released tag, and says it skipped
#       only while the pin reads none
. "$here/lib/previous-release.sh"
prev="$(previous_release_tag "$MAVERICKS_ROOT")" || fail "the upgrade leg cannot read its pin"
case "$prev" in
  none)
    echo "skip upgrade: no previous release pinned"
    install_pkg "$pkg" ;;
  *)
    ppkg="${PREVIOUS_PKG:-$(dirname "$pkg")/previous/jdk-$prev.pkg}"
    [ -f "$ppkg" ] || fail "the upgrade leg has no previous pkg at $ppkg (CI fetches it with scripts/fetch-previous-release.sh)"
    [ "$(basename "$ppkg")" = "jdk-$prev.pkg" ] || fail "the previous pkg $ppkg is not jdk-$prev.pkg, the pinned $prev"
    install_pkg "$ppkg"
    [ "$(installed_version)" = "$prev" ] || fail "after installing $prev the manifest says $(installed_version)"
    stale=/Library/Java/JavaVirtualMachines/mavergreen-jdk25.jdk/Contents/MacOS/stale
    sudo touch "$stale" || fail "could not plant $stale"
    install_pkg "$pkg"
    [ ! -e "$stale" ] || fail "the upgrade's preinstall left $stale: it must clear the installed .jdk bundle whole"
    [ "$(installed_version)" = "$JDK_VERSION" ] || fail "the upgrade from $prev left version $(installed_version), not $JDK_VERSION"
    jh="$(/usr/libexec/java_home -v 25 2>/dev/null)" || fail "after the upgrade from $prev, java_home -v 25 finds nothing"
    [ "$jh" = "$home" ] || fail "after the upgrade from $prev, java_home -v 25 is $jh, not $home"
    echo "ok upgrade: $prev to $JDK_VERSION, the old .jdk bundle cleared, java_home -v 25 is $home" ;;
esac

[ "$(installed_version)" = "$JDK_VERSION" ] || fail "the installed manifest version is '$(installed_version)', not $JDK_VERSION"
echo "ok manifest: $JDK_VERSION"
os="$(sw_vers -productVersion)"
"$prefix/bin/java" -XshowSettings:properties -version >"$work/properties" 2>&1 || fail "cannot read Java properties"
reported="$(sed -n 's/^ *os.version = //p' "$work/properties")"
[ "$reported" = "$os" ] || fail "Java os.version is '$reported', expected $os"
echo "ok os.version: $reported"
# spec: PORT.md ruling R28 -- the postinstall writes the archive
[ -s "$prefix/lib/server/classes.jsa" ] \
  || fail "the postinstall wrote no $prefix/lib/server/classes.jsa; /var/log/install.log says why"
echo "ok cds: $prefix/lib/server/classes.jsa"
# spec: PORT.md ruling R18 -- build-jdk-test's runtime half runs here, on the installed JDK, since no
#       runner executes x86_64; smoke-runtime's required headless check covers headless mode, asked for
bi="$(dirname "$pkg")/build-info-jdk25.txt"
[ -r "$bi" ] || fail "no readable $bi beside the pkg: package-pkg.sh writes it, and it must record ca-certs-roots (artifacts staged before c00a660 lack that key)"
roots="$(sed -n 's/^ca-certs-roots=//p' "$bi")"
case "$roots" in ''|*[!0-9]*) fail "$bi records no ca-certs-roots=<count> (artifacts staged before c00a660 lack it; package one from c00a660 or later)" ;; esac
"$prefix/bin/keytool" -list -cacerts < /dev/null > "$work/cacerts" 2>&1 \
  || { cat "$work/cacerts" >&2; fail "the installed keytool -list -cacerts failed"; }
grep -q "^Your keystore contains $roots entries\$" "$work/cacerts" \
  || fail "the installed keytool -list -cacerts: $(grep '^Your keystore contains' "$work/cacerts" || echo 'no count'), not $roots"
grep -q '^letsencryptisrgx1 \[jdk\],' "$work/cacerts" \
  || fail "the installed cacerts has no letsencryptisrgx1 [jdk] alias"
echo "ok cacerts: $roots roots, ISRG Root X1 among them"

rc=0
JDK_HOME="$prefix" sh "$here/smoke-runtime.sh" --network || rc=$?
[ "$rc" -eq 0 ] || fail "smoke-runtime --network exited $rc (77, cannot execute, is a failure on this box)"
echo "ok smoke-runtime --network"
rc=0
JDK_HOME="$prefix" sh "$here/trust-consumer-mavericks.sh" || rc=$?
[ "$rc" -eq 0 ] || fail "trust-consumer-mavericks exited $rc (77 is a failure on this box)"
rc=0
JDK_HOME="$prefix" sh "$here/zgc-reserve-mavericks.sh" || rc=$?
[ "$rc" -eq 0 ] || fail "zgc-reserve-mavericks exited $rc (77 is a failure on this box)"
echo "ok zgc-reserve-mavericks"
rc=0
JDK_HOME="$prefix" sh "$here/binary-backports-hook-mavericks.sh" || rc=$?
[ "$rc" -eq 0 ] || fail "binary-backports-hook-mavericks exited $rc (77 is a failure on this box)"
echo "ok binary-backports-hook-mavericks"
# spec: PORT.md ruling R60 -- a window needs a console login, which the guest has not; smoke-gui says so
rc=0
JDK_HOME="$prefix" sh "$here/smoke-gui.sh" || rc=$?
case "$rc" in
  0) echo "ok smoke-gui" ;;
  77) echo "skipped smoke-gui: no window server here, so nothing headful was tested (its SKIP line says why)" ;;
  *) fail "smoke-gui exited $rc" ;;
esac

for t in java javac; do
  [ -x "$farm/$t-25" ] || fail "$farm/$t-25 is not installed"
  v="$("$farm/$t-25" -version 2>&1)" || fail "$farm/$t-25 -version failed: $v"
  echo "ok $t-25 -version: $(printf '%s\n' "$v" | sed -n 1p)"
done

# spec: PORT.md ruling R44 -- the system's java_home and
#       /usr/bin/java find the .jdk
jh="$(/usr/libexec/java_home -v 25 2>/dev/null)" || fail "java_home -v 25 finds nothing"
[ "$jh" = "$home" ] || fail "java_home -v 25 is $jh, not $home"
echo "ok java_home -v 25: $home"
jver="${JDK_VERSION%-mavericks.*}"; jrev="${JDK_VERSION#"$jver"-}"
v="$(/usr/bin/java -version 2>&1)" || fail "/usr/bin/java -version failed: $v"
case "$v" in
  *"version \"$jver\""*"+"*"-$jrev)"*) ;;
  *) fail "/usr/bin/java -version is not $JDK_VERSION: $v" ;;
esac
echo "ok /usr/bin/java -version: $(printf '%s\n' "$v" | sed -n 1p)"
# spec: PORT.md ruling R60 -- before the probe, whose JAVA_VERSION=1.6 may start Apple's installer
rc=0
sh "$here/smoke-usr-bin.sh" "$home" "$jver" "$jrev" || rc=$?
[ "$rc" -eq 0 ] || fail "smoke-usr-bin exited $rc (77, cannot execute, is a failure on this box)"

{
  echo "# integration probe, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), $JDK_VERSION"
  for c in "/usr/libexec/java_home -V" "/usr/libexec/java_home -v 25" "/usr/bin/java -version" \
    "JAVA_HOME=$home /usr/bin/javac -version" "JAVA_VERSION=1.6 /usr/bin/java -version"; do
    echo "\$ $c"
    _prc=0
    _pout="$(eval "$c" 2>&1)" || _prc=$?
    printf '%s\n' "$_pout"
    echo "[exit $_prc]"
  done
} >> "$probe"
echo "ok integration probe recorded in $probe"
echo "PASS: smoke-mavericks $JDK_VERSION"
