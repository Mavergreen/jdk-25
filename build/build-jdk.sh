#!/bin/sh
# platform: host-agnostic
#   usage: sh build/build-jdk.sh
#          Builds the x86_64 Mac OS X 10.9 JDK: cross on x86_64 Linux (CI's build) or an arm64 Mac,
#          natively on Mac OS X 10.9 (jdk_boot_jdk, jdk_toolchain, jdk_target_args).
#          Fetches the pinned source into $(jdk_build_root)/src, applies patches/ with shipyard's
#          apply_patches.sh, configures and builds `make images` in $(jdk_build_root)/build, and
#          replaces $(jdk_build_root)/image with the JDK home and $(jdk_build_root)/test-natives with
#          the test natives (hotspot/gtest and both roots’ jtreg/native: tests/jtreg.sh's
#          JTREG_NATIVEPATH).
#          Writes $(jdk_build_root)/build-info.txt, whose host says where it was built.
#          On Mac OS X 10.9 the build is native (docs/NATIVE-BUILD.md): the installed jdk25 boots it,
#          the installed clang22 compiles it, and configure gets no --openjdk-target.
#          JDK_MAKE_JOBS sets make's job count (default: the host's CPU count).
set -eu
SELF="$(cd "$(dirname "$0")" && pwd)"
MAVERICKS_ROOT="$(cd "$SELF/.." && pwd)"; export MAVERICKS_ROOT
. "$SELF/toolchain.sh"

die() { echo "build-jdk: $*" >&2; exit 1; }

root="$(jdk_build_root)"
mkdir -p "$root"
jdk_toolchain || die "jdk_toolchain failed"
boot="$(jdk_boot_jdk)" || die "jdk_boot_jdk failed"
sdk="$SDKROOT"
# platform: configure requires CC and CXX to name one executable (TOOLCHAIN_FIND_COMPILER rejects
#           "path flags..."), so each carries jdk_toolchain's command line in a wrapper.
wrap="$root/toolchain/wrap"
mkdir -p "$wrap"
printf '#!/bin/sh\nexec %s "$@"\n' "$CC" > "$wrap/clang"
printf '#!/bin/sh\nexec %s "$@"\n' "$CXX" > "$wrap/clang++"
chmod +x "$wrap/clang" "$wrap/clang++"
CC="$wrap/clang"; CXX="$wrap/clang++"; export CC CXX
# platform: xcrun's /usr/bin/clang, which configure uses for the aarch64 build JDK, reads SDKROOT and
#           MACOSX_DEPLOYMENT_TARGET from the environment; left exported they aim that host build at the
#           10.9 SDK. The target build gets both as configure arguments instead.
unset SDKROOT MACOSX_DEPLOYMENT_TARGET
# spec: PORT.md ruling R67 -- on Linux configure and make find Apple's Mach-O tools, and stand-ins for
#       SetFile, xattr, dsymutil and mig, first on PATH
tools="$(jdk_host_tools "$root/toolchain/host-tools")" || die "jdk_host_tools failed"
[ -z "$tools" ] || { PATH="$tools:$PATH"; export PATH; }

full="$(sh "$SHIPYARD_SCRIPTS/resolve-version.sh" auto)" || die "resolve-version.sh failed"
n="${full##*-mavericks.}"
case "$n" in ''|*[!0-9]*) die "version '$full' has no -mavericks.N" ;; esac

src="$root/src"
sh "$SELF/fetch-jdk.sh" "$src"
sh "$SHIPYARD_SCRIPTS/apply_patches.sh" "$src" "$MAVERICKS_ROOT/patches"

# platform: one word (-isystem<dir>), so the AppKit natives' CFLAGS_FILTER_OUT can remove exactly it:
#           Recaulk's headers back-fill the 10.9 SDK and redeclare what the 11.3 SDK already has
#           (pthread/qos.h's qos_class_t).
rflags="-isystem$RECAULK_INCLUDE"
props_overlay="$(jdk_processinfo_overlay "$sdk")" || die "jdk_processinfo_overlay failed"
# spec: PORT.md ruling R21 -- jdk_link_flags: Recaulk, clang22's libc++.a hidden and libc++abi, on every link
lflags="$(jdk_link_flags)" || die "jdk_link_flags failed"
# spec: PORT.md ruling R56 -- on Mac OS X 10.9 the build tools link through that route too, by
#       patches/0019's MAVERGREEN_BUILD_TOOL_LDFLAGS; the cross build leaves it unset
btflags="$(jdk_build_tool_ldflags)" || die "jdk_build_tool_ldflags failed"
if [ -n "$btflags" ]; then MAVERGREEN_BUILD_TOOL_LDFLAGS="$btflags"; export MAVERGREEN_BUILD_TOOL_LDFLAGS
else unset MAVERGREEN_BUILD_TOOL_LDFLAGS; fi
vflags="-mmacosx-version-min=10.9"
repo_url=https://github.com/Mavergreen/jdk-25

