#!/bin/sh
# platform: host-agnostic -- uses only the host's boot JDK
# usage: sh tests/cacerts-aliases-test.sh
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
. "$MAVERICKS_ROOT/build/toolchain.sh"
case "$(uname -s)/$(uname -m)" in
  Linux/x86_64|Darwin/arm64) ;;
  *) if ! jdk_host_is_109 || [ ! -x /usr/local/mavergreen/jdk25/bin/java ]; then
       echo "SKIP: no native boot JDK on this host"; exit 77
     fi ;;
esac
home="$(jdk_boot_jdk)"
t="$(mktemp -d "${TMPDIR:-/tmp}/cacerts-aliases.XXXXXX")"
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL cacerts aliases: $*" >&2; exit 1; }
mkdir "$t/trusted" "$t/upstream"
tool() { "$home/bin/keytool" "$@" -keystore "$t/test.p12" -storepass changeit; }
# spec: PORT.md R34 -- all four certificates have the same subject, only one is shared
for name in shared family1 family2 upstream; do
  tool -genkeypair -alias "$name" -keyalg EC -dname 'CN=Fixture Root' >/dev/null 2>&1
  tool -exportcert -alias "$name" -rfc > "$t/$name.pem"
done
cp "$t/shared.pem" "$t/family1.pem" "$t/family2.pem" "$t/trusted/"
{ echo 'Owner: CN=Fixture Root'; cat "$t/shared.pem"; } > "$t/upstream/sharedalias"
cp "$t/upstream.pem" "$t/upstream/upstreamonly"
echo 'ignored' > "$t/upstream/README"
aliases() { "$home/bin/java" "$MAVERICKS_ROOT/build/CacertsAliases.java" "$t/trusted" "$t/upstream" "$1"; }
aliases "$t/result"
cmp "$t/shared.pem" "$t/result/sharedalias" || fail "exact DER match did not retain its upstream name"
[ ! -e "$t/result/upstreamonly" ] || fail "an upstream-only root or alias leaked into cacerts"
set -- "$t/result"/*
[ "$#" = 3 ] || fail "unexpected root count"
set -- "$t/result"/fixtureroot-*
[ "$#" = 2 ] || fail "two distinct roots with the same subject need distinct aliases"
for cert in family1 family2; do
  cmp -s "$t/$cert.pem" "$1" || cmp -s "$t/$cert.pem" "$2" || fail "lost $cert"
done
mv "$t/trusted/family1.pem" "$t/trusted/renamed.pem"
aliases "$t/again"
diff -r "$t/result" "$t/again" || fail "aliases depend on input file names"
echo 'PASS: cacerts aliases match by certificate and preserve only the family roots'
