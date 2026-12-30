# Packaging a Java app on Mavericks

Use the Mavergreen JDK's `jpackage` to make an unsigned app, installer package or disk image.
For a jar with a `Main-Class` in its manifest, put the jar and its dependencies in `input/`.
Run the following in the directory containing `input/`.

```sh
JDK_HOME=/usr/local/mavergreen/jdk25
"$JDK_HOME/bin/jpackage" --type app-image --name Hello --input input \
  --main-jar hello.jar --add-modules java.base --dest out
out/Hello.app/Contents/MacOS/Hello
"$JDK_HOME/bin/jpackage" --type pkg --app-image out/Hello.app --dest out
"$JDK_HOME/bin/jpackage" --type dmg --app-image out/Hello.app --dest out
```

This example needs only `java.base`. Include additional modules your app needs, such as
`java.desktop` for Swing. The default app plist specifies a minimum of Mac OS X 10.9.5.
Compatibility of your own code and any native libraries remains your responsibility.

## What was tested

On 2026-12-30, on Mac OS X 10.9.5 with JDK 25.0.5.1+2-mavericks.29, the unmodified
`jpackage --type app-image --name JPackageSmoke --input input --main-jar hello.jar --add-modules java.base --dest out --verbose`
failed at `/usr/bin/codesign --remove-signature` on the new runtime's `lib/jspawnhelper`
with exit code 1. Patch 0033 omits automatic ad-hoc signing for unsigned builds on Mavericks.
With only that change, `/usr/libexec/PlistBuddy -c Print out/JPackageSmoke.app/Contents/Info.plist`
still printed `LSMinimumSystemVersion = 10.11`. Patch 0033 also changes the app template.

On the same Mac, with the patched class and template supplied to each `jpackage` invocation
via `-J--patch-module=jdk.jpackage=<compiled-directory>`, the default DMG build printed
`Succeeded in building Mac DMG Package package`. The smoke test uses a minimal disk-image
setup script so it can run without Finder. Run it against a JDK built with the patch using

```sh
JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/jpackage-mavericks.sh
```

The patched test reported `PASS: jpackage-mavericks (app-image, pkg and dmg)`.
It checks the app's minimum system version, runs its executable and checks the bundled
`java.home`, expands the package to check its bill of materials, and runs `hdiutil verify`
on the disk image. It does not install anything. Finder launch, installation, and explicit
signing with `--mac-sign` are unverified.