. "$MAVERICKS_ROOT/components/jdk/version"

# spec: PORT.md ruling R67 -- on Linux, configure finds jdk_host_tools' dtrace, which copies the hotspot
#       DTrace headers Mac OS X 10.9's dtrace made; they hold only for the .d files they were made from
if jdk_host_is_linux; then
  jdk_dtrace_check "$src" || die "build/dtrace's headers were made from other dtrace providers than this source's"
fi
# spec: PORT.md ruling R67 and patches/0027 -- a cross build copies in the classlist and jli trace that
#       HelloClasslist wrote on Mac OS X 10.9 (build/link-opt/), never ones its build JDK's host writes;
#       a native 10.9 build writes its own. JDK_LINK_OPT=bootstrap builds without them, only to make the
#       image scripts/gen-link-opt.sh needs after an upstream bump; tests/link-opt-test.sh fails until
#       build/link-opt/ is regenerated.
unset MAVERGREEN_LINK_OPT_DIR
if ! jdk_host_is_109; then
  lo="$MAVERICKS_ROOT/build/link-opt"
  lref="$(sed -n 's/^jdk-ref=//p' "$lo/source" 2>/dev/null)"
  if [ "$lref" = "$REF@$DIGEST" ]; then
    MAVERGREEN_LINK_OPT_DIR="$lo"; export MAVERGREEN_LINK_OPT_DIR
  elif [ "${JDK_LINK_OPT:-}" = bootstrap ]; then
    echo "build-jdk: JDK_LINK_OPT=bootstrap: the classlist and jli trace come from this host's build JDK; do not ship this image" >&2
  else
    die "build/link-opt is for ${lref:-nothing}, not $REF@$DIGEST: build with JDK_LINK_OPT=bootstrap, then run sh scripts/gen-link-opt.sh IMAGE on Mac OS X 10.9 and commit build/link-opt"
  fi
fi

# platform: configure makes man pages only with pandoc, which it reads as a VAR=value argument; jdk_pandoc
#           prints nothing on Mac OS X 10.9, where no pinned pandoc runs (ruling R19).
pandoc="$(jdk_pandoc)" || die "jdk_pandoc failed"
# platform: the jdk source's configure generates itself with the autoconf it finds as AUTOCONF, else the
#           first autoconf on PATH.
AUTOCONF="$(jdk_autoconf)" || die "jdk_autoconf failed"
export AUTOCONF
# spec: ruling R34 -- lib/security/cacerts holds the family ca-certs release's trusted roots, not
#       upstream's list; GenerateCacerts makes one entry per file, aliased "<file name> [jdk]".
roots="$(jdk_ca_certs)" || die "jdk_ca_certs failed"
cacerts="$root/cacerts"
rm -rf "$cacerts"
"$boot/bin/java" "$SELF/CacertsAliases.java" "$roots" "$src/src/java.base/share/data/cacerts" "$cacerts" \
  || die "naming ca-certs roots failed"
