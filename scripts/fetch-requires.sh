#!/bin/sh
# platform: host-agnostic -- shipyard's fetch-release-pkg.sh and pkg_read.sh run on any host
#   usage: scripts/fetch-requires.sh DIR
#          Fetches into DIR, verified, the pkgs a 10.9 guest installs before this JDK, numbered in the
#          order to install them: binary-backports' latest release, which is what an installed JDK
#          runs with (its own updater keeps it current; packaging/requires names only the minimum the
#          pkg accepts), after each product its own manifest requires, at the version it names.
#          Also fetch the ca-certs release that supplied the image's cacerts.
#          Prints each path, first to install first.
set -eu
[ $# -eq 1 ] || { echo "usage: scripts/fetch-requires.sh DIR" >&2; exit 2; }
DIR=$1
here="$(cd "$(dirname "$0")/.." && pwd)"
die() { echo "fetch-requires: $*" >&2; exit 1; }
[ -n "${SHIPYARD_SCRIPTS:-}" ] || die "SHIPYARD_SCRIPTS is unset"
mkdir -p "$DIR"
min="$(awk '$1 == "binary-backports" { print $2 }' "$here/packaging/requires")"
bb="$(gh api repos/Mavergreen/binary-backports/releases/latest --jq .tag_name)" || die "could not find binary-backports' latest release"
[ "$(printf '%s\n%s\n' "$min" "$bb" | sort -t. -k1,1n -k2,2n | head -n 1)" = "$min" ] \
  || die "binary-backports' latest release $bb is older than the minimum $min in packaging/requires"
pkg="$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" binary-backports "$bb" "binary-backports-$bb.pkg" "$DIR")" \
  || die "could not fetch binary-backports $bb"
x="$(mktemp -d "${TMPDIR:-/tmp}/fetch-requires.XXXXXX")"
trap 'rm -rf "$x"' EXIT
sh "$SHIPYARD_SCRIPTS/pkg_read.sh" expand "$pkg" "$x/bb" >/dev/null || die "could not read $pkg"
n=0
while r="$(sh "$SHIPYARD_SCRIPTS/pkg_read.sh" plist "$x/bb" "requires:$n" 2>/dev/null)" && [ -n "$r" ]; do
  case "$r" in *'>='*) short=${r%%>=*} v=${r#*>=} ;; *) die "binary-backports $bb requires $r with no version to fetch" ;; esac
  p="$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" "$short" "$v" "$short-$v.pkg" "$DIR")" || die "could not fetch $short $v"
  mv "$p" "$DIR/$n-${p##*/}"
  echo "$DIR/$n-${p##*/}"
  n=$((n + 1))
done
mv "$pkg" "$DIR/$n-${pkg##*/}"
echo "$DIR/$n-${pkg##*/}"
n=$((n + 1))
ca="$(cat "$here/components/ca-certs/version")"
pkg="$(sh "$SHIPYARD_SCRIPTS/fetch-release-pkg.sh" ca-certs "$ca" "ca-certs-$ca.pkg" "$DIR")" \
  || die "could not fetch ca-certs $ca"
mv "$pkg" "$DIR/$n-${pkg##*/}"
echo "$DIR/$n-${pkg##*/}"
