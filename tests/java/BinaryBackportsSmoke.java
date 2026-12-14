// spec: .superpowers/specs/2026-12-09-native-refit-design.md -- run by tests/binary-backports-hook-mavericks.sh
// usage: java --enable-native-access=ALL-UNNAMED BinaryBackportsSmoke.java jni|ffm PATH
//   Loads PATH by JNI (System.load) or by FFM (SymbolLookup.libraryLookup) and prints which library
//   dyld actually opened: "orig" for the test's stand-in original (a copy of the JDK's libj2pcsc),
//   "fixed" for the stand-in answer (a copy of libj2gss), "neither" otherwise.
import java.lang.foreign.Arena;
import java.lang.foreign.SymbolLookup;
import java.nio.file.Path;

public class BinaryBackportsSmoke {
    public static void main(String[] args) {
        SymbolLookup lookup;
        if (args[0].equals("jni")) {
            System.load(args[1]);
            lookup = SymbolLookup.loaderLookup();
        } else {
            lookup = SymbolLookup.libraryLookup(Path.of(args[1]), Arena.global());
        }
        if (lookup.find("Java_sun_security_jgss_wrapper_GSSLibStub_acceptContext").isPresent()) {
            System.out.println("fixed");
        } else if (lookup.find("Java_sun_security_smartcardio_PCSC_SCardBeginTransaction").isPresent()) {
            System.out.println("orig");
        } else {
            System.out.println("neither");
        }
    }
}
