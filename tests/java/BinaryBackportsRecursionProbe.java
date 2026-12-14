// spec: .superpowers/specs/2026-12-09-native-refit-design.md -- the hook never re-enters itself
// Run by tests/binary-backports-hook-test.sh in its own JVM, with -Djava.nio.file.spi.DefaultFileSystemProvider
// naming Provider below: a default file system whose getPath, for one library, loads it again, as a
// custom provider that loads a native library would. A hook that turns a path into a Path before it
// marks the thread as asking recurses until the stack overflows.
package jdk.internal.loader;

import java.io.IOException;
import java.io.PrintStream;
import java.net.URI;
import java.nio.channels.SeekableByteChannel;
import java.nio.file.*;
import java.nio.file.attribute.*;
import java.nio.file.spi.FileSystemProvider;
import java.time.Duration;
import java.util.Map;
import java.util.Set;

public class BinaryBackportsRecursionProbe {
    static final String PROBE = "libprobe-recurse.dylib";
    static volatile MavergreenBinaryBackports target;

    public static void main(String[] args) throws Exception {
        Path dir = Files.createTempDirectory("binary-backports-probe").toRealPath();
        int uid = (Integer) Files.getAttribute(dir, "unix:uid");
        Path lib = dir.resolve(PROBE);
        byte[] b = new byte[64];
        b[0] = (byte) 0xcf; b[1] = (byte) 0xfa; b[2] = (byte) 0xed; b[3] = (byte) 0xfe;
        Files.write(lib, b);
        PrintStream err = System.err;
        target = new MavergreenBinaryBackports(new MavergreenBinaryBackports.Config("10.9.5", "/no/such/java/home",
                dir.resolve("bin/binary-backports-resolve"), dir, uid, uid, "/no/such/home", "/no/such/tmp",
                Duration.ofSeconds(10), true, true, () -> err));
        String got;
        try {
            got = target.resolveWith(lib.toString());
        } catch (StackOverflowError e) {
            System.out.println("FAIL: binary-backports-recursion (the hook re-entered itself until the stack overflowed)");
            System.exit(1);
            return;
        }
        if (!lib.toString().equals(got)) {
            System.out.println("FAIL: binary-backports-recursion (returned " + got + ")");
            System.exit(1);
        }
        System.out.println("PASS: binary-backports-recursion");
    }

    /** The default provider, wrapped: getPath on the probe library asks the hook first. */
    public static final class Provider extends FileSystemProvider {
        final FileSystemProvider d;
        final FileSystem fs;

        public Provider(FileSystemProvider delegate) {
            d = delegate;
            fs = new Fs(delegate.getFileSystem(URI.create("file:///")), this);
        }

        @Override public String getScheme() { return d.getScheme(); }
        @Override public FileSystem newFileSystem(URI u, Map<String, ?> e) throws IOException { return d.newFileSystem(u, e); }
        @Override public FileSystem getFileSystem(URI u) { return fs; }
        @Override public Path getPath(URI u) { return d.getPath(u); }
        @Override public SeekableByteChannel newByteChannel(Path p, Set<? extends OpenOption> o, FileAttribute<?>... a) throws IOException { return d.newByteChannel(p, o, a); }
        @Override public DirectoryStream<Path> newDirectoryStream(Path p, DirectoryStream.Filter<? super Path> f) throws IOException { return d.newDirectoryStream(p, f); }
        @Override public void createDirectory(Path p, FileAttribute<?>... a) throws IOException { d.createDirectory(p, a); }
        @Override public void delete(Path p) throws IOException { d.delete(p); }
        @Override public void copy(Path s, Path t, CopyOption... o) throws IOException { d.copy(s, t, o); }
        @Override public void move(Path s, Path t, CopyOption... o) throws IOException { d.move(s, t, o); }
        @Override public boolean isSameFile(Path a, Path b) throws IOException { return d.isSameFile(a, b); }
        @Override public boolean isHidden(Path p) throws IOException { return d.isHidden(p); }
        @Override public FileStore getFileStore(Path p) throws IOException { return d.getFileStore(p); }
        @Override public void checkAccess(Path p, AccessMode... m) throws IOException { d.checkAccess(p, m); }
        @Override public <V extends FileAttributeView> V getFileAttributeView(Path p, Class<V> t, LinkOption... o) { return d.getFileAttributeView(p, t, o); }
        @Override public <A extends BasicFileAttributes> A readAttributes(Path p, Class<A> t, LinkOption... o) throws IOException { return d.readAttributes(p, t, o); }
        @Override public Map<String, Object> readAttributes(Path p, String a, LinkOption... o) throws IOException { return d.readAttributes(p, a, o); }
        @Override public void setAttribute(Path p, String a, Object v, LinkOption... o) throws IOException { d.setAttribute(p, a, v, o); }
    }

    static final class Fs extends FileSystem {
        final FileSystem d;
        final Provider p;

        Fs(FileSystem delegate, Provider provider) { d = delegate; p = provider; }

        @Override public Path getPath(String first, String... more) {
            MavergreenBinaryBackports t = target;
            if (t != null && first.endsWith("/" + PROBE)) {
                t.resolveWith(first);
            }
            return d.getPath(first, more);
        }
        @Override public FileSystemProvider provider() { return p; }
        @Override public void close() throws IOException { d.close(); }
        @Override public boolean isOpen() { return d.isOpen(); }
        @Override public boolean isReadOnly() { return d.isReadOnly(); }
        @Override public String getSeparator() { return d.getSeparator(); }
        @Override public Iterable<Path> getRootDirectories() { return d.getRootDirectories(); }
        @Override public Iterable<FileStore> getFileStores() { return d.getFileStores(); }
        @Override public Set<String> supportedFileAttributeViews() { return d.supportedFileAttributeViews(); }
        @Override public PathMatcher getPathMatcher(String s) { return d.getPathMatcher(s); }
        @Override public UserPrincipalLookupService getUserPrincipalLookupService() { return d.getUserPrincipalLookupService(); }
        @Override public WatchService newWatchService() throws IOException { return d.newWatchService(); }
    }
}