gtest="$root/googletest"
rm -rf "$gtest"
sh "$SELF/fetch-gtest.sh" "$root/downloads" "$gtest" || die "fetch-gtest failed"
target="$(jdk_target_args)"
buildcc="$(jdk_build_cc "$wrap")" || die "jdk_build_cc failed"
# spec: PORT.md ruling R57 -- on Mac OS X 10.9 configure's CODESIGN is jdk_codesign_shim's; the cross
#       build passes none and keeps the codesign configure finds
codesign="$(jdk_codesign_shim "$wrap")" || die "jdk_codesign_shim failed"
# spec: PORT.md rulings R28 and R55 -- the image ships no default CDS archive and the pkg's postinstall
#       writes it (R28); a cross build cannot make one and a native one would, so --disable-cds-archive
#       keeps the two images alike (R55).
# spec: PORT.md ruling R58 -- lib/classlist lists the classes HelloClasslist loads, and formatting a date
#       in a time zone with transitions loads sun.util.calendar.ZoneInfoFile$Checksum too; UTC, as on CI's
#       runners, makes the classlist the same wherever the build runs
TZ=UTC; export TZ
jobs="${JDK_MAKE_JOBS:-$(jdk_ncpu)}"
vargs="--with-version-pre= --with-version-build=${REF##*+} --with-version-opt=mavericks.$n"
# spec: PORT.md ruling R67 -- configure works out one set of OS defines, the target's, for the target and
#       the build JDK a cross build makes alike; a build JDK for Linux made with Darwin's does not compile.
#       So on Linux the same patched source is configured for Linux on its own, built there as a
#       headless JDK of the same version, and given to the cross build as --with-build-jdk. It ships
#       nothing, and jdk_host_tools' dtrace on PATH makes Darwin headers, so its DTrace is off.
buildjdk=
if jdk_host_is_linux; then
  bjout="$root/buildjdk"
  rm -rf "$bjout"; mkdir -p "$bjout"
  # shellcheck disable=SC2086  # vargs is words without spaces
  (cd "$bjout" && bash "$src/configure" \
    --with-boot-jdk="$boot" \
    --with-toolchain-type=clang \
    --with-native-debug-symbols=none \
    --disable-warnings-as-errors \
    --enable-headless-only \
    --disable-dtrace \
    $vargs \
    --with-vendor-name=Mavergreen \
    CC="$wrap/build-clang" CXX="$wrap/build-clang++") > "$bjout/configure.log" 2>&1 \
    || { tail -30 "$bjout/configure.log" >&2; die "the Linux build JDK's configure failed (see $bjout/config.log)"; }
  # platform: with an external build JDK, make/GenerateLinkOptData.gmk runs that JDK's bin/java
  #           -XX:DumpLoadedClassList to write the shipped lib/classlist, which an exploded JDK refuses,
  #           so the build JDK is a jlinked image. Main.gmk's image and jmod targets build every
  #           module's natives whatever JAVA_MODULES says, so it is the whole headless jdk-image.
  make -C "$bjout" JOBS="$jobs" LOG=warn jdk-image || die "the Linux build JDK failed to build"
  "$bjout/images/jdk/bin/jlink" --version > /dev/null || die "the Linux build JDK's jlink does not run"
  buildjdk="--with-build-jdk=$bjout/images/jdk"
fi
out="$root/build"
rm -rf "$out"; mkdir -p "$out"
# platform: configure takes the first clang on PATH as BUILD_CC for the build JDK, and on a
#           Mavergreen Mac that is /usr/local/mavergreen/bin/clang, which targets x86_64 10.9; the
#           build JDK's tools (adlc) then cannot run on the host. configure reads BUILD_CC and
#           BUILD_CXX only as VAR=value arguments, not from the environment, so jdk_build_cc names them.
# shellcheck disable=SC2086  # buildcc is VAR=value words without spaces, or nothing
(cd "$out" && bash "$src/configure" \
  ${target:+"$target"} \
  --with-boot-jdk="$boot" \
  --with-sysroot="$sdk" \
  --with-toolchain-type=clang \
  --with-extra-cflags="$vflags $rflags -ivfsoverlay$props_overlay" \
  --with-extra-cxxflags="$vflags $rflags" \
  --with-extra-ldflags="$vflags -fuse-ld=lld $lflags" \
  --with-native-debug-symbols=none \
  --disable-cds-archive \
  --with-gtest="$gtest" \
  --with-cacerts-src="$cacerts" \
  --disable-warnings-as-errors \
  $vargs \
  ${buildjdk:+"$buildjdk"} \
  --with-vendor-name=Mavergreen \
  --with-vendor-url="$repo_url" \
  --with-vendor-bug-url="$repo_url/issues" \
  --with-vendor-vm-bug-url="$repo_url/issues" \
  $buildcc ${pandoc:+"PANDOC=$pandoc"} ${codesign:+"CODESIGN=$codesign"}) || die "configure failed (see $out/config.log)"

