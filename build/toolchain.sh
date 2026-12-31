# platform: host-agnostic
#   usage: . build/toolchain.sh; jdk_toolchain; jdk_boot_jdk
#          jdk_toolchain exports CC, CXX, AR, RANLIB, NM, CLANG22, CLANG22_BIN, SDKROOT,
#          MACOSX_DEPLOYMENT_TARGET (10.9), RECAULK_LIB (the pinned librecaulk.a) and RECAULK_INCLUDE for
#          x86_64, the only target, and, off Mac OS X 10.9, OTOOL, LIPO and STRINGS (clang22's llvm-*).
#          clang22 is the release components/clang22/version pins: on Mac OS X 10.9 the installed
#          /usr/local/mavergreen/clang22, which must be that release; elsewhere shipyard's
#          fetch_clang22.sh (its Linux archive on Linux, clang22-cross on a modern Mac). CC never reads the driver's .cfg: target,
#          SDK (shipyard's fetch_sdk.sh pin) and linker (lld) are all explicit. Recaulk is the release
#          components/recaulk/version pins, extracted on every host.
#          jdk_processinfo_overlay SDK prints a clang VFS overlay for the pinned SDK's NSProcessInfo.h.
#          jdk_boot_jdk prints the boot JDK's home. On Mac OS X 10.9 that is our own
#          /usr/local/mavergreen/jdk25, refused unless its bin/java runs; on Linux the Temurin x64 build
#          components/bootjdk/version pins, and on a modern Mac the Temurin aarch64 build
#          components/bootjdk-macos/version pins (TAG, and the SHA256 of its tar.gz), fetched and verified
#          by shipyard's mavericks_fetch.sh into a cache under the build root (its home, Contents/Home on a Mac).
#          jdk_boot_jdk_id HOME prints what build-info.txt records as that boot JDK: on Mac OS X 10.9
#          jdk25-<HOME/release's JAVA_RUNTIME_VERSION>, elsewhere the pinned TAG and its host
#          (jdk-25.0.5+8-linux-x64, jdk-25.0.5+8-macos-aarch64).
#          jdk_cxx_native_flags prints what CXX adds on Mac OS X 10.9 only, "-include sys/_types.h", and
#          nothing elsewhere, so the cross build's CXX is unchanged.
#          jdk_link_flags prints, after jdk_toolchain, the link route every link of the image takes:
#          Recaulk, clang22's libc++.a hidden, libc++abi (ruling R21), and what Recaulk needs.
#          jdk_build_tool_ldflags prints, on Mac OS X 10.9 only, jdk_link_flags, which build/build-jdk.sh
#          gives the native build tools' links through patches/0019 (ruling R56); elsewhere nothing.
#          jdk_codesign_shim DIR, on Mac OS X 10.9 only, writes DIR/codesign, which takes
#          "--remove-signature FILE" as a no-op, leaves an unsigned FILE whose segment at file offset 0
#          has no sections unsigned (saying so on stderr), and passes every other call to
#          /usr/bin/codesign, and prints its path for configure's CODESIGN (ruling R57); elsewhere it
#          prints and writes nothing.
#          jdk_target_args prints configure's --openjdk-target for the cross build, and nothing on Mac
#          OS X 10.9, which builds natively: there build, host and target are all x86_64 Darwin.
#          jdk_build_cc DIR prints configure's BUILD_CC and BUILD_CXX, as two VAR=value words, for the
#          build JDK a cross build makes for its own host: /usr/bin/clang on a modern Mac, on Linux
#          wrappers it writes in DIR around jdk_toolchain's clang22 targeting x86_64 Linux, and nothing
#          on Mac OS X 10.9.
#          jdk_host_tools DIR, on Linux only, writes the macOS tools configure requires of a macosx
#          target and Linux lacks into DIR and prints DIR: otool, install_name_tool, lipo, strip, nm,
#          ar, ranlib and objdump link to clang22's llvm-*; dsymutil refuses every call, since a
#          no-debug-symbols build makes none; SetFile -a B DIR does nothing (the bundle bit on
#          images/jdk-bundle, which nothing ships); xattr -ls FILE lists nothing (a file made on Linux
#          carries no Mac attributes); each refuses any other call; and mig copies the
#          committed mach_exc stubs (build/mig/) instead of generating them (ruling R67); elsewhere it
#          prints and writes nothing.
#          jdk_host_tools also writes dtrace, which copies the hotspot DTrace headers Mac OS X 10.9's
#          dtrace made (build/dtrace/) instead of making them.
#          jdk_dtrace_check SRC exits 0 when SRC's src/hotspot/os/posix/dtrace/*.d are the files
#          build/dtrace/sources.sha256 records, and otherwise 1, naming each that differs and the
#          script that regenerates the headers.
#          jdk_ncpu prints the host's CPU count.
#          jdk_compat_guard MACHO... runs shipyard's compat guard on a JDK image's Mach-O, with the
#          deviations INGREDIENTS.md declares.
#          jdk_pandoc prints the pandoc configure needs for man pages: on Linux the one
#          components/pandoc/version pins (VERSION, and the SHA256 of its linux-amd64 tarball), on a
#          modern Mac the one components/pandoc-macos/version pins (its macOS arm64 zip), fetched with
#          shipyard_fetch_verified into the build root, never installed. On Mac OS X 10.9 it prints
#          nothing and says so: pandoc publishes macOS builds for arm64, and for x86_64 macOS 15 or
#          later only.
#          jdk_jtreg JDK_HOME prints the home of the jtreg components/jtreg/version pins (TAG, and the
#          SHA256 of GitHub's tarball of TAG). jtreg publishes no binaries, so the tarball is fetched
#          with shipyard_fetch_pinned into the build root and built there by its own make/build.sh with
#          JDK_HOME. build.sh downloads nothing: jdk_jtreg_fetch has already fetched the source and every
#          file components/jtreg/deps pins (scripts/pin-jtreg-deps.sh writes it), each with
#          shipyard_fetch_verified (retried, SHA-256 checked) into a cache under the build root, and
#          jdk_jtreg puts them where build.sh looks and runs it with --skip-download, its wget and curl
#          replaced by a command that refuses, so a download it still tries fails the build; build.sh's
#          own SHA-1 checks still run. A test tool only: nothing of it ships; the pin is the jtreg the
#          pinned jdk25u's CI runs, which tests/jtreg.sh checks.
#          jdk_jtreg_fetch fetches all of that and builds nothing; it refuses a components/jtreg/deps made
#          for another TAG before fetching anything.
#          jdk_autoconf prints the GNU autoconf components/autoconf/version pins (VERSION, and the SHA256
#          of its release tarball), built on the GNU m4 components/m4/version pins the same way, both
#          fetched with shipyard_fetch_pinned and built with the host's C compiler (/usr/bin/clang on a
#          Mac, cc on Linux) and perl into one prefix under the build root, never installed: OpenJDK's configure runs
#          autoconf to generate itself, and autoconf needs a GNU m4 newer than the 1.4.6 in /usr/bin on
#          Mac OS X 10.9 and on a modern Mac alike.
#          jdk_ca_certs prints the directory of trusted roots, one PEM per file, in the family ca-certs
#          release components/ca-certs/version pins, extracted under the build root on every host. Those
#          files are the roots of its ca-certificates.crt bundle, which configure's --with-cacerts-src
#          turns into lib/security/cacerts.
: "${MAVERICKS_ROOT:=$(cd "$(dirname "$0")/.." && pwd)}"
. "$MAVERICKS_ROOT/build/msc.sh"

