#!/bin/sh
# platform: host-agnostic
# usage: sh tests/toolchain-test.sh
#   The toolchain half of build/toolchain.sh and the shape of every pin it reads. Runs on every
#   Mac and on x86_64 Linux; exits 77 (skip) elsewhere. The boot JDK is tests/boot-jdk-test.sh, apart,
#   so that its skip on a host that cannot run the pinned JDK never hides these.
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$here/.." && pwd)"; export MAVERICKS_ROOT
fail() { echo "FAIL $*" >&2; exit 1; }
case "$(uname -s)/$(uname -m)" in Darwin/*|Linux/x86_64) ;; *) echo "SKIP: clang22 is for a Mac or x86_64 Linux"; exit 77 ;; esac

. "$MAVERICKS_ROOT/build/toolchain.sh"

case "$(jdk_pin clang22)" in *-mavericks.[0-9]*) ;; *) fail "clang22 pin '$(jdk_pin clang22)' is not X.Y.Z-mavericks.N" ;; esac
case "$(jdk_pin recaulk)" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9]*) ;; *) fail "recaulk pin is not YYYYMMDD.N" ;; esac
case "$(jdk_pin longboat)" in [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9].[0-9]*) ;; *) fail "longboat pin is not YYYYMMDD.N" ;; esac
for n in bootjdk bootjdk-macos; do
  b="$MAVERICKS_ROOT/components/$n/version"
  grep -Eq '^TAG=jdk-25\.[0-9]+\.[0-9]+(\.[0-9]+)?\+[0-9]+$' "$b" || fail "$n TAG is not a jdk-25.* GA tag"
  grep -Eq '^SHA256=[0-9a-f]{64}$' "$b" || fail "$n SHA256 is not 64 hex"
done
[ "$(sed -n 's/^TAG=//p' "$MAVERICKS_ROOT/components/bootjdk/version")" = "$(sed -n 's/^TAG=//p' "$MAVERICKS_ROOT/components/bootjdk-macos/version")" ] \
  || fail "the Linux and macOS boot JDK pins name different Temurin tags; Renovate moves them together"
for n in pandoc pandoc-macos; do
  grep -Eq '^SHA256=[0-9a-f]{64}$' "$MAVERICKS_ROOT/components/$n/version" || fail "$n SHA256 is not 64 hex"
done
[ "$(sed -n 's/^VERSION=//p' "$MAVERICKS_ROOT/components/pandoc/version")" = "$(sed -n 's/^VERSION=//p' "$MAVERICKS_ROOT/components/pandoc-macos/version")" ] \
  || fail "the Linux and macOS pandoc pins name different versions; Renovate moves them together"
j="$MAVERICKS_ROOT/components/jtreg/version"
grep -Eq '^TAG=jtreg-[0-9]+(\.[0-9]+)*\+[0-9]+$' "$j" || fail "jtreg TAG is not jtreg-<version>+<build>, as jtreg-8+2 or jtreg-7.5.2+1"
grep -Eq '^SHA256=[0-9a-f]{64}$' "$j" || fail "jtreg SHA256 is not 64 hex"

[ "$(MAVERICKS_BUILD_ROOT=/x jdk_build_root)" = /x/jdk-25 ] || fail "jdk_build_root ignores MAVERICKS_BUILD_ROOT"

# spec: SKILL.md "Family conventions" check 28 -- no unpinned fetch
if grep -q 'releases/latest' "$MAVERICKS_ROOT/build/toolchain.sh"; then fail "toolchain.sh fetches releases/latest"; fi

r="$MAVERICKS_ROOT/.github/renovate.json"
grep -q 'components/clang22/version' "$r" || fail "renovate.json has no clang22 manager"
grep -q 'components/longboat/version' "$r" || fail "renovate.json has no longboat manager"
grep -qF 'components/bootjdk(-macos)?/version' "$r" || fail "renovate.json's bootjdk manager does not cover components/bootjdk/version and components/bootjdk-macos/version"
grep -q 'temurin25-binaries' "$r" || fail "bootjdk manager does not track temurin25-binaries"
grep -q 'github-release-attachments' "$r" || fail "bootjdk manager is not github-release-attachments"
grep -q '<26' "$r" || fail "bootjdk is not capped <26"
# spec: PORT.md ruling R48 -- the pins bot moves jtreg with the jdk source; a jtreg-only Renovate PR cannot pass check-jtreg-pin
if grep -qF -e '"/^components/jtreg/version$/"' -e '"openjdk/jtreg"' "$r"; then fail "renovate.json still proposes jtreg on its own"; fi
if grep -q 'components/recaulk' "$r"; then fail "recaulk has a local manager; shipyard's preset tracks it"; fi
i="$MAVERICKS_ROOT/INGREDIENTS.md"
for l in 'bootjdk: components/bootjdk/version' 'clang22: components/clang22/version' 'recaulk: components/recaulk/version'; do
  grep -q "^- $l\$" "$i" || fail "INGREDIENTS.md Declared state lacks '- $l'"
done
if grep -q '^- longboat' "$i"; then fail "longboat is in Declared state"; fi
for n in bootjdk bootjdk-macos pandoc pandoc-macos clang22 recaulk longboat jtreg; do grep -q "components/$n/version" "$i" || fail "INGREDIENTS.md has no row for $n"; done

jdk_toolchain x86_64 2>/dev/null || jdk_toolchain || fail "jdk_toolchain failed"
[ "$MACOSX_DEPLOYMENT_TARGET" = 10.9 ] || fail "MACOSX_DEPLOYMENT_TARGET=$MACOSX_DEPLOYMENT_TARGET"
case "$SDKROOT" in *MacOSX10.9.sdk) ;; *) fail "SDKROOT=$SDKROOT" ;; esac
# shellcheck disable=SC2086
$CC --version >/dev/null 2>&1 || fail "'$CC --version' does not run"
[ -x "$CLANG22_BIN/clang" ] || fail "no clang in CLANG22_BIN=$CLANG22_BIN"
[ -f "$RECAULK_LIB" ] || fail "RECAULK_LIB=$RECAULK_LIB missing"
[ -d "$RECAULK_INCLUDE" ] || fail "RECAULK_INCLUDE=$RECAULK_INCLUDE missing"
[ -f "$CLANG22/lib/libc++.a" ] || fail "no libc++.a in clang22 at $CLANG22/lib, which jdk_link_flags links"
w="$(mktemp -d "$(jdk_build_root)/toolchain-test.XXXXXX")"
trap 'rm -rf "$w"' EXIT
overlay="$(jdk_processinfo_overlay "$SDKROOT")" || fail "jdk_processinfo_overlay failed"
cat > "$w/props.m" <<'EOF'
#import <Foundation/Foundation.h>
#include <sys/clonefile.h>
_Static_assert(CLONE_NOOWNERCOPY == 0x0002, "unexpected clonefile flag");
int main(void) {
    @autoreleasepool {
        NSOperatingSystemVersion v = [[NSProcessInfo processInfo] operatingSystemVersion];
        printf("%ld.%ld.%ld\n", (long)v.majorVersion, (long)v.minorVersion, (long)v.patchVersion);
    }
}
EOF
# shellcheck disable=SC2086
$CC "-isystem$RECAULK_INCLUDE" "-ivfsoverlay$overlay" "$w/props.m" -framework Foundation -lobjc -o "$w/props" \
  || fail "the 10.9 SDK with Recaulk could not build the os.version and clonefile probe"
if jdk_host_is_109; then
  version="$("$w/props")" || fail "NSProcessInfo operatingSystemVersion failed"
  # platform: guarded macOS-only call -- jdk_host_is_109 requires Darwin 13
  expected="$(sw_vers -productVersion)"
  [ "$version" = "$expected" ] || fail "NSProcessInfo reported $version, expected $expected"
  echo "ok NSProcessInfo operatingSystemVersion: $version"
fi
if [ "$(uname -s)" = Linux ]; then
  for v in OTOOL LIPO STRINGS; do eval "[ -x \"\${$v:-}\" ]" || fail "$v is not set to an executable off macOS"; done
  d="$(jdk_host_tools "$w/tools")" || fail "jdk_host_tools failed"
  for x in otool install_name_tool lipo strip nm ar ranlib objdump SetFile xattr dsymutil mig; do
    [ -x "$d/$x" ] || fail "jdk_host_tools wrote no $x"
  done
  if "$d/SetFile" -a B x 2>/dev/null; then fail "the SetFile stand-in did not refuse"; fi
  # shellcheck disable=SC2046  # two VAR=value words without spaces
  set -- $(jdk_build_cc "$w/wrap") || fail "jdk_build_cc failed"
  printf '#include <iostream>\nint main() { std::cout << "ok"; return 0; }\n' > "$w/t.cc"
  "${2#BUILD_CXX=}" -o "$w/t" "$w/t.cc" || fail "BUILD_CXX (${2#BUILD_CXX=}) cannot build a C++ program for this host"
  [ "$("$w/t")" = ok ] || fail "BUILD_CXX's program does not run here"
fi
for v in CXX AR NM; do eval "[ -n \"\${$v:-}\" ]" || fail "$v unset"; done
echo "PASS: toolchain"
