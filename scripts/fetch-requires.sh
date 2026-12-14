#!/bin/sh
# platform: host-agnostic -- shipyard's fetch-release-pkg.sh and pkg_read.sh run on any host
#   usage: scripts/fetch-requires.sh DIR
#          Fetches into DIR, verified, the pkgs a 10.9 guest installs before this JDK, numbered in the
#          order to install them: binary-backports at components/binary-backports/version, which the
#          JDK's pkg requires, after each product its own manifest requires, at the version it names.
#          Prints each path, first to install first.
set -eu
[ $# -eq 1 ] || { echo "usage: scripts/fetch-requires.sh DIR" >&2; exit 2; }
DIR=$1
here="$(cd "$(dirname "$0")/.." && pwd)"
die() { echo "fetch-requires: $*" >&2; exit 1; }
[ -n "${SHIPYARD_SCRIPTS:-}" ] || die "SHIPYARD_SCRIPTS is unset"
mkdir -p "$DIR"
bb="$(tr -d '[:space:]' < "$here/components/binary-backports/version")"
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
