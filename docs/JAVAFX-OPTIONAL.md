# JavaFX media and WebView on Mavericks

Both modules fail during native initialization on the tested 10.9.5 Mac.
The JavaFX window smoke test covers the graphics and controls modules.
Keep these optional probes separate while they fail. **WebKit currently
terminates its test JVM** and may trigger a system crash report.

## Reproduce

Run in an Aqua session with binary-backports installed. Set `SHIPYARD_SCRIPTS`
to Shipyard's scripts directory and `JDK_HOME` to the JDK to test.
The fetch step verifies the SDK against `components/javafx-smoke/version`.

```sh
work=$(mktemp -d /private/tmp/fx-sdk.XXXXXX)
sh scripts/fetch-javafx-smoke.sh "$work" &&
    unzip -q "$work"/openjfx-*_osx-x64_bin-sdk.zip -d "$work" &&
    JDK_HOME="$JDK_HOME" sh tests/javafx-optional/run.sh "$work"/*/lib
```

The probes run offline in separate JVMs, each with a private working
directory, home and 90-second timeout. The runner returns zero only if both
print their success marker and exit cleanly. Remove the downloaded SDK and
jars in `$work` after testing.

* **Media** generates one second of PCM silence, mutes the player and
  requires playback to start and reach the end near 1000 ms.
* **WebView** loads an in-memory page, runs JavaScript and reads back
  the changed DOM value. This checks neither network access nor rendering.

## Results on 2026-12-30

Tested the pinned x64 SDK on Mac OS X 10.9.5 with the
[validation image for 5255228](https://github.com/Mavergreen/jdk-25/actions/runs/52795711064).
`"$JDK_HOME/bin/java" -version` reported `25.0.5.1+2-mavericks.30`.
`/usr/libexec/PlistBuddy -c 'Print :version' /usr/local/mavergreen/PRODUCT/mavergreen.plist`
reported `20261222.10` for binary-backports and `20261225.2` for Recaulk.

| Probe | Observed failure from the command above |
|---|---|
| Media, exit 1 | `libjfxmedia.dylib` could not bind `_OBJC_CLASS_$_NSConstantDictionary` in CoreFoundation. |
| WebView, exit 133 | dyld could not bind `_CCRandomGenerateBytes` in libSystem for `libjfxwebkit.dylib`. |

The same command in a disposable 10.9.5 guest with the published .31
package, binary-backports 20261222.10 and Recaulk 20261214.1 reproduced
both missing symbols and exit codes.

Two follow-up measurements narrow the work for binary-backports and Recaulk.

1. From the SDK's `lib` directory, `/usr/local/mavergreen/binary-backports/libexec/binary-backports/drydock-macho-rewrite imports libjfxmedia_avf.dylib | grep NSConstant`
   also listed `_OBJC_CLASS_$_NSConstantArray` and
   `_OBJC_CLASS_$_NSConstantIntegerNumber`. Check both when adding support
   for constant Objective-C collections. The AVFoundation path remains UNVERIFIED.
2. In a disposable copy of the SDK's `lib` directory, running
   `/usr/local/mavergreen/llvm22/bin/llvm-install-name-tool -change /usr/lib/libSystem.B.dylib /usr/local/mavergreen/recaulk/lib/libRecaulkSystem.dylib libjfxwebkit.dylib`
   and repeating the probes on that copy moved WebView's first failure
   to `_os_retain` in Recaulk (exit 133). A library redirect alone was
   insufficient. Recheck the remaining imports before adding a WebKit recipe.

Re-run both probes after native compatibility work. Successful media playback
and DOM execution remain UNVERIFIED.
