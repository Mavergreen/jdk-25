# JavaFX accessibility on Mavericks

VoiceOver navigation, caption output and recorded speech worked in a
Mavericks guest with the published .31 JDK. The probe never enables VoiceOver or requests
control of other applications.

## Repeat the check

Use an Aqua session on Mavericks with jdk25, binary-backports, Recaulk and
Mavergreen clang22 installed. Use the same pinned Maven jars as the
[JavaFX smoke test](../tests/javafx-smoke-mavericks.sh).

```sh
export SHIPYARD_SCRIPTS=/usr/local/mavergreen/shipyard/share/cmake/MavericksShipyard/scripts
export JAVAFX_SMOKE_IN="$(mktemp -d /private/tmp/javafx-input.XXXXXX)"
sh scripts/fetch-javafx-smoke.sh "$JAVAFX_SMOKE_IN"
sh tests/javafx-ax/run.sh
```

On 2026-12-30, with `JDK_HOME` set to the image from
[validation run 52795711064](https://github.com/Mavergreen/jdk-25/actions/runs/52795711064)
at commit `5255228`, `sh tests/javafx-ax/run.sh` exited 0 and printed both lines below.
The validation image reported `25.0.5.1+2-mavericks.30` from `java -version`.
The jars were JavaFX 25.0.5.1. The local `mavergreen.plist` version entries
showed binary-backports 20261222.10 and Recaulk 20261225.2.

```text
PASS FXAX label, value, masked password, secure subrole, focus, AXPress, updated label
LIMIT FXAX password answers AXSubrole but omits it from accessibilityAttributeNames
```

The probe walks the window's `AXChildren` on the AppKit thread. It reads the
label and text field, transfers focus from the field to the button, invokes
`AXPress` and reads the changed label. The password field's `AXValue` is nil
and its child displays eight mask characters for the synthetic password.
A direct request for `AXSubrole` returns `AXSecureTextField`. A client that only
queries advertised attributes could miss this information.

## VoiceOver results

On 2026-12-30, in a disposable 10.9.5 Aqua session, the first attempt
showed only “java” in the caption panel. After restarting the guest,
starting VoiceOver and selecting default audio in its startup dialog,
`sh tests/javafx-ax/run.sh` passed without an explicit Cocoa load.
`sh tests/javafx-ax/run.sh --listen` opened the fixture. Clicking in the
name field showed “Mavericks” in the caption panel. Tab reached “secure
text”, then “Say hello button”. Control–Option–Space activated the button.
Three Control–Option–Left presses returned to the label and the panel showed
“Hello, Mavericks”. The fixture used a synthetic password. It never appeared
in the observed captions. The first attempt's cause remains UNVERIFIED.

## Recorded speech

On 2026-12-30 a fresh 10.9.5 guest with .31, binary-backports 20261222.10
and Recaulk 20261214.1 ran the same fixture. QEMU used
`-audiodev wav,id=speech,path=voice.wav,out.frequency=48000 -device usb-audio,bus=usb.0,audiodev=speech`.
Core Audio was set to the guest's QEMU USB device for both default and
system output. A separate `say 'Checking audio output on Mavericks'`
control produced a recognizable recording.

With VoiceOver active, `JAVAFX_SMOKE_IN="$PWD" sh javafx-ax/run.sh --listen`
ran without an explicit Cocoa load. The test clicked in the name field,
tabbed twice, activated the button with Control–Option–Space and pressed
Control–Option–Left three times, pausing between actions.

The guest output was recorded directly, resampled to 16 kHz mono and
transcribed locally with faster-whisper 1.2.1, base.en, beam size 5.
The transcript included “mavericks”, “secure text”, “say hello button”,
“press say hello button” and “hello, mavericks”, in order. The synthetic
password did not appear in the transcript. This verifies synthesized speech
in the output stream. No human listening or speaker-quality test was performed.

## Guest comparison with VoiceOver off

With the published .31 package on 10.9.5, binary-backports 20261222.10,
and the [precompiled probe](JAVAFX.md), the default command above reported
`Fail linking MacAttribute` through `Fail linking MacText` and
`FAIL FXAX: missing label`. Recaulk 20261214.1 and 20261225.2 gave the same
result. The following comparison on 20261225.2 printed the same PASS
and LIMIT as the development Mac, including after a guest restart.

```sh
FXAX_LOAD_COCOA=true sh tests/javafx-ax/run.sh
```

The comparison explicitly calls
`System.load("/System/Library/Frameworks/Cocoa.framework/Versions/A/Cocoa")`
before showing the window. Running without the call while VoiceOver was off reproduced the failure.
`llvm-objdump --macho -d libglass.dylib` on the pinned graphics jar's
native library showed `MacAccessible._initEnum` looking up `com.apple.Cocoa`
with `CFBundleGetBundleWithIdentifier`. The comparison leaves both the
installed JDK and the downloaded jars unchanged.

## Listening check

In a VoiceOver session with speakers, run `sh tests/javafx-ax/run.sh --listen`. This opens
the same window without loading the native probe or moving focus automatically
after the initial field focus.

1. Navigate the label, text field, password field and button. Record any
   missing or repeated announcements and whether the field reads “Mavericks”.
2. Check if VoiceOver identifies a secure text field and keeps the synthetic
   password private. Use only the supplied test data.
3. Activate “Say hello” and return to the label. Record whether it reads
   “Hello, Mavericks”, then close the window.
