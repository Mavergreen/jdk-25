# JavaFX 25 on Mavericks

Use the standard macOS x64 JavaFX jars with Mavergreen JDK 25 and
binary-backports. JavaFX is a separate download. The release workflow runs
[HelloFX](../tests/javafx-smoke-mavericks.sh) with Maven jars, a combined
jar, the Gluon SDK and software rendering.

## Desktop results

On 2026-12-30 a disposable 10.9.5 Aqua guest ran the
[released .31 installer](https://github.com/Mavergreen/jdk-25/releases/tag/25.0.5.1-mavericks.31)
with binary-backports 20261222.10, Recaulk 20261225.2 and the pinned
JavaFX 25.0.5.1 macOS Maven jars. The command below printed eight
`PASS FXDesktop` lines.

| Case | Observed result |
|---|---|
| Clipboard | Separate writer and reader JVMs exchanged an HTTPS URL with escaping, query and fragment, then a file with a space and an accented character in its name. AppKit reported `public.url` and `public.file-url`. |
| Drag and drop | A Robot dragged each payload between two controls in the same window. The native drag pasteboard advertised the matching URL type, the destination received the value and the source reported COPY. Finder interoperability remains UNVERIFIED. |
| UNIFIED | Native style mask `0x10f`. A 360 × 162 window had 360 × 140 content. |
| EXTENDED | Requires `-Djavafx.enablePreview=true`. Without it `Stage.initStyle` reported a preview-feature exception. With it the mask was `0x800f`. The content still measured 360 × 140 in a 360 × 162 frame and the title bar remained visible. Allow for a conventional title bar on 10.9. |
| Scaling | Both windows reported output scale 1 matching AppKit. A 2× snapshot measured 720 × 280. Both windows retained their colors at the sampled screen positions after requesting render scale 2 and again after restoring native scale. |

A forced render scale exercises rendering on a 1× display. Native HiDPI
and moving a window between displays of different scales remain **UNVERIFIED**.
Even after enabling display resolution modes in the test guest and rebooting,
`CGDisplayCopyAllDisplayModes` with `kCGDisplayShowDuplicateLowResolutionModes`
returned one mode, 1280 × 800 with 1280 backing pixels across.

[VoiceOver and accessibility](JAVAFX-AX.md) have additional limitations.
[Media and WebView](JAVAFX-OPTIONAL.md) fail at native library loading.

## Repeat the desktop check

**Use only a disposable Mavericks Aqua guest.** This overwrites the system
clipboard and moves, presses and releases the mouse. Keep other windows
out of the way. The check uses a temporary home for JavaFX's cache.

1. On a connected build host, set `SHIPYARD_SCRIPTS` to Shipyard's scripts
   directory and run `sh scripts/fetch-javafx-smoke.sh dist/javafx`.
2. Copy the repository with `dist/javafx/jars` to the guest. Install the JDK
   and its dependencies. For native probes, either install Mavergreen clang22
   there or compile the libraries on a Mavericks development Mac as shown below
   and copy them to the repository root in the guest.
3. From the guest checkout, run the following in Aqua. Omit the library
   variables if compiling inside the guest.

```sh
export JAVAFX_SMOKE_IN="$PWD/dist/javafx"
export FXDESKTOP_LIB="$PWD/FXDesktop.dylib" FXAX_LIB="$PWD/FXAX.dylib"
JAVAFX_DISPOSABLE_GUEST=1 sh tests/javafx-desktop/run.sh
```

To precompile on Mavericks with JDK 25 installed, use the same JNI
headers as the guest.

```sh
j=/usr/local/mavergreen/jdk25
for source in tests/javafx-desktop/FXDesktop.m tests/javafx-ax/FXAX.m; do
    name=$(basename "$source" .m)
    /usr/local/mavergreen/clang22/bin/clang -dynamiclib -framework AppKit \
        -framework Foundation -lobjc -I"$j/include" -I"$j/include/darwin" \
        "$source" -o "$name.dylib"
done
```
