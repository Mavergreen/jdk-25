// spec: .superpowers/specs/2026-12-09-native-refit-design.md -- the JDK hook's contract with refit-resolve
// Compiled into java.base beside MavergreenRefit (javac/java --patch-module) by tests/refit-hook-test.sh,
// so it reaches the package-private Config and resolveWith. A plain main, no framework: any JDK 25 runs it.
package jdk.internal.loader;

import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.attribute.FileTime;
import java.nio.file.attribute.PosixFilePermissions;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.CountDownLatch;

public class RefitHookTest {
    static Path tmp;
    static int uid;
    static int cases, failures;

    public static void main(String[] args) throws Exception {
        tmp = Files.createTempDirectory("refit-hook").toRealPath();
        uid = (Integer) Files.getAttribute(tmp, "unix:uid");
        run("notTenNineIsUnchanged", RefitHookTest::notTenNineIsUnchanged);
        run("insideJavaHomeIsUnchanged", RefitHookTest::insideJavaHomeIsUnchanged);
        run("relativeNameIsUnchanged", RefitHookTest::relativeNameIsUnchanged);
        run("notMachOIsUnchanged", RefitHookTest::notMachOIsUnchanged);
        run("disabledIsUnchanged", RefitHookTest::disabledIsUnchanged);
        run("notBootedIsUnchanged", RefitHookTest::notBootedIsUnchanged);
        run("missingResolverIsUnchanged", RefitHookTest::missingResolverIsUnchanged);
        run("untrustedResolverIsSkipped", RefitHookTest::untrustedResolverIsSkipped);
        run("answerIsLoaded", RefitHookTest::answerIsLoaded);
        run("notMineIsUnchanged", RefitHookTest::notMineIsUnchanged);
        run("failureLogsOnce", RefitHookTest::failureLogsOnce);
        run("badAnswerFallsBack", RefitHookTest::badAnswerFallsBack);
        run("hangingResolverTimesOut", RefitHookTest::hangingResolverTimesOut);
        run("chattyResolverIsDrained", RefitHookTest::chattyResolverIsDrained);
        run("cacheAsksOnce", RefitHookTest::cacheAsksOnce);
        run("concurrentLoadsAskOnce", RefitHookTest::concurrentLoadsAskOnce);
        run("pathWithSpacesRoundTrips", RefitHookTest::pathWithSpacesRoundTrips);
        run("reentrantCallReturnsInput", RefitHookTest::reentrantCallReturnsInput);
        run("interruptIsNotCached", RefitHookTest::interruptIsNotCached);
        run("twoOriginalsOneAnswerFallsBack", RefitHookTest::twoOriginalsOneAnswerFallsBack);
        run("timeoutSendsTermFirst", RefitHookTest::timeoutSendsTermFirst);
        if (failures > 0) {
            System.out.println("FAIL: refit-hook (" + failures + " of " + cases + " cases)");
            System.exit(1);
        }
        System.out.println("PASS: refit-hook (" + cases + " cases)");
    }

    interface Case { void run() throws Exception; }

    static void run(String name, Case c) {
        cases++;
        try {
            c.run();
            System.out.println("ok " + name);
        } catch (Throwable t) {
            failures++;
            System.out.println("not ok " + name + ": " + t);
        }
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    /** One case's world: a trust root holding bin/refit-resolve, a record of its calls, a log. */
    static final class World {
        final Path root, resolver, rec;
        final ByteArrayOutputStream log = new ByteArrayOutputStream();
        String osVersion = "10.9.5", javaHome = "/no/such/java/home";
        int trustedUid = uid;
        Duration timeout = Duration.ofSeconds(10);
        boolean enabled = true, booted = true;
        MavergreenRefit refit;

        World(String body) throws Exception {
            root = Files.createTempDirectory(tmp, "w");
            Files.createDirectory(root.resolve("bin"));
            resolver = root.resolve("bin/refit-resolve");
            rec = root.resolve("rec");
            if (body != null) {
                Files.writeString(resolver, "#!/bin/sh\nprintf 'CALL\\n%s\\n%s\\n' \"$1\" \"$2\" >> '" + rec + "'\n" + body + "\n");
                Files.setPosixFilePermissions(resolver, PosixFilePermissions.fromString("rwxr-xr-x"));
            }
        }

        MavergreenRefit refit() {
            if (refit == null) {
                refit = new MavergreenRefit(new MavergreenRefit.Config(osVersion, javaHome, resolver, root,
                        trustedUid, timeout, enabled, booted, new PrintStream(log, true, StandardCharsets.UTF_8)));
            }
            return refit;
        }

        String resolve(String path) { return refit().resolveWith(path); }

        int calls() throws Exception {
            if (!Files.exists(rec)) return 0;
            return (int) Files.readAllLines(rec).stream().filter("CALL"::equals).count();
        }

        List<String> args() throws Exception { return Files.readAllLines(rec).subList(1, 3); }

        List<String> logLines() {
            List<String> l = new ArrayList<>();
            for (String s : log.toString(StandardCharsets.UTF_8).split("\n")) if (!s.isEmpty()) l.add(s);
            return l;
        }

        String machO(String name) throws Exception {
            Path p = root.resolve(name);
            Files.createDirectories(p.getParent());
            byte[] b = new byte[64];
            b[0] = (byte) 0xcf; b[1] = (byte) 0xfa; b[2] = (byte) 0xed; b[3] = (byte) 0xfe;
            Files.write(p, b);
            return p.toString();
        }
    }

    static final String ANSWER = "echo \"${2%.dylib}-fixed.dylib\"";

    static void unchangedAndNotAsked(World w, String in) throws Exception {
        check(in.equals(w.resolve(in)), "returned the input");
        check(w.calls() == 0, "resolver not run, ran " + w.calls());
    }

    static void notTenNineIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        w.osVersion = "10.15.7";
        unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
    }

