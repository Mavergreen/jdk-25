#!/bin/sh
# platform: host-agnostic
# usage: sh tests/gnu-mirrors-test.sh
#   build/toolchain.sh's jdk_gnu_fetch NAME VERSION SHA256 DIR unpacks NAME-VERSION.tar.gz into DIR from the
#   first of JDK_GNU_MIRRORS that serves the pinned bytes: a mirror that is down, and one that serves other
#   bytes, are passed over; when none serves them it fails and leaves nothing unpacked. By default more than
#   one host is tried, ftp.gnu.org among them. Offline: file:// mirrors.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
fail() { echo "FAIL gnu-mirrors: $*"; exit 1; }
T="$(mktemp -d "${TMPDIR:-/tmp}/gnu-mirrors.XXXXXX")"
trap 'rm -rf "$T"' EXIT
. "$MAVERICKS_ROOT/build/toolchain.sh"
SHIPYARD_FETCH_BACKOFF=0; export SHIPYARD_FETCH_BACKOFF

hosts="$(printf '%s\n' $JDK_GNU_MIRRORS | sed 's|^https://\([^/]*\)/.*|\1|' | sort -u)"
[ "$(printf '%s\n' "$hosts" | wc -l)" -ge 2 ] || fail "the default mirrors are one host: $hosts"
printf '%s\n' "$hosts" | grep -qx ftp.gnu.org || fail "ftp.gnu.org is not among the default mirrors: $hosts"

mkdir -p "$T/src/tool-1.0" "$T/good/tool" "$T/wrong/tool"
echo good > "$T/src/tool-1.0/file"; tar czf "$T/good/tool/tool-1.0.tar.gz" -C "$T/src" tool-1.0
echo other > "$T/src/tool-1.0/file"; tar czf "$T/wrong/tool/tool-1.0.tar.gz" -C "$T/src" tool-1.0
sha="$( (shasum -a 256 "$T/good/tool/tool-1.0.tar.gz" 2>/dev/null || sha256sum "$T/good/tool/tool-1.0.tar.gz") | cut -c1-64)"

JDK_GNU_MIRRORS="file://$T/down file://$T/wrong file://$T/good"
jdk_gnu_fetch tool 1.0 "$sha" "$T/out" > "$T/log" 2>&1 || fail "a down mirror and a wrong one hid the good one: $(cat "$T/log")"
[ "$(cat "$T/out/tool-1.0/file")" = good ] || fail "unpacked $(cat "$T/out/tool-1.0/file"), not the pinned bytes"

JDK_GNU_MIRRORS="file://$T/down file://$T/wrong"
if jdk_gnu_fetch tool 1.0 "$sha" "$T/none" > "$T/log" 2>&1; then fail "succeeded with no mirror serving the pinned bytes"; fi
[ ! -e "$T/none/tool-1.0" ] || fail "unpacked bytes that are not the pinned ones"
echo "PASS: gnu-mirrors (default: $(printf '%s ' $hosts))"
