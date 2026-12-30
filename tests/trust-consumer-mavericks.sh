#!/bin/sh
# platform: macOS-only -- run on the native installed JDK with ca-certs' shared consumer table
# usage: JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/trust-consumer-mavericks.sh
# spec: ca-certs share/ca-certs/trust-cases/CONSUMER.md, Shipyard QUEUE 286
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
. "$here/lib/host-cpu.sh"
JDK_HOME=${JDK_HOME:-/usr/local/mavergreen/jdk25}
if ! jdk_runs_natively "$JDK_HOME"; then echo "SKIP: needs a native JDK"; exit 77; fi
fail() { echo "FAIL trust-consumer: $*" >&2; exit 1; }
cases=/usr/local/mavergreen/ca-certs/share/ca-certs/trust-cases/consumer
[ -d "$cases/074-host-plus-global" ] || fail "missing ca-certs format 3 test cases"
T="$(mktemp -d /private/tmp/trust-consumer.XXXXXX)"
trap 'chmod 700 "$T/unreadable" 2>/dev/null || :; rm -rf "$T"' EXIT
src="$T/src/sun/security/ssl"
mkdir -p "$src" "$T/out" "$T/trust/system"
# spec: ca-certs trust-cases/CONSUMER.md -- redirect only the compiled-in root in the test JVM. Each row gets a fresh process.
patch="$here/../patches/0030-java-base-mavergreen-trust.patch"
awk -v root="$T/trust" '
  /^\+\+\+ b\/.*\/MavergreenTrust\.java$/ { on = 1; next }
  on && /^\+\+\+ / { exit }
  on && /^@@/ { next }
  on && /^\+/ {
    count += gsub("/usr/local/mavergreen/ca-certs/var/trust", root)
    print substr($0, 2)
    next
  }
  on { exit }
  END { if (count != 1) exit 1 }
' "$patch" > "$src/MavergreenTrust.java" || fail "could not relocate MavergreenTrust"
cp "$here/java/TrustConsumer.java" "$src/"
"$JDK_HOME/bin/javac" --patch-module "java.base=$T/src" -d "$T/out" "$src"/*.java

check() {
  "$JDK_HOME/bin/java" --patch-module "java.base=$T/out" -m java.base/sun.security.ssl.TrustConsumer \
    "$1" "$2" 2>"$T/err" || { cat "$T/err" >&2; fail "$1 $2"; }
  if [ "$3" = empty ]; then
    [ ! -s "$T/err" ]
  else
    [ "$(wc -l < "$T/err")" -eq 1 ] && grep -Fq "$3" "$T/err"
  fi || { cat "$T/err" >&2; fail "$1 expected stderr $3"; }
}

count=0
uid="$(id -u)"
user="$T/trust/uid/$uid"
mkdir -p "$user"
for row in "$cases"/*; do
  [ -d "$row" ] || continue
  name=${row##*/}
  store="$row/outputs"
  if grep -qx unreadable=outputs "$row/case"; then
    if [ "$uid" = 0 ]; then echo "SKIP $name as root"; continue; fi
    store="$T/unreadable"
    cp -R "$row/outputs" "$store"
    chmod 000 "$store"
  fi
  rm -f "$T/trust/system/current" "$user/current"
  # spec: ca-certs trust-cases/CONSUMER.md -- a user's compiled store overrides the system store. Root always gets the system copy.
  if [ "$name" = 002-keychain-root-accepts ] && [ "$uid" != 0 ]; then
    ln -s "$cases/050-unknown-format/outputs" "$T/trust/system/current"
    ln -s "$store" "$user/current"
  else
    ln -s "$store" "$T/trust/system/current"
  fi
  want="$(sed -n 's/^expect=//p' "$row/case")"
  if [ "$want" = refuse ]; then want="$(sed -n 's/^reason=//p' "$row/case")"; fi
  expected="$(sed -n 's/^expect-stderr=//p' "$row/case")"
  case "$expected" in
    empty) check "$row" "$want" empty ;;
    'contains:$STORE/'*) check "$row" "$want" "$store/${expected#*/}" ;;
    *) fail "$name invalid expectation" ;;
  esac
  count=$((count + 1))
done
# spec: ca-certs trust-cases/CONSUMER.md -- a deny applies only to a path used for trust. Exercise independent and alternate issuers.
mkdir "$T/alternate" "$T/extra"
denied="$cases/042-denied-intermediate"
rm -f "$T/trust/system/current" "$user/current"
ln -s "$denied/outputs" "$T/trust/system/current"
cat "$denied/chain.pem" "$cases/../certs/i1-s-flipped.pem" > "$T/alternate/chain.pem"
check "$T/alternate" accept empty
cat "$cases/../certs/leaf-r1.pem" "$cases/../certs/i1.pem" > "$T/extra/chain.pem"
check "$T/extra" accept empty
# spec: ca-certs trust-cases/CONSUMER.md -- no anchors still allows the deny probe to reach a denied intermediate.
cp -R "$denied/outputs" "$T/no-anchors"
: > "$T/no-anchors/keychain-anchors.pem"
: > "$T/no-anchors/bundle-anchors.pem"
rm -f "$T/trust/system/current"
ln -s "$T/no-anchors" "$T/trust/system/current"
check "$denied" denied empty
# spec: ca-certs trust-cases/CONSUMER.md -- missing ca-certs uses JDK defaults. A selected but dangling current link fails closed.
row="$cases/001-bundle-root-accepts"
if [ "$uid" != 0 ]; then
  rm -f "$T/trust/system/current"
  ln -s "$row/outputs" "$T/trust/system/current"
  ln -s "$T/nonexistent" "$user/current"
  check "$row" store-broken "$user/current"
fi
# spec: ca-certs trust-cases/CONSUMER.md -- exercise a second handshake with a different SNI.
wire="$T/wire"
mkdir "$wire"
printf '%s\n' 'mavergreen-trust 3' > "$wire/format"
: > "$wire/keychain-anchors.pem"
"$JDK_HOME/bin/keytool" -genkeypair -alias test -keyalg EC -dname CN=localhost -validity 2 \
  -storetype PKCS12 -keystore "$wire/server.p12" -storepass changeit
"$JDK_HOME/bin/keytool" -exportcert -rfc -alias test -keystore "$wire/server.p12" \
  -storepass changeit > "$wire/bundle-anchors.pem"
rm -f "$T/trust/system/current" "$user/current"
ln -s "$wire" "$T/trust/system/current"
"$JDK_HOME/bin/javac" -d "$T" "$here/java/TrustHandshake.java"
"$JDK_HOME/bin/java" --patch-module "java.base=$T/out" -cp "$T" TrustHandshake "$wire"
"$JDK_HOME/bin/java" --patch-module "java.base=$T/out" -cp "$T" TrustHandshake "$wire" resume
mv "$T/trust" "$T/aside"
check "$row" missing 'ca-certs missing'
echo "PASS: trust-consumer ($count shared cases, callbacks, pins, explicit roots, SNI, resumption policy and store selection)"