    static void insideJavaHomeIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        w.javaHome = w.root.resolve("jdk").toString();
        unchangedAndNotAsked(w, w.machO("jdk/lib/libfoo.dylib"));
    }

    static void relativeNameIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        unchangedAndNotAsked(w, "libfoo.dylib");
    }

    static void notMachOIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        Path p = w.root.resolve("libtext.dylib");
        Files.writeString(p, "not a Mach-O file\n");
        unchangedAndNotAsked(w, p.toString());
    }

    static void disabledIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        w.enabled = false;
        unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
    }

    static void notBootedIsUnchanged() throws Exception {
        World w = new World(ANSWER);
        w.booted = false;
        unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
    }

    static void missingResolverIsUnchanged() throws Exception {
        World w = new World(null);
        String in = w.machO("libfoo.dylib");
        check(in.equals(w.resolve(in)), "returned the input");
        check(w.logLines().isEmpty(), "nothing logged, got " + w.logLines());
    }

    static void untrustedResolverIsSkipped() throws Exception {
        World a = new World(ANSWER);
        a.trustedUid = uid + 1;
        World b = new World(ANSWER);
        Files.setPosixFilePermissions(b.resolver, PosixFilePermissions.fromString("rwxrwxr-x"));
        World c = new World(ANSWER);
        Files.setPosixFilePermissions(c.resolver.getParent(), PosixFilePermissions.fromString("rwxrwxrwx"));
        for (World w : List.of(a, b, c)) {
            unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
            check(w.logLines().isEmpty(), "nothing logged, got " + w.logLines());
        }
    }

    static void answerIsLoaded() throws Exception {
        World w = new World(ANSWER);
        String in = w.machO("libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        check(fixed.equals(w.resolve(in)), "returned the answer");
        check(w.args().equals(List.of("v1", in)), "asked with v1 and the path, got " + w.args());
    }

    static void notMineIsUnchanged() throws Exception {
        World w = new World("exit 3");
        String in = w.machO("libfoo.dylib");
        check(in.equals(w.resolve(in)), "returned the input");
        check(w.calls() == 1, "asked once");
        check(w.logLines().isEmpty(), "nothing logged, got " + w.logLines());
    }

    static void failureLogsOnce() throws Exception {
        World w = new World("exit 1");
        String in = w.machO("libfoo.dylib");
        check(in.equals(w.resolve(in)), "first: returned the input");
        check(in.equals(w.resolve(in)), "second: returned the input");
        List<String> l = w.logLines();
        check(l.size() == 1, "one log line, got " + l);
        check(l.get(0).contains("refit") && l.get(0).contains(in), "the line names refit and the path: " + l);
    }

    static void badAnswerFallsBack() throws Exception {
        World w = new World("case \"$2\" in *libmissing.dylib) echo /no/such/fixed.dylib;; *) echo relative/fixed.dylib;; esac");
        String missing = w.machO("libmissing.dylib");
        String relative = w.machO("librelative.dylib");
        check(missing.equals(w.resolve(missing)), "nonexistent answer: returned the input");
        check(relative.equals(w.resolve(relative)), "relative answer: returned the input");
        check(w.logLines().size() == 2, "one log line each, got " + w.logLines());
    }

    static void hangingResolverTimesOut() throws Exception {
        World w = new World("exec sleep 60");
        w.timeout = Duration.ofSeconds(1);
        String in = w.machO("libfoo.dylib");
        long t0 = System.nanoTime();
        check(in.equals(w.resolve(in)), "returned the input");
        long ms = (System.nanoTime() - t0) / 1_000_000;
        check(ms < 3000, "back within 3 s, took " + ms + " ms");
        check(w.logLines().size() == 1, "one log line, got " + w.logLines());
    }

    static void chattyResolverIsDrained() throws Exception {
        World w = new World("head -c 1048576 /dev/zero >&2\n" + ANSWER);
        String in = w.machO("libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        check(fixed.equals(w.resolve(in)), "returned the answer");
    }

    static void cacheAsksOnce() throws Exception {
        World w = new World(ANSWER);
        String in = w.machO("libfoo.dylib");
        w.machO("libfoo-fixed.dylib");
        w.resolve(in);
        w.resolve(in);
        check(w.calls() == 1, "unchanged file: asked once, asked " + w.calls());
        Path p = Path.of(in);
        Files.setLastModifiedTime(p, FileTime.fromMillis(Files.getLastModifiedTime(p).toMillis() + 10_000));
        w.resolve(in);
        check(w.calls() == 2, "changed mtime: asked again, asked " + w.calls());
    }

    static void concurrentLoadsAskOnce() throws Exception {
        World w = new World("sleep 1\n" + ANSWER);
        String in = w.machO("libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        MavergreenRefit r = w.refit();
        CountDownLatch go = new CountDownLatch(1);
        String[] got = new String[8];
        Thread[] ts = new Thread[8];
        for (int i = 0; i < 8; i++) {
            int n = i;
            ts[i] = new Thread(() -> {
                try { go.await(); } catch (InterruptedException e) { return; }
                got[n] = r.resolveWith(in);
            });
            ts[i].start();
        }
        go.countDown();
        for (Thread t : ts) t.join();
        for (String g : got) check(fixed.equals(g), "every thread got the answer, one got " + g);
        check(w.calls() == 1, "asked once, asked " + w.calls());
    }

    static void pathWithSpacesRoundTrips() throws Exception {
        World w = new World(ANSWER);
        String in = w.machO("a b/é.dylib");
        String fixed = w.machO("a b/é-fixed.dylib");
        check(fixed.equals(w.resolve(in)), "returned the answer");
        check(w.args().get(1).equals(in), "second argument is the path, got " + w.args());
    }

    static void reentrantCallReturnsInput() throws Exception {
        World w = new World(ANSWER);
        String in = w.machO("libfoo.dylib");
        w.machO("libfoo-fixed.dylib");
        MavergreenRefit r = w.refit();
        String[] got = new String[1];
        MavergreenRefit.withAsking(() -> got[0] = r.resolveWith(in));
        check(in.equals(got[0]), "returned the input");
        check(w.calls() == 0, "resolver not run, ran " + w.calls());
    }

    static void interruptIsNotCached() throws Exception {
        World w = new World(ANSWER);
        String in = w.machO("libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        Thread.currentThread().interrupt();
        String got = w.resolve(in);
        boolean stillInterrupted = Thread.interrupted();
        check(fixed.equals(got), "a pending interrupt does not stop the question, got " + got);
        check(stillInterrupted, "the interrupt is still pending afterwards");
    }

    static void twoOriginalsOneAnswerFallsBack() throws Exception {
        World w = new World("echo '" + "@FIXED@" + "'");
        String a = w.machO("a/libfoo.dylib");
        String b = w.machO("b/libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        Files.writeString(w.resolver, Files.readString(w.resolver).replace("@FIXED@", fixed));
        check(fixed.equals(w.resolve(a)), "the first original gets the answer");
        check(b.equals(w.resolve(b)), "a second original given the same answer loads unchanged");
        check(w.logLines().size() == 1 && w.logLines().get(0).contains(b), "one log line naming it, got " + w.logLines());
    }

    static void timeoutSendsTermFirst() throws Exception {
        Path marker = tmp.resolve("term-" + System.nanoTime());
        World w = new World("trap 'echo term > \"" + marker + "\"; exit 1' TERM\nwhile :; do sleep 1; done");
        w.timeout = Duration.ofSeconds(1);
        String in = w.machO("libfoo.dylib");
        check(in.equals(w.resolve(in)), "returned the input");
        check(Files.exists(marker), "the resolver got SIGTERM and could clean up");
    }
}
