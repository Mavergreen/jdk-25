# Swing accessibility on Mavericks

Patch 0032 connects AWTView to the JDK's existing JavaComponentAccessibility and
JavaTextAccessibility peers on 10.9. The view answers the AppKit AXChildren query and
uses the same peer family for focus and hit testing. The roles map initializes the
Java focus listener and flattens ignored panels. Text attributes are cached by role
so asking for a label first still leaves password fields with a secure subrole.
On 10.10 and later the JDK keeps CommonComponentAccessibility.

## Check the candidate

In an unlocked Aqua session on Mavericks, run the following from the checkout.
The script compiles a small JNI probe against the candidate's headers with the JDK
build toolchain. CI builds it on the build host and sets SWING_AX_LIB to the absolute
path of that dylib in the guest.

```sh
export JDK_HOME=/usr/local/mavergreen/jdk25
sh tests/accessibility-mavericks.sh
```

The probe starts at its own AppKit window. It finds a label, a labelled text field
and its value, a secure text field and a button. It moves focus from the text field
to the button, invokes AXPress and looks for the changed label. On a locked desktop
it skips focus and says so. No system accessibility permission is needed to inspect
the application's own controls.

For spoken output, run `SMOKE_GUI_HOLD=1 sh tests/smoke-gui.sh` with VoiceOver on.
Check the Smoke menu, the Your name field, the Say hello button and the result
label. Confirm Tab moves the VoiceOver cursor with focus and Control-Option-Space
activates the button. Use Control-Option-Right to reach the result label.

## VoiceOver audio on the published .31 package

On 2026-12-30, a disposable 10.9.5 guest with the released JDK and VoiceOver
running in Aqua opened the fixture with
`JDK_HOME=/usr/local/mavergreen/jdk25 SMOKE_GUI_HOLD=1 sh tests/smoke-gui.sh`.
The guest used the current mavericks-vm Aqua helper. The older helper in
the local VM checkout produced a HeadlessException.

The guest sent audio to the QEMU USB device. The test recorded the guest
output as PCM, converted it to 16 kHz mono and transcribed it locally with
faster-whisper 1.2.1, base.en, beam size 5. The following phrases are from
the recording, with capitalization normalized.

| Action | Transcribed speech |
|---|---|
| Navigate to Smoke in the menu bar and open it | “Smoke menu one item”, “Say hello” |
| Close the menu and enter Ada | “Your name, edit text”, “A, D, A, Ada” |
| Press Tab | “Say hello button” |
| Press Control-Option-Space | “Click Say hello button” |
| Press Control-Option-Right | “Hello, Ada” |

The VoiceOver cursor framed the updated label. This verifies the tested
controls through recorded audio and automatic transcription. No human
listening assessment was performed.

## Development checks on 10.9.5

On 2026-12-30, `JDK_HOME=/usr/local/mavergreen/jdk25 sh tests/accessibility-mavericks.sh`
with a prebuilt probe against the installed .29 JDK failed with `missing label`.
Running the same probe in an isolated JVM with the legacy view and text methods
substituted for this experiment reported
`PASS: SwingAX labels, field, button, secure subrole, updated text (focus skipped on locked desktop)`.
This measured the AppKit path. The release gate runs the probe against the installed candidate.