jdk_build_root() { _jbr="${TMPDIR:-/tmp}"; printf '%s/jdk-25\n' "${MAVERICKS_BUILD_ROOT:-${_jbr%/}/mm-build}"; }

jdk_pin() { tr -d '[:space:]' < "$MAVERICKS_ROOT/components/$1/version"; }

jdk_host_is_109() { [ "$(uname -s)" = Darwin ] && [ "$(uname -r | cut -d. -f1)" = 13 ]; }

jdk_host_is_linux() { [ "$(uname -s)" = Linux ]; }

jdk_ncpu() { getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2; }

jdk_installed_version() {
  awk '/<key>version<\/key>/ { getline; sub(/.*<string>/, ""); sub(/<\/string>.*/, ""); print; exit }' "$1/mavergreen.plist" 2>/dev/null
}

jdk_fetch_pkg() {
  _pf_short=$1; _pf_ver=$2; _pf_dest=$3; _pf_asset=${4:-}
  if [ -d "$_pf_dest" ] && [ "$(cat "$_pf_dest.pin" 2>/dev/null)" = "$_pf_ver" ]; then return 0; fi
  rm -f "$_pf_dest.pin"
  if [ -n "$_pf_asset" ]; then
    sh "$SHIPYARD_SCRIPTS/fetch_product_pkg.sh" --asset "$_pf_asset" "$_pf_short" "$_pf_ver" "$_pf_dest" >/dev/null || return 1
  else
    sh "$SHIPYARD_SCRIPTS/fetch_product_pkg.sh" "$_pf_short" "$_pf_ver" "$_pf_dest" >/dev/null || return 1
  fi
  printf '%s\n' "$_pf_ver" > "$_pf_dest.pin"
}

