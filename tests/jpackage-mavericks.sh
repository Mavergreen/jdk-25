#!/bin/sh
# platform: macOS-only -- jpackage emits Mac bundles and invokes the host's packaging tools.
# usage: JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/jpackage-mavericks.sh
set -eu
if [ -z "${JDK_HOME:-}" ]; then echo "SKIP jpackage-mavericks: JDK_HOME is unset"; exit 77; fi
if [ "$(uname -s)" != Darwin ] || [ "$(uname -r | cut -d. -f1)" != 13 ]; then
  echo "SKIP jpackage-mavericks: this is not Mac OS X 10.9"; exit 77
fi
J="$(cd "$JDK_HOME" && pwd -P)"
T="$(mktemp -d /private/tmp/jpackage.XXXXXX)"
trap 'rm -rf "$T"' EXIT
trap 'exit 1' HUP INT TERM
cd "$T"
mkdir input out
cat > Hello.java <<'JAVA'
public class Hello {
    public static void main(String[] args) {
        System.out.println("hello from " + System.getProperty("java.home"));
    }
}
JAVA
"$J/bin/javac" Hello.java
"$J/bin/jar" --create --file input/hello.jar --main-class Hello Hello.class
fail() { echo "FAIL jpackage-mavericks: $*" >&2; exit 1; }
"$J/bin/jpackage" --type app-image --name JPackageSmoke --input input --main-jar hello.jar \
  --add-modules java.base --dest out
app="$T/out/JPackageSmoke.app"
floor="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$app/Contents/Info.plist")"
[ "$floor" = 10.9.5 ] || fail "the app declares a $floor minimum"
hello="$("$app/Contents/MacOS/JPackageSmoke")"
[ "$hello" = "hello from $app/Contents/runtime/Contents/Home" ] || fail "launcher said '$hello'"
echo "ok app-image: $hello (minimum $floor)"

"$J/bin/jpackage" --type pkg --app-image "$app" --dest out
/usr/sbin/pkgutil --expand out/JPackageSmoke-1.0.pkg expanded
/usr/bin/lsbom -s expanded/JPackageSmoke-app.pkg/Bom > files
for file in MacOS/JPackageSmoke app/hello.jar runtime/Contents/Home/lib/modules; do
  grep -Fxq "./JPackageSmoke.app/Contents/$file" files || fail "pkg missing $file"
done
echo "ok pkg: launcher, application jar and Java runtime"

# platform: keep the guest test independent of Finder by omitting icon arrangement.
mkdir resources
echo 'return' > resources/JPackageSmoke-dmg-setup.scpt
"$J/bin/jpackage" --type dmg --app-image "$app" --dest out --resource-dir resources
/usr/bin/hdiutil verify out/JPackageSmoke-1.0.dmg -quiet || fail "DMG verification failed"
echo "PASS: jpackage-mavericks (app-image, pkg and dmg)"
