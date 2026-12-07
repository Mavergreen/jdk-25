#!/bin/sh
# platform: macOS-only -- runs the x86_64 cross-built JDK, so only on Mac OS X 10.9 (PORT.md ruling R18)
#   usage: sh scripts/gen-link-opt.sh IMAGE
#          Writes build/link-opt/classlist and build/link-opt/default_jli_trace.txt, the link
#          optimization data patches/0027 has a cross build copy in, by upstream's own recipe
#          (make/GenerateLinkOptData.gmk) run on this Mac OS X 10.9 with IMAGE, a JDK image
#          build/build-jdk.sh made from the source components/jdk/version pins: an interim image of
#          java.base and java.logging jlinked from IMAGE's jmods (as make/InterimImage.gmk links
#          one, and without IMAGE's own lib/classlist) runs HelloClasslist, in UTC (PORT.md ruling
#          R58). build/link-opt/source records the jdk-ref it was made for, which
#          tests/link-opt-test.sh holds to components/jdk/version's. Run it after an upstream bump,
#          with an image built from the new pin (build/build-jdk.sh refuses a stale build/link-opt
#          unless JDK_LINK_OPT=bootstrap), and commit build/link-opt/.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
die() { echo "gen-link-opt: $*" >&2; exit 1; }
[ "$#" -eq 1 ] || { echo "usage: sh $0 IMAGE" >&2; exit 2; }
img="$(cd "$1" && pwd)" || die "no image at $1"
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  die "this is not Mac OS X 10.9: the link optimization data must come from the target"
fi
[ -x "$img/bin/java" ] && [ -d "$img/jmods" ] || die "$img is not a JDK image with bin/java and jmods/"
. "$MAVERICKS_ROOT/components/jdk/version"
want="${REF#jdk-}"; want="${want%%+*}"
rv="$(sed -n 's/^JAVA_RUNTIME_VERSION="\(.*\)"$/\1/p' "$img/release")"
case "$rv" in "$want"+*) ;; *) die "$img is $rv, not built from $REF (components/jdk/version)" ;; esac

. "$MAVERICKS_ROOT/build/toolchain.sh"
mkdir -p "$(jdk_build_root)" && w="$(mktemp -d "$(jdk_build_root)/gen-link-opt.XXXXXX")" || die "could not make a work directory"
trap 'rm -rf "$w"' EXIT
sh "$MAVERICKS_ROOT/build/fetch-jdk.sh" "$w/src" > /dev/null || die "build/fetch-jdk.sh failed"
TZ=UTC; export TZ
"$img/bin/jlink" --module-path "$img/jmods" --output "$w/interim" --disable-plugin generate-jli-classes \
  --exclude-files=/java.base/lib/classlist --add-modules java.base,java.logging || die "jlink of the interim image failed"
mkdir -p "$w/cls"
"$img/bin/javac" -d "$w/cls" "$w/src/make/jdk/src/classes/build/tools/classlist/"*.java || die "javac of HelloClasslist failed"
"$img/bin/jar" cf "$w/classlist.jar" -C "$w/cls" . || die "jar failed"

# spec: make/GenerateLinkOptData.gmk -- the classlist recipe, step for step, with
#       CLASSLIST_FILE_VM_OPTS; -Xlog:aot=off and -Xlog:cds=off as there
j="$w/interim/bin/java"; c="$w/classlist"; vm="-Duser.language=en -Duser.country=US"
# shellcheck disable=SC2086  # vm is two words without spaces
"$j" -XX:DumpLoadedClassList="$c.raw" $vm -Xlog:aot=off -Xlog:cds=off -cp "$w/classlist.jar" \
  build.tools.classlist.HelloClasslist > /dev/null || die "HelloClasslist failed"
grep -v HelloClasslist "$c.raw" > "$c.interim"
"$j" -Xshare:dump -Xlog:aot=off -Xlog:cds=off -XX:SharedClassListFile="$c.interim" \
  -XX:SharedArchiveFile="$c.jsa" -Xmx128M -Xms128M > /dev/null || die "the -Xshare:dump step failed"
# shellcheck disable=SC2086
"$j" -XX:DumpLoadedClassList="$c.raw.2" -XX:SharedClassListFile="$c.interim" -XX:SharedArchiveFile="$c.jsa" \
  -Djava.lang.invoke.MethodHandle.TRACE_RESOLVE=true $vm --module-path "$w/classlist.jar" \
  -Xlog:aot=off -Xlog:cds=off -cp "$w/classlist.jar" build.tools.classlist.HelloClasslist \
  2> "$w/stderr" > "$w/default_jli_trace.txt" || { cat "$w/stderr" >&2; die "the traced HelloClasslist failed"; }
grep -v HelloClasslist "$c.raw.2" | grep -v @cp > "$c.raw.4"
"$j" -Xlog:aot=off -Xlog:cds=off -cp "$w/classlist.jar" build.tools.classlist.SortClasslist "$c.raw.4" > "$c" \
  || die "SortClasslist failed"

out="$MAVERICKS_ROOT/build/link-opt"
mkdir -p "$out"
cp "$c" "$out/classlist"; cp "$w/default_jli_trace.txt" "$out/default_jli_trace.txt"
printf 'jdk-ref=%s@%s\nimage=%s\nhost=%s\n' "$REF" "$DIGEST" "$rv" "$(uname -m)-macos$(sw_vers -productVersion)" > "$out/source"
echo "gen-link-opt: wrote $out ($(wc -l < "$out/classlist" | tr -d ' ') classlist lines) for $REF"