jdk_toolchain() {
  case "$(uname -s)" in
    Darwin) ;;
    Linux) [ "$(uname -m)" = x86_64 ] || { echo "jdk_toolchain: clang22's Linux archive is x86_64 only" >&2; return 1; } ;;
    *) echo "jdk_toolchain: builds on Linux, a Mac or Mac OS X 10.9, not $(uname -s)" >&2; return 1 ;;
  esac
  _pt_target=x86_64-apple-macos10.9; MACOSX_DEPLOYMENT_TARGET=10.9
  _pt_want="$(jdk_pin clang22)"
  if jdk_host_is_109; then
    CLANG22=/usr/local/mavergreen/clang22
    [ -x "$CLANG22/bin/clang" ] || {
      echo "jdk_toolchain: no clang22 at $CLANG22; install clang22 $_pt_want" >&2; return 1; }
    _pt_have="$(jdk_installed_version "$CLANG22")"
    [ "$_pt_have" = "$_pt_want" ] || {
      echo "jdk_toolchain: the installed clang22 is ${_pt_have:-of unknown version}, but components/clang22/version pins $_pt_want; install clang22 $_pt_want or move the pin" >&2
      return 1; }
  else
    # platform: fetch_clang22.sh unpacks into MAVERGREEN_CLANG22_CACHE when it is set, with fetch_sdk.sh's
    #           10.9 SDK, so no sdk10-9 product needs installing and nothing is written outside the build root
    CLANG22="$(MAVERGREEN_CLANG22_CACHE="${MAVERGREEN_CLANG22_CACHE:-$(jdk_build_root)/clang22}" \
      sh "$SHIPYARD_SCRIPTS/fetch_clang22.sh" "$MAVERICKS_ROOT/components/clang22")" || {
      echo "jdk_toolchain: could not fetch clang22 $_pt_want" >&2; return 1; }
    OTOOL="$CLANG22/bin/llvm-otool"; LIPO="$CLANG22/bin/llvm-lipo"; STRINGS="$CLANG22/bin/llvm-strings"
    export OTOOL LIPO STRINGS
  fi
  CLANG22_BIN="$CLANG22/bin"
  SDKROOT="$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh")" || return 1
  case "$SDKROOT" in
    ''|*' '*|*'	'*) echo "jdk_toolchain: the SDK path '$SDKROOT' is empty or has a space; CC carries it as one word" >&2; return 1 ;;
  esac
  _pt_flags="--no-default-config --target=$_pt_target -isysroot $SDKROOT -fuse-ld=lld -Wno-unused-command-line-argument"
  CC="$CLANG22_BIN/clang $_pt_flags"
  _pt_cxx="$(jdk_cxx_native_flags)"
  CXX="$CLANG22_BIN/clang++ $_pt_flags${_pt_cxx:+ $_pt_cxx}"
  AR="$CLANG22_BIN/llvm-ar"
  RANLIB="$CLANG22_BIN/llvm-ranlib"
  NM="$CLANG22_BIN/llvm-nm"
  export CLANG22 CLANG22_BIN SDKROOT MACOSX_DEPLOYMENT_TARGET CC CXX AR RANLIB NM
  _pt_rv="$(jdk_pin recaulk)"
  _pt_rd="$(jdk_build_root)/toolchain/recaulk-$_pt_rv"
  jdk_fetch_pkg recaulk "$_pt_rv" "$_pt_rd" || { echo "jdk_toolchain: could not fetch recaulk $_pt_rv" >&2; return 1; }
  RECAULK_LIB="$_pt_rd/lib/librecaulk.a"
  RECAULK_INCLUDE="$_pt_rd/include/recaulk"
  [ -f "$RECAULK_LIB" ] && [ -d "$RECAULK_INCLUDE" ] || {
    echo "jdk_toolchain: recaulk $_pt_rv has no lib/librecaulk.a or include/recaulk" >&2; return 1; }
  export RECAULK_LIB RECAULK_INCLUDE
}

jdk_processinfo_overlay() {
  _pi_cmake="${CMAKE:-$(command -v shipyard-cmake || echo /usr/local/mavergreen/bin/shipyard-cmake)}"
  _pi_out="$(jdk_build_root)/toolchain/processinfo"
  rm -rf "$_pi_out" || return 1
  "$_pi_cmake" -DSDK="$1" -DRECIPES="${RECAULK_LIB%/lib/*}/share/sdk-metadata/recipes.json" \
    -DOUTPUT="$_pi_out" -P "$MAVERICKS_ROOT/build/processinfo.cmake"
}

