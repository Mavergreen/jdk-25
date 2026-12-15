// spec: .superpowers/specs/2026-12-09-native-refit-design.md -- the JDK hook's contract with binary-backports-resolve
// Compiled into java.base beside MavergreenBinaryBackports (javac/java --patch-module) by tests/binary-backports-hook-test.sh,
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

public class BinaryBackportsHookTest {
    static Path tmp;
    static int uid;
    static int cases, failures;

    public static void main(String[] args) throws Exception {
        // /tmp, not java.io.tmpdir: the hook trusts nothing below a directory others can write without
        // the sticky bit, and a per-user temp directory can be one; /tmp is sticky on macOS and Linux alike
        tmp = Files.createTempDirectory(Path.of("/tmp"), "binary-backports-hook").toRealPath();
        uid = (Integer) Files.getAttribute(tmp, "unix:uid");
        run("notTenNineIsUnchanged", BinaryBackportsHookTest::notTenNineIsUnchanged);
        run("insideJavaHomeIsUnchanged", BinaryBackportsHookTest::insideJavaHomeIsUnchanged);
        run("relativeNameIsUnchanged", BinaryBackportsHookTest::relativeNameIsUnchanged);
        run("notMachOIsUnchanged", BinaryBackportsHookTest::notMachOIsUnchanged);
        run("disabledIsUnchanged", BinaryBackportsHookTest::disabledIsUnchanged);
        run("notBootedIsUnchanged", BinaryBackportsHookTest::notBootedIsUnchanged);
        run("missingResolverIsUnchanged", BinaryBackportsHookTest::missingResolverIsUnchanged);
        run("untrustedResolverIsSkipped", BinaryBackportsHookTest::untrustedResolverIsSkipped);
        run("answerIsLoaded", BinaryBackportsHookTest::answerIsLoaded);
        run("notMineIsUnchanged", BinaryBackportsHookTest::notMineIsUnchanged);
        run("failureLogsOnce", BinaryBackportsHookTest::failureLogsOnce);
        run("badAnswerFallsBack", BinaryBackportsHookTest::badAnswerFallsBack);
        run("hangingResolverTimesOut", BinaryBackportsHookTest::hangingResolverTimesOut);
        run("chattyResolverIsDrained", BinaryBackportsHookTest::chattyResolverIsDrained);
        run("cacheAsksOnce", BinaryBackportsHookTest::cacheAsksOnce);
        run("concurrentLoadsAskOnce", BinaryBackportsHookTest::concurrentLoadsAskOnce);
        run("pathWithSpacesRoundTrips", BinaryBackportsHookTest::pathWithSpacesRoundTrips);
        run("reentrantCallReturnsInput", BinaryBackportsHookTest::reentrantCallReturnsInput);
        run("interruptIsNotCached", BinaryBackportsHookTest::interruptIsNotCached);
        run("twoOriginalsOneAnswerFallsBack", BinaryBackportsHookTest::twoOriginalsOneAnswerFallsBack);
        run("timeoutSendsTermFirst", BinaryBackportsHookTest::timeoutSendsTermFirst);
        run("floodedAnswerFallsBackAtOnce", BinaryBackportsHookTest::floodedAnswerFallsBackAtOnce);
        run("outputLeftOpenStillAnswers", BinaryBackportsHookTest::outputLeftOpenStillAnswers);
        run("resolverGetsHomeAndTmpdir", BinaryBackportsHookTest::resolverGetsHomeAndTmpdir);
        run("ancestorOwnedByAnotherUserIsSkipped", BinaryBackportsHookTest::ancestorOwnedByAnotherUserIsSkipped);
        run("writableAncestorIsSkipped", BinaryBackportsHookTest::writableAncestorIsSkipped);
        run("slowLibraryHoldsUpNoOther", BinaryBackportsHookTest::slowLibraryHoldsUpNoOther);
        run("logFollowsSetErr", BinaryBackportsHookTest::logFollowsSetErr);
        run("unparkDuringAskIsNotLost", BinaryBackportsHookTest::unparkDuringAskIsNotLost);
        if (failures > 0) {
            System.out.println("FAIL: binary-backports-hook (" + failures + " of " + cases + " cases)");
            System.exit(1);
        }
        System.out.println("PASS: binary-backports-hook (" + cases + " cases)");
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

    /** Runs {@code r} as though this thread were already asking binary-backports: MavergreenBinaryBackports ships no hook for it. */
    @SuppressWarnings("unchecked")
    static void withAsking(Runnable r) throws Exception {
        java.lang.reflect.Field f = MavergreenBinaryBackports.class.getDeclaredField("ASKING");
        f.setAccessible(true);
        ThreadLocal<Boolean> asking = (ThreadLocal<Boolean>) f.get(null);
        asking.set(Boolean.TRUE);
        try {
            r.run();
        } finally {
            asking.remove();
        }
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    /** One case's world: a trust root holding bin/binary-backports-resolve, a record of its calls, a log. */
    static final class World {
        final Path root, resolver, rec;
        final ByteArrayOutputStream log = new ByteArrayOutputStream();
        String osVersion = "10.9.5", javaHome = "/no/such/java/home";
        int trustedUid = uid;
        long ownUid = uid;
        String userHome = "/no/such/home", tmpDir = "/no/such/tmp";
        Duration timeout = Duration.ofSeconds(10);
        boolean enabled = true, booted = true;
        MavergreenBinaryBackports hook;

        World(String body) throws Exception { this(body, tmp); }

        World(String body, Path parent) throws Exception {
            root = Files.createTempDirectory(parent, "w");
            Files.createDirectory(root.resolve("bin"));
            resolver = root.resolve("bin/binary-backports-resolve");
            rec = root.resolve("rec");
            if (body != null) {
                Files.writeString(resolver, "#!/bin/sh\nprintf 'CALL\\n%s\\n%s\\n' \"$1\" \"$2\" >> '" + rec + "'\n" + body + "\n");
                Files.setPosixFilePermissions(resolver, PosixFilePermissions.fromString("rwxr-xr-x"));
            }
        }

        MavergreenBinaryBackports hook() {
            if (hook == null) {
                PrintStream ps = new PrintStream(log, true, StandardCharsets.UTF_8);
                hook = new MavergreenBinaryBackports(new MavergreenBinaryBackports.Config(osVersion, javaHome, resolver, root,
                        trustedUid, ownUid, userHome, tmpDir, timeout, enabled, booted, () -> ps));
            }
            return hook;
        }

        String resolve(String path) { return hook().resolveWith(path); }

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
        check(l.get(0).contains("binary-backports") && l.get(0).contains(in), "the line names hook and the path: " + l);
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
        MavergreenBinaryBackports r = w.hook();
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
        MavergreenBinaryBackports r = w.hook();
        String[] got = new String[1];
        withAsking(() -> got[0] = r.resolveWith(in));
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

    /** jtreg's GetStackTraceALotWhenPinned unparks a virtual thread while its first runPinned loads a library. */
    static void unparkDuringAskIsNotLost() throws Exception {
        for (boolean virtual : new boolean[] { false, true }) {
            World w = new World("sleep 1; exit 3");
            String in = w.machO("libfoo.dylib");
            long[] parkedMs = { -1 };
            Runnable asker = () -> {
                w.resolve(in);
                long t = System.nanoTime();
                java.util.concurrent.locks.LockSupport.parkNanos(5_000_000_000L);
                parkedMs[0] = (System.nanoTime() - t) / 1_000_000;
            };
            Thread t = virtual ? Thread.ofVirtual().start(asker) : Thread.ofPlatform().start(asker);
            Thread.sleep(300);
            java.util.concurrent.locks.LockSupport.unpark(t);
            t.join();
            check(parkedMs[0] >= 0 && parkedMs[0] < 2_000, (virtual ? "virtual" : "platform")
                + ": an unpark sent while the hook asks is still there afterwards; park waited " + parkedMs[0] + " ms");
        }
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

    static long millisFor(Runnable r) {
        long t0 = System.nanoTime();
        r.run();
        return (System.nanoTime() - t0) / 1_000_000;
    }

    static void floodedAnswerFallsBackAtOnce() throws Exception {
        World w = new World("head -c 1048576 /dev/zero\n" + ANSWER);
        w.timeout = Duration.ofSeconds(8);
        String in = w.machO("libfoo.dylib");
        w.machO("libfoo-fixed.dylib");
        String[] got = new String[1];
        long ms = millisFor(() -> got[0] = w.resolve(in));
        check(in.equals(got[0]), "returned the input, got " + got[0]);
        check(ms < 4000, "back well before the 8 s timeout, took " + ms + " ms");
        check(w.logLines().size() == 1, "one log line, got " + w.logLines());
    }

    static void outputLeftOpenStillAnswers() throws Exception {
        // the background sleep inherits stdout, so it stays open after the resolver exits
        World w = new World("sleep 8 &\n" + ANSWER);
        w.timeout = Duration.ofSeconds(20);
        String in = w.machO("libfoo.dylib");
        String fixed = w.machO("libfoo-fixed.dylib");
        String[] got = new String[1];
        long ms = millisFor(() -> got[0] = w.resolve(in));
        check(fixed.equals(got[0]), "returned the answer, got " + got[0]);
        check(ms < 4000, "back within the 2 s grace after the resolver exits, took " + ms + " ms");
        check(w.logLines().isEmpty(), "no log line, got " + w.logLines());
    }

    static void resolverGetsHomeAndTmpdir() throws Exception {
        World w = new World(null);
        Path env = w.root.resolve("env");
        Files.writeString(w.resolver, "#!/bin/sh\nenv > '" + env + "'\n" + ANSWER + "\n");
        Files.setPosixFilePermissions(w.resolver, PosixFilePermissions.fromString("rwxr-xr-x"));
        String in = w.machO("libfoo.dylib");
        w.machO("libfoo-fixed.dylib");
        w.resolve(in);
        List<String> got = new ArrayList<>();
        for (String l : Files.readAllLines(env)) {
            String name = l.substring(0, Math.max(0, l.indexOf('=')));
            if (!List.of("PWD", "SHLVL", "_", "OLDPWD").contains(name)) got.add(l);
        }
        got.sort(null);
        List<String> want = List.of("HOME=/no/such/home", "PATH=/usr/bin:/bin:/usr/sbin:/sbin", "TMPDIR=/no/such/tmp");
        check(want.equals(got), "PATH, HOME and TMPDIR only, got " + got);
    }

    static void ancestorOwnedByAnotherUserIsSkipped() throws Exception {
        // the JVM runs as someone else (root, say): a directory above the trust root that this test's
        // user owns could have the resolver swapped between its trust check and its exec
        World w = new World(ANSWER);
        w.ownUid = uid + 1;
        w.machO("libfoo-fixed.dylib");
        unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
    }

    static void writableAncestorIsSkipped() throws Exception {
        // world-writable, not sticky
        Path open = Files.createTempDirectory(tmp, "o");
        World a = new World(ANSWER, open);
        Files.setPosixFilePermissions(open, PosixFilePermissions.fromString("rwxrwxrwx"));
        // writable by a group that is not wheel or admin: this user's own (staff on macOS)
        Path grouped = Files.createTempDirectory(tmp, "g");
        World b = new World(ANSWER, grouped);
        int gid = Integer.parseInt(new String(new ProcessBuilder("id", "-g").start().getInputStream().readAllBytes()).trim());
        check(gid != 0 && gid != 80, "this test needs a user whose group is not wheel or admin, got " + gid);
        Files.setAttribute(grouped, "unix:gid", gid);
        Files.setPosixFilePermissions(grouped, PosixFilePermissions.fromString("rwxrwxr-x"));
        for (World w : List.of(a, b)) {
            w.machO("libfoo-fixed.dylib");
            unchangedAndNotAsked(w, w.machO("libfoo.dylib"));
        }
    }

    static void slowLibraryHoldsUpNoOther() throws Exception {
        World w = new World("case \"$2\" in *slow*) sleep 4;; esac\n" + ANSWER);
        // two files whose identities share a bin of a fresh ConcurrentHashMap (16 bins)
        Path[] byBin = new Path[16];
        Path slow = null, fast = null;
        for (int i = 0; slow == null; i++) {
            Path p = Path.of(w.machO("lib" + i + ".dylib"));
            int h = MavergreenBinaryBackports.Key.of(p).hashCode();
            int bin = (h ^ (h >>> 16)) & 15;
            if (byBin[bin] == null) { byBin[bin] = p; } else { slow = byBin[bin]; fast = p; }
        }
        Path slowLib = Files.move(slow, w.root.resolve("libslow.dylib"));
        Path fastLib = Files.move(fast, w.root.resolve("libfast.dylib"));
        w.machO("libslow-fixed.dylib");
        String fastFixed = w.machO("libfast-fixed.dylib");
        MavergreenBinaryBackports r = w.hook();
        Thread t = new Thread(() -> r.resolveWith(slowLib.toString()));
        t.start();
        for (int i = 0; i < 200 && w.calls() == 0; i++) Thread.sleep(10);
        String[] got = new String[1];
        long ms = millisFor(() -> got[0] = r.resolveWith(fastLib.toString()));
        t.join();
        check(fastFixed.equals(got[0]), "the fast library got its answer, got " + got[0]);
        check(ms < 2500, "it did not wait for the slow one's 4 s, took " + ms + " ms");
    }

    static void logFollowsSetErr() throws Exception {
        MavergreenBinaryBackports.Config c = MavergreenBinaryBackports.productionConfig();
        PrintStream old = System.err;
        PrintStream mine = new PrintStream(new ByteArrayOutputStream());
        System.setErr(mine);
        try {
            check(c.log().get() == mine, "logs to System.err as it is when logging");
        } finally {
            System.setErr(old);
        }
    }
}