# platform: libawt_lwawt, libosxui, libosxapp and libsplashscreen use AppKit declarations from 10.10-11.0
#           that the 10.9 SDK lacks, so they alone compile and link against the family's pinned 11.3 SDK
#           (fetch_sdk.sh's arm64 pin) at deployment target 10.9, through the patches/ hook that reads
#           MAVERGREEN_APPKIT_SDK. INGREDIENTS.md declares each as an sdk-pin deviation, and the compat
#           guard still checks their imports and selectors against 10.9.
appkit_sdk="$(sh "$SHIPYARD_SCRIPTS/fetch_sdk.sh" --arch arm64)" || die "fetch_sdk.sh --arch arm64 failed"
MAVERGREEN_APPKIT_SDK="$appkit_sdk"; MAVERGREEN_APPKIT_CFLAGS_FILTER_OUT="$rflags"
export MAVERGREEN_APPKIT_SDK MAVERGREEN_APPKIT_CFLAGS_FILTER_OUT

make -C "$out" JOBS="$jobs" images || die "make images failed"
# spec: ruling R29 -- the JNI libraries and launchers jtreg tests load, which tests/jtreg.sh passes
#       by -nativepath: the native part of make test-image only, not its compiled test classes.
# spec: ruling R39 -- test-image-lib-native builds test/lib's natives (libVThreadPinner, which the
#       virtual-thread pinning tests load) and make/test/BuildTestLibNative.gmk copies them into both
#       roots' jtreg/native, so the copy below carries them.
make -C "$out" JOBS="$jobs" test-image-hotspot-gtest test-image-hotspot-jtreg-native test-image-jdk-jtreg-native test-image-lib-native \
  || die "make test-image-hotspot-gtest test-image-hotspot-jtreg-native test-image-jdk-jtreg-native test-image-lib-native failed"

img="$out/images/jdk"
[ -x "$img/bin/java" ] || die "make images left no $img/bin/java"
rm -rf "$root/image"
cp -pR "$img" "$root/image"
rm -rf "$root/test-natives"
for r in hotspot jdk; do
  [ -d "$out/images/test/$r/jtreg/native" ] || die "make left no $out/images/test/$r/jtreg/native"
  mkdir -p "$root/test-natives/$r/jtreg"
  cp -pR "$out/images/test/$r/jtreg/native" "$root/test-natives/$r/jtreg/native"
done
cp -pR "$out/images/test/hotspot/gtest" "$root/test-natives/hotspot/"

features="$(sed -n 's/^JVM_FEATURES_server *:= *//p' "$out/spec.gmk" | tr ' ' ',')"
# spec: ruling R35 -- each SDK is recorded as its directory and the SHA-256 fetch_sdk.sh verified its
#       tarball against: shipyard's pin, or MAVERICKS_SDK_SHA256 over it.
# shellcheck disable=SC1091
. "$SHIPYARD_SCRIPTS/sdk-pins.sh"
# shellcheck disable=SC2046  # the pin is four space-free words by construction
sdk_pin() { set -- $(shipyard_sdk_pin "$1"); printf '%s@sha256:%s\n' "$4" "${MAVERICKS_SDK_SHA256:-$2}"; }
if [ "$(uname -s)" = Darwin ]; then
  # platform: guarded macOS-only call -- uname -s is Darwin
  host="$(uname -m)-macos$(sw_vers -productVersion)"
else
  host="$(uname -m)-$(uname -s | tr '[:upper:]' '[:lower:]')"
fi
sh "$SHIPYARD_SCRIPTS/build-info.sh" "$root/build-info.txt" \
  "upstream=$(sh "$MAVERICKS_ROOT/build/derive-upstream-version.sh" --print)" \
  "jdk-ref=$REF@$DIGEST" \
  "host=$host" \
  "bootjdk=$(jdk_boot_jdk_id "$boot")" \
  "clang22=$(jdk_pin clang22)" \
  "recaulk=$(jdk_pin recaulk)" \
  "sdk=$(sdk_pin x86_64)" \
  "appkit-sdk=$(sdk_pin arm64)" \
  "ca-certs=$(jdk_pin ca-certs)" \
  "ca-certs-roots=$(find "$roots" -name '*.pem' | wc -l | tr -d ' ')" \
  "pandoc=$(if [ -n "$pandoc" ]; then sed -n 's/^VERSION=//p' "$MAVERICKS_ROOT/components/pandoc/version"; else echo none; fi)" \
  "features=$features"
echo "build-jdk: $root/image"