jdk_boot_jdk() {
  if jdk_host_is_109; then
    _bj=/usr/local/mavergreen/jdk25
    [ -x "$_bj/bin/java" ] && "$_bj/bin/java" -version >/dev/null 2>&1 || {
      echo "jdk_boot_jdk: no working $_bj/bin/java; Mac OS X 10.9 builds with our own JDK 25, install a jdk25 release" >&2
      return 1; }
    printf '%s\n' "$_bj"; return 0
  fi
  _jdk_boot_jdk_pin || return 1
  _bj_tag="$(sed -n 's/^TAG=//p' "$_bj_pin" | tr -d '[:space:]')"
  _bj_sha="$(sed -n 's/^SHA256=//p' "$_bj_pin" | tr -d '[:space:]')"
  [ -n "$_bj_tag" ] && [ -n "$_bj_sha" ] || { echo "jdk_boot_jdk: $_bj_pin needs TAG and SHA256" >&2; return 1; }
  # platform: Temurin release URL path and asset name: jdk-25.0.5+8 -> jdk-25.0.5%2B8,
  #           OpenJDK25U-jdk_<arch>_<os>_hotspot_25.0.5_8.tar.gz, whose home is <tag>/Contents/Home on a Mac and <tag> on Linux
  _bj_asset="OpenJDK25U-jdk_${_bj_plat}_hotspot_$(printf '%s' "${_bj_tag#jdk-}" | tr + _).tar.gz"
  _bj_url="https://github.com/adoptium/temurin25-binaries/releases/download/$(printf '%s' "$_bj_tag" | sed 's/+/%2B/')/$_bj_asset"
  _bj_cache="$(jdk_build_root)/bootjdk-$_bj_sha"
  _bj_home="$_bj_cache/$_bj_tag$_bj_sub"
  if [ ! -x "$_bj_home/bin/java" ]; then
    # shellcheck disable=SC1091
    . "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
    shipyard_fetch_pinned "$_bj_url" "$_bj_sha" "$_bj_cache" "$_bj_asset" >&2 || {
      echo "jdk_boot_jdk: could not fetch $_bj_tag" >&2; return 1; }
    [ -x "$_bj_home/bin/java" ] || { echo "jdk_boot_jdk: $_bj_asset has no $_bj_tag$_bj_sub/bin/java" >&2; return 1; }
  fi
  printf '%s\n' "$_bj_home"
}

_jdk_boot_jdk_pin() {
  if jdk_host_is_linux; then
    [ "$(uname -m)" = x86_64 ] || { echo "jdk_boot_jdk: the pinned Linux boot JDK is x64" >&2; return 1; }
    _bj_pin="$MAVERICKS_ROOT/components/bootjdk/version"; _bj_plat=x64_linux; _bj_sub=; _bj_id=linux-x64
  else
    _bj_pin="$MAVERICKS_ROOT/components/bootjdk-macos/version"; _bj_plat=aarch64_mac; _bj_sub=/Contents/Home; _bj_id=macos-aarch64
  fi
}

jdk_boot_jdk_id() {
  if jdk_host_is_109; then
    _bi="$(sed -n 's/^JAVA_RUNTIME_VERSION="\(.*\)"$/\1/p' "$1/release" 2>/dev/null)"
    [ -n "$_bi" ] || { echo "jdk_boot_jdk_id: $1/release has no JAVA_RUNTIME_VERSION" >&2; return 1; }
    printf 'jdk25-%s\n' "$_bi"; return 0
  fi
  _jdk_boot_jdk_pin || return 1
  printf '%s-%s\n' "$(sed -n 's/^TAG=//p' "$_bj_pin" | tr -d '[:space:]')" "$_bj_id"
}

jdk_cxx_native_flags() {
  # spec: INGREDIENTS.md deviation native-cxx-include -- clang22 22.1.8's libc++ __mbstate_t.h includes
  #       <sys/_types/_mbstate_t.h>, which in the 10.9 SDK uses __darwin_mbstate_t without including
  #       <sys/_types.h>, so <iostream> does not compile; on 10.9 hotspot's adlc includes it
  if jdk_host_is_109; then echo "-include sys/_types.h"; fi
}

jdk_link_flags() {
  [ -n "${RECAULK_LIB:-}" ] && [ -n "${CLANG22:-}" ] || { echo "jdk_link_flags: run jdk_toolchain first" >&2; return 1; }
  # platform: every C++ binary compiles against clang22's libc++ headers, so every link takes clang22's
  #           own libc++.a, hidden, and the system libc++abi, as clang22's portable-ld does (ruling R21);
  #           the 10.9 SDK's libc++ lacks instantiations those headers expect, and clang22's libc++.a
  #           takes aligned_alloc and __cxa_uncaught_exceptions from Recaulk. -nostdlib++ keeps clang++
  #           from adding -lc++ as well. The flags reach C-only links too (libzip, libnet), and
  #           -dead_strip_dylibs drops the load command of any dylib a binary takes no symbol from.
  printf '%s\n' "$RECAULK_LIB -nostdlib++ -Wl,-load_hidden,$CLANG22/lib/libc++.a -lc++abi -Wl,-dead_strip_dylibs -Wl,-U,__availability_version_check -lobjc -framework CoreFoundation -framework Security -framework CoreServices"
}

jdk_build_tool_ldflags() {
  jdk_host_is_109 || return 0
  # spec: PORT.md ruling R56 -- a native build links its C++ build tools (hotspot's adlc) with CXX but
  #       none of --with-extra-ldflags; patches/0019 adds MAVERGREEN_BUILD_TOOL_LDFLAGS to their links
  jdk_link_flags
}

jdk_codesign_shim() {
  jdk_host_is_109 || return 0
  # spec: PORT.md ruling R57 -- OpenJDK runs "codesign --remove-signature FILE" before
  #       "codesign -f -s ... FILE" on every Mach-O it links, and 10.9's codesign refuses the first on
  #       every binary ("unsupported type or version of signature"); -f replaces a signature anyway.
  #       10.9's codesign_allocate (cctools-862) cannot add a signature to an unsigned Mach-O with a
  #       sectionless segment at file offset 0, which lld writes when dead-stripping leaves no code, so
  #       the shim leaves exactly those unsigned and says so.
  mkdir -p "$1" && cat > "$1/codesign" <<'EOF' && chmod +x "$1/codesign" \
    || { echo "jdk_codesign_shim: could not write $1/codesign" >&2; return 1; }
#!/bin/sh
if [ "$#" = 2 ] && [ "$1" = --remove-signature ]; then exit 0; fi
for f; do :; done
if [ "$#" -gt 0 ] && [ -f "$f" ] && /usr/bin/otool -l "$f" 2> /dev/null | /usr/bin/awk '
  function seg() { if (s && n == 0 && o == 0 && z != 0) bad = 1 }
  $1 == "cmd" { seg(); s = ($2 == "LC_SEGMENT" || $2 == "LC_SEGMENT_64"); if ($2 == "LC_CODE_SIGNATURE") cs = 1; n = o = z = -1 }
  $1 == "nsects" { n = $2 + 0 }
  $1 == "fileoff" { o = $2 + 0 }
  $1 == "filesize" { z = $2 + 0 }
  END { seg(); exit !(bad && !cs) }'; then
  echo "codesign: $f left unsigned: its segment at file offset 0 has no sections, so 10.9's codesign_allocate cannot add a signature (PORT.md ruling R57)" >&2
  exit 0
fi
exec /usr/bin/codesign "$@"
EOF
  printf '%s\n' "$1/codesign"
}

jdk_target_args() {
  jdk_host_is_109 || echo --openjdk-target=x86_64-apple-darwin
}

jdk_build_cc() {
  if jdk_host_is_109; then return 0; fi
  if jdk_host_is_linux; then
    [ -n "${CLANG22:-}" ] && [ "$#" -eq 1 ] || { echo "jdk_build_cc: usage: jdk_build_cc DIR, after jdk_toolchain" >&2; return 1; }
    # platform: --with-toolchain-type=clang holds the build compiler to clang too, and configure wants
    #           one executable for each; clang22 targets Linux against the host's libc, libstdc++ and
    #           libgcc, since its Linux archive carries libc++ and compiler-rt for Darwin targets only
    _bc_f="--no-default-config --target=x86_64-unknown-linux-gnu -stdlib=libstdc++ -rtlib=libgcc -unwindlib=libgcc -Wno-unused-command-line-argument"
    mkdir -p "$1" \
      && printf '#!/bin/sh\nexec %s %s "$@"\n' "$CLANG22/bin/clang" "$_bc_f" > "$1/build-clang" \
      && printf '#!/bin/sh\nexec %s %s "$@"\n' "$CLANG22/bin/clang++" "$_bc_f" > "$1/build-clang++" \
      && chmod +x "$1/build-clang" "$1/build-clang++" || { echo "jdk_build_cc: could not write $1/build-clang" >&2; return 1; }
    printf 'BUILD_CC=%s\nBUILD_CXX=%s\n' "$1/build-clang" "$1/build-clang++"
  else
    printf 'BUILD_CC=/usr/bin/clang\nBUILD_CXX=/usr/bin/clang++\n'
  fi
}

jdk_dtrace_check() {
  _dc_rec="$MAVERICKS_ROOT/build/dtrace/sources.sha256"; _dc_bad=0
  [ -f "$_dc_rec" ] || { echo "jdk_dtrace_check: no $_dc_rec" >&2; return 1; }
  _dc_have="$(cd "$1/src/hotspot/os/posix/dtrace" 2>/dev/null && ls ./*.d 2>/dev/null | sed 's|^\./||' | LC_ALL=C sort)"
  _dc_want="$(awk '{ print $2 }' "$_dc_rec" | LC_ALL=C sort)"
  [ "$_dc_have" = "$_dc_want" ] || { echo "jdk_dtrace_check: the source's dtrace providers are '$(echo $_dc_have)', not the recorded '$(echo $_dc_want)'" >&2; _dc_bad=1; }
  while read -r _dc_sum _dc_n; do
    _dc_f="$1/src/hotspot/os/posix/dtrace/$_dc_n"
    [ -f "$_dc_f" ] || continue
    _dc_got="$( (sha256sum "$_dc_f" 2>/dev/null || shasum -a 256 "$_dc_f") | cut -d' ' -f1)"
    [ "$_dc_got" = "$_dc_sum" ] || { echo "jdk_dtrace_check: $_dc_n changed (SHA-256 $_dc_got, recorded $_dc_sum)" >&2; _dc_bad=1; }
  done < "$_dc_rec"
  [ "$_dc_bad" -eq 0 ] || { echo "jdk_dtrace_check: regenerate build/dtrace on Mac OS X 10.9: sh scripts/gen-dtrace-headers.sh" >&2; return 1; }
}

jdk_host_tools() {
  jdk_host_is_linux || return 0
  mkdir -p "$1" || { echo "jdk_host_tools: could not make $1" >&2; return 1; }
  # spec: PORT.md ruling R67 -- configure requires SetFile, xattr and dsymutil of a macosx target; with
  #       --with-native-debug-symbols=none the build calls dsymutil on nothing, so it refuses every call
  printf '%s\n' '#!/bin/sh' 'echo "dsymutil: not on Linux; called with: $*" >&2' 'exit 1' > "$1/dsymutil" \
    && chmod +x "$1/dsymutil" || { echo "jdk_host_tools: could not write $1/dsymutil" >&2; return 1; }
  # spec: PORT.md ruling R67 -- make/MacBundles.gmk runs SetFile -a B on images/jdk-bundle, a Finder
  #       bundle bit on a directory nothing ships (build/package-pkg.sh makes the .jdk from image/), so
  #       that call does nothing and every other call refuses
  printf '%s\n' '#!/bin/sh' \
    'if [ "$#" -eq 3 ] && [ "$1" = -a ] && [ "$2" = B ] && [ -d "$3" ]; then exit 0; fi' \
    'echo "SetFile: not on Linux; called with: $*" >&2' 'exit 1' > "$1/SetFile" && chmod +x "$1/SetFile" \
    || { echo "jdk_host_tools: could not write $1/SetFile" >&2; return 1; }
  # spec: PORT.md ruling R67 -- make/common/FileUtils.gmk's macOS install-file asks xattr -ls of every
  #       file it copies, to clear what a Mac's file carries (com.apple.quarantine); a file made on
  #       Linux carries none, so -ls lists nothing and every other call refuses
  printf '%s\n' '#!/bin/sh' \
    'if [ "$#" -eq 2 ] && [ "$1" = -ls ] && [ -e "$2" ]; then exit 0; fi' \
    'echo "xattr: not on Linux; called with: $*" >&2' 'exit 1' > "$1/xattr" && chmod +x "$1/xattr" \
    || { echo "jdk_host_tools: could not write $1/xattr" >&2; return 1; }
  [ -n "${CLANG22:-}" ] || { echo "jdk_host_tools: run jdk_toolchain first" >&2; return 1; }
  # platform: configure looks for Apple's Mach-O tools by their Xcode names; clang22's llvm-* read and
  #           write Mach-O on Linux, where the host's GNU strip cannot
  for _ht in otool:llvm-otool install_name_tool:llvm-install-name-tool lipo:llvm-lipo strip:llvm-strip \
      nm:llvm-nm ar:llvm-ar ranlib:llvm-ranlib objdump:llvm-objdump; do
    ln -sf "$CLANG22/bin/${_ht#*:}" "$1/${_ht%%:*}" || { echo "jdk_host_tools: could not link $1/${_ht%%:*}" >&2; return 1; }
  done
  sed "s|@STUBS@|$MAVERICKS_ROOT/build/mig|" "$MAVERICKS_ROOT/build/mig/mig.in" > "$1/mig" && chmod +x "$1/mig" \
    || { echo "jdk_host_tools: could not write $1/mig" >&2; return 1; }
  sed "s|@HEADERS@|$MAVERICKS_ROOT/build/dtrace|g" "$MAVERICKS_ROOT/build/dtrace/dtrace.in" > "$1/dtrace" \
    && chmod +x "$1/dtrace" || { echo "jdk_host_tools: could not write $1/dtrace" >&2; return 1; }
  printf '%s\n' "$1"
}

jdk_compat_guard() {
  # platform: libawt_lwawt names controlAccentColor (10.14) only inside patches/0016's
  #           @available(macOS 10.14, *) branch, so 10.9 never sends it.
  MAVERICKS_ALLOW_SELECTORS=controlAccentColor MAVERICKS_ALLOW_ARCHS=x86_64 \
    MAVERICKS_DEVIATIONS_ROOT="$MAVERICKS_ROOT" sh "$SHIPYARD_SCRIPTS/assert_binary_compatible.sh" "$@"
}

jdk_pandoc() {
  if jdk_host_is_109; then
    echo "jdk_pandoc: no pinned pandoc runs on Mac OS X 10.9; this build has no man pages" >&2; return 0
  fi
  if jdk_host_is_linux; then
    [ "$(uname -m)" = x86_64 ] || { echo "jdk_pandoc: the pinned Linux pandoc is the amd64 build" >&2; return 1; }
    _pd_pin="$MAVERICKS_ROOT/components/pandoc/version"
  else
    [ "$(uname -m)" = arm64 ] || { echo "jdk_pandoc: the pinned macOS pandoc is the arm64 build" >&2; return 1; }
    _pd_pin="$MAVERICKS_ROOT/components/pandoc-macos/version"
  fi
  _pd_ver="$(sed -n 's/^VERSION=//p' "$_pd_pin" | tr -d '[:space:]')"
  _pd_sha="$(sed -n 's/^SHA256=//p' "$_pd_pin" | tr -d '[:space:]')"
  [ -n "$_pd_ver" ] && [ -n "$_pd_sha" ] || { echo "jdk_pandoc: $_pd_pin needs VERSION and SHA256" >&2; return 1; }
  # platform: pandoc's Linux tarball unpacks to pandoc-V/bin, its macOS zip to pandoc-V-arm64/bin
  if jdk_host_is_linux; then _pd_asset="pandoc-$_pd_ver-linux-amd64.tar.gz"; _pd_dir="pandoc-$_pd_ver"
  else _pd_asset="pandoc-$_pd_ver-arm64-macOS.zip"; _pd_dir="pandoc-$_pd_ver-arm64"; fi
  _pd_cache="$(jdk_build_root)/pandoc-$_pd_sha"
  _pd_bin="$_pd_cache/$_pd_dir/bin/pandoc"
  if [ ! -x "$_pd_bin" ]; then
    # shellcheck disable=SC1091
    . "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
    shipyard_fetch_verified "https://github.com/jgm/pandoc/releases/download/$_pd_ver/$_pd_asset" \
      "$_pd_sha" "$_pd_cache" "$_pd_asset" >&2 || { echo "jdk_pandoc: could not fetch $_pd_asset" >&2; return 1; }
    case "$_pd_asset" in
      *.zip) (cd "$_pd_cache" && unzip -qo "$_pd_asset") ;;
      *) (cd "$_pd_cache" && tar -xzf "$_pd_asset") ;;
    esac || { echo "jdk_pandoc: could not unpack $_pd_asset" >&2; return 1; }
    [ -x "$_pd_bin" ] || { echo "jdk_pandoc: $_pd_asset has no $_pd_dir/bin/pandoc" >&2; return 1; }
  fi
  printf '%s\n' "$_pd_bin"
}

