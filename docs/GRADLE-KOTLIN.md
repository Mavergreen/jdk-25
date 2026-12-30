# Gradle and Kotlin on Mavericks

Use the upstream Gradle 9.9.4 and Kotlin/JVM 2.5.0 distributions with Mavergreen JDK 25.
Neither archive needed a Mavericks patch for the builds below. Gradle's native file
watcher stays off, so run the build again after an edit. Automatic JDK downloads
are unnecessary when the project targets Java 25.

## Set up a project

1. Download the [Gradle binary zip](https://services.gradle.org/distributions/gradle-9.9.4-bin.zip)
   and [Kotlin compiler zip](https://github.com/JetBrains/kotlin/releases/download/v2.5.0/kotlin-compiler-2.5.0.zip).
   In a fresh directory with both archives, verify and unpack them.

   ```sh
   shasum -a 256 -c <<'SUMS' &&
   b2e9488498a2495d12f499d55c9a16fc48b1961ef051d384e13276e333de9f9b  gradle-9.9.4-bin.zip
   eed3e0c994d7588d27f74e80c5623a97118006d78ed2c5bb756af97903815a27  kotlin-compiler-2.5.0.zip
   SUMS
   unzip -q gradle-9.9.4-bin.zip && unzip -q kotlin-compiler-2.5.0.zip
   ```

2. Set paths in the same shell. Add `org.gradle.java.installations.auto-download=false`
   to the project's `gradle.properties` to keep Gradle on installed toolchains.

   ```sh
   export JAVA_HOME=/usr/local/mavergreen/jdk25
   export GRADLE_HOME="$PWD/gradle-9.9.4"
   export KOTLIN_HOME="$PWD/kotlinc"
   export PATH="$JAVA_HOME/bin:$GRADLE_HOME/bin:$KOTLIN_HOME/bin:$PATH"
   ```

3. Try the compiler and run the result.

   ```sh
   echo 'fun main() { println(40 + 2) }' > Hello.kt
   kotlinc Hello.kt -include-runtime -d hello.jar && java -jar hello.jar
   kotlinr -e 'println(40 + 2)'
   ```

## Reproduce the Mavericks smoke test

The test also exercises the deprecated REPL in [Kotlin 2.3.21](https://github.com/JetBrains/kotlin/releases/download/v2.3.21/kotlin-compiler-2.3.21.zip).
Unpack this version separately. The test creates its own Gradle user home and projects
on local disk, fetches dependencies from the plugin portal and Maven Central, and
stops its own daemon on exit.

```sh
echo 'a8cfc1d62cd4d0de4d04f42575e40135bd620588c17d568a20eb9c7c259af14f  kotlin-compiler-2.3.21.zip' | shasum -a 256 -c - &&
  unzip -q kotlin-compiler-2.3.21.zip -d legacy
export KOTLIN_REPL_HOME="$PWD/legacy/kotlinc"
cd ~/Documents/code/trees/mavergreen-jdk-25
../mavergreen-shipyard/.superpowers/tools/big-job --cpus 2 --minutes 12 \
  --name "jdk25: Gradle and Kotlin smoke" -- sh tests/gradle-kotlin-mavericks.sh
```

Set `JDK_HOME` to test a candidate JDK. Use a native x86_64 Mavericks machine.
This is a separate developer check because Gradle resolves live Maven dependencies.

## Observations on 10.9.5, 2026-12-30

- `gradle --version` reported Gradle 9.9.4, Kotlin 2.4.21, launcher JVM
  `25.0.5.1+2-mavericks.29` and `Mac OS X 10.9.5 x86_64`. This Gradle distribution's
  generated Kotlin project also selected Kotlin 2.4.21. The standalone compiler
  tested above is 2.5.0.
- `gradle --daemon --watch-fs --info build test run` in both generated applications
  printed `Hello World!` and `BUILD SUCCESSFUL`. Each `TEST-sample.AppTest.xml`
  reported one test, zero failures and zero errors. Both builds logged daemon PID 55940.
- The same command reported `File system watching is inactive`.
  `javap -c -p -classpath "$GRADLE_HOME/lib/*" 'org.gradle.internal.nativeintegration.services.NativeServices$NativeFeatures$1'`
  showed a comparison of the macOS major version with 12 before calling `FileEvents.init`.
  The same check appeared in Gradle 9.2.1. In the full smoke run,
  `sh tests/gradle-kotlin-mavericks.sh` printed `Hello again!` for both offline
  rebuilds after editing the Java and Kotlin source. Both reported daemon 69066.
- `JAVA_TOOL_OPTIONS="-Xlog:library=info:file=$PWD/lib-%p.log"` during the builds,
  followed by `grep 'Loaded library' lib-*.log`, showed `libnative-platform.dylib`,
  `libnative-platform-curses.dylib` and Kotlin's `libjansi.jnilib`. The file-events
  library did not appear. To exercise the compiler's bundled JNA explicitly,
  `java --enable-native-access=ALL-UNNAMED -Djna.nosys=true -cp "$KOTLIN_HOME/lib/kotlin-compiler.jar" com.sun.jna.Native`
  reported `Native: 6.1.1` and `Prefix: darwin-x86-64`.
- Bare `kotlinc` 2.5.0 reported `no source files`. With `-Xrepl` it reported the option
  was removed in 2.5.0. Kotlin 2.4.21's `kotlinc -Xrepl` reported
  `unable to run REPL, no scripting plugin loaded`. Feeding `40 + 2` and `:quit` to
  `"$KOTLIN_REPL_HOME/bin/kotlinc" -Xrepl` printed `res0: kotlin.Int = 42`
  and warned that it was using language version 1.9. Prefer `kotlinr -e` for a single expression.
