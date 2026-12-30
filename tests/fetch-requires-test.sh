#!/bin/sh
# platform: host-agnostic
# usage: sh tests/fetch-requires-test.sh
# spec: both 10.9 jobs install scripts/fetch-requires.sh's output in filename order.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d "${TMPDIR:-/tmp}/jdk-requires.XXXXXX")"
trap 'rm -rf "$t"' EXIT
[ -n "${SHIPYARD_SCRIPTS:-}" ] && [ -r "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" ] \
  || { echo "SKIP: needs SHIPYARD_SCRIPTS with fetch-release-pkg.sh"; exit 77; }
export REAL_FETCH="$SHIPYARD_SCRIPTS/fetch-release-pkg.sh"
export SHIPYARD_SCRIPTS="$t" PATH="$t:$PATH" MAVERGREEN_RELEASES="file://$t"
printf '%s\n' '#!/bin/sh' 'echo 20261222.3' > "$t/gh"
chmod +x "$t/gh"
cat > "$t/pkg_read.sh" <<'READ'
case "$1" in
  expand) exit 0 ;;
  plist) [ "$3" = requires:0 ] || exit 1; echo 'recaulk>=20261214.1' ;;
esac
READ
cat > "$t/fetch-release-pkg.sh" <<'FETCH'
exec sh "$REAL_FETCH" "$@"
FETCH
release() {
  dir="$t/Mavergreen/$1/releases/download/$2"
  mkdir -p "$dir"
  echo "$1" > "$dir/$1-$2.pkg"
  (cd "$dir" && shasum -a 256 "$1-$2.pkg" > SHA256SUMS)
}
ca="$(cat "$root/components/ca-certs/version")"
release binary-backports 20261222.3
release recaulk 20261214.1
release ca-certs "$ca"
sh "$root/scripts/fetch-requires.sh" "$t/ok" > "$t/paths"
printf '%s\n' "$t/ok/"*.pkg > "$t/installed"
diff -u "$t/paths" "$t/installed"
grep -Fq -- "-ca-certs-$ca.pkg" "$t/installed" || { echo "FAIL missing pinned ca-certs"; exit 1; }
grep -Fq -- '-recaulk-20261214.1.pkg' "$t/installed"
grep -Fq -- '-binary-backports-20261222.3.pkg' "$t/installed"
echo corrupt > "$t/Mavergreen/ca-certs/releases/download/$ca/ca-certs-$ca.pkg"
if sh "$root/scripts/fetch-requires.sh" "$t/bad" > "$t/out" 2>&1; then
  echo "FAIL fetch-requires ignored a failed ca-certs fetch"
  exit 1
fi
grep -Fq "could not fetch and verify" "$t/out"
grep -Fq "ca-certs $ca" "$t/out"
echo "PASS VM prerequisites include verified ca-certs at the build pin"