_jdk_jtreg_pins() {
  _jt_tag="$(sed -n 's/^TAG=//p' "$MAVERICKS_ROOT/components/jtreg/version" | tr -d '[:space:]')"
  _jt_sha="$(sed -n 's/^SHA256=//p' "$MAVERICKS_ROOT/components/jtreg/version" | tr -d '[:space:]')"
  [ -n "$_jt_tag" ] && [ -n "$_jt_sha" ] || { echo "jdk_jtreg: components/jtreg/version needs TAG and SHA256" >&2; return 1; }
  _jt_deps="$MAVERICKS_ROOT/components/jtreg/deps"
  _jt_dtag="$(sed -n 's/^TAG=//p' "$_jt_deps" 2>/dev/null | tr -d ' \t\r')"
  [ "$_jt_dtag" = "$_jt_tag" ] || {
    echo "jdk_jtreg: components/jtreg/deps is for ${_jt_dtag:-no jtreg}, not $_jt_tag; run sh scripts/pin-jtreg-deps.sh" >&2; return 1; }
  _jt_ver="${_jt_tag#jtreg-}"
  _jt_cache="$(jdk_build_root)/jtreg-$_jt_sha"
  # platform: GitHub's tarball of tag jtreg-8+2 extracts to jtreg-jtreg-8-2, the tag with + made -
  _jt_src="$_jt_cache/jtreg-$(printf '%s' "$_jt_tag" | tr + -)"
  _jt_home="$_jt_cache/jtreg"
  _jt_dcache="$(jdk_build_root)/jtreg-deps"
}
jdk_jtreg_fetch() {
  _jdk_jtreg_pins || return 1
  # shellcheck disable=SC1091
  . "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
  if [ ! -d "$_jt_src" ]; then
    shipyard_fetch_pinned "https://github.com/openjdk/jtreg/archive/refs/tags/$_jt_tag.tar.gz" \
      "$_jt_sha" "$_jt_cache" "$_jt_tag.tar.gz" >&2 || { echo "jdk_jtreg: could not fetch $_jt_tag" >&2; return 1; }
  fi
  mkdir -p "$_jt_dcache"
  while read -r _jt_p _jt_s _jt_us; do
    case "$_jt_p" in TAG=*|'') continue ;; esac
    _jt_ok=no; _jt_left="$_jt_us"
    # platform: every URL but the last gets 2 tries, so a host that is down (archive.apache.org, for
    #           GitHub's runners) costs seconds, not shipyard_curl's full backoff, before its mirror; set in
    #           a subshell, since /bin/sh keeps an assignment prefixed to a function call, exported
    for _jt_u in $_jt_us; do
      _jt_left="${_jt_left#"$_jt_u"}"; _jt_left="${_jt_left# }"
      if [ -n "$_jt_left" ]; then
        if (SHIPYARD_FETCH_TRIES=2; export SHIPYARD_FETCH_TRIES
            shipyard_fetch_verified "$_jt_u" "$_jt_s" "$_jt_dcache" "$_jt_s") >&2; then _jt_ok=yes; break; fi
      elif shipyard_fetch_verified "$_jt_u" "$_jt_s" "$_jt_dcache" "$_jt_s" >&2; then _jt_ok=yes; break
      fi
    done
    [ "$_jt_ok" = yes ] || { echo "jdk_jtreg: could not fetch $_jt_p from any of: $_jt_us" >&2; return 1; }
  done < "$_jt_deps"
}
jdk_jtreg() {
  [ $# -eq 1 ] && [ -x "$1/bin/java" ] || { echo "jdk_jtreg: usage: jdk_jtreg JDK_HOME (a JDK with bin/java)" >&2; return 1; }
  _jdk_jtreg_pins || return 1
  if [ ! -x "$_jt_home/bin/jtreg" ]; then
    jdk_jtreg_fetch || return 1
    [ -f "$_jt_src/make/build.sh" ] || { echo "jdk_jtreg: $_jt_tag.tar.gz has no $(basename "$_jt_src")/make/build.sh" >&2; return 1; }
    while read -r _jt_p _jt_s _jt_us; do
      case "$_jt_p" in TAG=*|'') continue ;; esac
      mkdir -p "$(dirname "$_jt_src/build/deps/$_jt_p")" && cp "$_jt_dcache/$_jt_s" "$_jt_src/build/deps/$_jt_p" || {
        echo "jdk_jtreg: could not place $_jt_p" >&2; return 1; }
    done < "$_jt_deps"
    _jt_no="$_jt_cache/no-download"
    printf '#!/bin/sh\necho "jdk_jtreg: jtreg'"'"'s build.sh tried to download: $*; pin it in components/jtreg/deps (scripts/pin-jtreg-deps.sh)" >&2\nexit 1\n' > "$_jt_no"
    chmod +x "$_jt_no"
    # platform: build.sh takes WGET and CURL from the environment and, with --skip-download, downloads
    #           only what is not already in build/deps; its SHA-1 checks still run
    (cd "$_jt_src" && WGET="$_jt_no" CURL="$_jt_no" JTREG_BUILD_NUMBER="${_jt_ver##*+}" JTREG_VERSION_STRING="$_jt_ver" \
      bash make/build.sh --jdk "$1" --skip-download) >&2 || { echo "jdk_jtreg: make/build.sh failed for $_jt_tag" >&2; return 1; }
    rm -rf "$_jt_home" && mv "$_jt_src/build/images/jtreg" "$_jt_home" || { echo "jdk_jtreg: no build/images/jtreg from $_jt_tag" >&2; return 1; }
  fi
  printf '%s\n' "$_jt_home"
}

