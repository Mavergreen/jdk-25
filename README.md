# JDK 25 for Mavericks

JDK 25 for Mac OS X 10.9 Mavericks, based on the OpenJDK source code. This is an unofficial community
build, not affiliated with or endorsed by Oracle or the OpenJDK Community.

## TLS trust

Install [ca-certs](https://github.com/Mavergreen/ca-certs) 3.135.0-mavericks.8 or newer
and [binary-backports](https://github.com/Mavergreen/binary-backports) 20261214.2 or newer
before installing this JDK.

SunJSSE reads ca-certs’ combined Keychain and bundle trust once per JVM. Restart Java applications
after changing trust in Keychain Access. To block a root, mark it **Never Trust**. Certificate
denials also apply when an application supplies its own roots or pins a key.

If the compiled store is unreadable or malformed, TLS certificate checks fail. A missing
ca-certs trust directory produces a warning and leaves JDK defaults in effect.
`keytool -list -cacerts` still shows the bundled snapshot.

## Building applications

[Gradle and Kotlin on Mavericks](docs/GRADLE-KOTLIN.md) covers building and testing Java and
Kotlin applications with upstream distributions. Gradle picks up edits on the next build
even though native file watching is unavailable.

[Packaging a Java app](docs/JPACKAGE.md) shows how to use `jpackage` to create an unsigned
`.app`, `.pkg` or `.dmg` with a bundled runtime on 10.9.5.

## GUI included

AWT, Swing and Java2D work: Java programs open native-looking windows, put their menus in the menu
bar at the top of the screen, and draw through OpenGL (Mac OS X 10.9 has no Metal). Opening a window
needs someone logged in at the Mac.

How the GUI is tested:

- **By hand, on real 10.9:** a Mac Pro (Late 2013) running 10.9.5, with SwingSet2's demos, both
  look-and-feels, and the native print dialog's PDF button.
- **By GuiSmoke, on real 10.9 under a console login:** `tests/smoke-gui.sh` opens a window and checks
  painting, the screen menu bar, resizing, full screen, typing, fonts, the clipboard, drag and drop,
  the Dock badge, `Desktop.open` and printing to a file.
- **In CI:** a Mavericks guest with an Aqua session runs JavaFX and checks the Swing
  [accessibility tree](docs/ACCESSIBILITY.md), file destinations and application packaging.
  The headless guests run the JDK and HotSpot tests.

See [JavaFX on Mavericks](docs/JAVAFX.md) for window styles, scaling, clipboard and drag tests,
VoiceOver, and the native dependencies blocking media and WebView.

## Limitations

- **VoiceOver:** Swing now exposes controls to Mavericks through AppKit's legacy accessibility
  API. Automated checks inspect the controls and actions. Spoken output still needs a listening test.
- **Printing to a file:** use the PDF button in the Mac print dialog. The cross-platform dialog
  now reports an error if a print service discards a requested file destination.

---

Java and OpenJDK are trademarks or registered trademarks of Oracle and/or its affiliates.