jdk_ca_certs() {
  _cc_v="$(jdk_pin ca-certs)"
  _cc_d="$(jdk_build_root)/toolchain/ca-certs-$_cc_v"
  jdk_fetch_pkg ca-certs "$_cc_v" "$_cc_d" || { echo "jdk_ca_certs: could not fetch ca-certs $_cc_v" >&2; return 1; }
  _cc_t="$_cc_d/share/ca-certs/trusted"
  ls "$_cc_t"/*.pem >/dev/null 2>&1 || { echo "jdk_ca_certs: ca-certs $_cc_v has no share/ca-certs/trusted/*.pem" >&2; return 1; }
  printf '%s\n' "$_cc_t"
}

# spec: tests/gnu-mirrors-test.sh -- ftp.gnu.org alone timed out seven times and stopped a release (run
#       51758221083, 2026-12-25), so GNU's mirror redirector and kernel.org come first; the pinned SHA256,
#       not the host, is what is trusted
JDK_GNU_MIRRORS="${JDK_GNU_MIRRORS:-https://ftpmirror.gnu.org/gnu https://mirrors.kernel.org/gnu https://ftp.gnu.org/gnu}"
jdk_gnu_fetch() ( # NAME VERSION SHA256 DIR: DIR/NAME-VERSION, unpacked from the first mirror serving SHA256
  # shellcheck disable=SC1091
  . "$SHIPYARD_SCRIPTS/mavericks_fetch.sh"
  _gf_t="$1-$2.tar.gz"; _gf_n=$1; _gf_sha=$3; _gf_d=$4
  set --
  for _gf_m in $JDK_GNU_MIRRORS; do set -- "$@" "$_gf_m/$_gf_n/$_gf_t"; done
  # spec: tests/gnu-mirrors-test.sh -- a host that is down gets 3 tries, not 7: the next mirror is the retry
  SHIPYARD_FETCH_TRIES="${SHIPYARD_FETCH_TRIES:-3}"
  mkdir -p "$_gf_d" && shipyard_fetch_verified_any "$_gf_sha" "$_gf_d/$_gf_t" "$@" \
    && shipyard_fetch_pinned "$1" "$_gf_sha" "$_gf_d" "$_gf_t"
)

# spec: PORT.md ruling R53 -- configure's autoconf is a pinned, fetched build input, not whatever a host
#       happens to have on PATH
jdk_autoconf() {
  _ac_v="$(sed -n 's/^VERSION=//p' "$MAVERICKS_ROOT/components/autoconf/version" | tr -d '[:space:]')"
  _ac_sha="$(sed -n 's/^SHA256=//p' "$MAVERICKS_ROOT/components/autoconf/version" | tr -d '[:space:]')"
  _m4_v="$(sed -n 's/^VERSION=//p' "$MAVERICKS_ROOT/components/m4/version" | tr -d '[:space:]')"
  _m4_sha="$(sed -n 's/^SHA256=//p' "$MAVERICKS_ROOT/components/m4/version" | tr -d '[:space:]')"
  [ -n "$_ac_v" ] && [ -n "$_ac_sha" ] && [ -n "$_m4_v" ] && [ -n "$_m4_sha" ] || {
    echo "jdk_autoconf: components/autoconf/version and components/m4/version need VERSION and SHA256" >&2; return 1; }
  if jdk_host_is_linux; then _ac_cc="$(command -v cc || true)"; _ac_perl="$(command -v perl || true)"
  else _ac_cc=/usr/bin/clang; _ac_perl=/usr/bin/perl; fi
  [ -n "$_ac_cc" ] && [ -x "$_ac_cc" ] && [ -n "$_ac_perl" ] && [ -x "$_ac_perl" ] || {
    echo "jdk_autoconf: building GNU m4 and autoconf needs the host's C compiler and perl (${_ac_cc:-cc}, ${_ac_perl:-perl})" >&2; return 1; }
  _ac_root="$(jdk_build_root)/toolchain"
  _ac_pre="$_ac_root/autoconf-$_ac_v-$(printf '%s' "$_ac_sha" | cut -c1-12)-m4-$_m4_v-$(printf '%s' "$_m4_sha" | cut -c1-12)"
  if [ ! -f "$_ac_pre/.complete" ]; then
    _m4_src="$_ac_root/src-$_m4_sha/m4-$_m4_v"
    _ac_src="$_ac_root/src-$_ac_sha/autoconf-$_ac_v"
    for _ac_p in "m4 $_m4_v $_m4_sha" "autoconf $_ac_v $_ac_sha"; do
      set -- $_ac_p
      [ -d "$_ac_root/src-$3/$1-$2" ] && continue
      jdk_gnu_fetch "$1" "$2" "$3" "$_ac_root/src-$3" >&2 \
        || { echo "jdk_autoconf: could not fetch $1-$2.tar.gz" >&2; return 1; }
    done
    rm -rf "$_ac_pre" "$_ac_root/build-m4-$_m4_v" "$_ac_root/build-autoconf-$_ac_v"
    mkdir -p "$_ac_root/build-m4-$_m4_v" "$_ac_root/build-autoconf-$_ac_v"
    _ac_jobs="$(jdk_ncpu)"
    # platform: jdk_toolchain exports CC, SDKROOT and MACOSX_DEPLOYMENT_TARGET for the x86_64 10.9 target,
    #           and configure and make read them from the environment.
    ( unset CC CXX CPP CFLAGS CXXFLAGS CPPFLAGS LDFLAGS SDKROOT MACOSX_DEPLOYMENT_TARGET M4 AUTOCONF AUTOM4TE
      cd "$_ac_root/build-m4-$_m4_v" \
        && "$_m4_src/configure" --prefix="$_ac_pre" --disable-nls CC="$_ac_cc" \
        && make -j"$_ac_jobs" && make install \
        && cd "$_ac_root/build-autoconf-$_ac_v" \
        && "$_ac_src/configure" --prefix="$_ac_pre" M4="$_ac_pre/bin/m4" PERL="$_ac_perl" \
        && make && make install ) >&2 || { echo "jdk_autoconf: building GNU m4 $_m4_v and autoconf $_ac_v failed" >&2; return 1; }
    rm -rf "$_ac_root/build-m4-$_m4_v" "$_ac_root/build-autoconf-$_ac_v"
    [ -x "$_ac_pre/bin/autoconf" ] && [ -x "$_ac_pre/bin/m4" ] || { echo "jdk_autoconf: no bin/autoconf or bin/m4 in $_ac_pre" >&2; return 1; }
    : > "$_ac_pre/.complete"
  fi
  printf '%s\n' "$_ac_pre/bin/autoconf"
}
