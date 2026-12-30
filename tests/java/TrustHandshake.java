// spec: ca-certs trust-cases/CONSUMER.md rule 5, host changes on resumption.
import java.io.IOException;
import java.net.InetAddress;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.MessageDigest;
import java.util.HexFormat;
import java.util.List;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;
import javax.net.ssl.*;

public class TrustHandshake {
    public static void main(String[] args) throws Exception {
        var dir = Path.of(args[0]);
        var password = "changeit".toCharArray();
        var keys = KeyStore.getInstance(dir.resolve("server.p12").toFile(), password);
        var cert = keys.getCertificate("test");
        var digest = MessageDigest.getInstance("SHA-256").digest(cert.getEncoded());
        boolean scoped = args.length == 1;
        Files.writeString(dir.resolve("deny"), !scoped ? "" : "host blocked.test sha256 "
                + HexFormat.of().formatHex(digest) + "\n");
        var factory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
        factory.init(keys, password);
        var server = SSLContext.getInstance("TLS");
        server.init(factory.getKeyManagers(), null, null);
        var client = SSLContext.getDefault();
        for (String protocol : List.of("TLSv1.2", "TLSv1.3")) {
            var address = InetAddress.getLoopbackAddress();
            try (var listener = (SSLServerSocket)server.getServerSocketFactory()
                    .createServerSocket(0, 2, address)) {
                listener.setSoTimeout(10000);
                listener.setEnabledProtocols(new String[]{protocol});
                // Keep the context, peer address and port fixed while changing only client SNI.
                for (int attempt = 0; attempt < 2; attempt++) {
                    String host = scoped && attempt == 1 ? "blocked.test" : "allowed.test";
                    boolean denied = host.equals("blocked.test");
                    var serve = new FutureTask<Void>(() -> {
                        try (var peer = (SSLSocket)listener.accept()) {
                            peer.setSoTimeout(10000);
                            peer.getOutputStream().write(42);
                        } catch (IOException e) {
                            if (!denied) throw e;
                        }
                        return null;
                    });
                    Thread.startVirtualThread(serve);
                    try (var socket = (SSLSocket)client.getSocketFactory()
                            .createSocket(address, listener.getLocalPort())) {
                        socket.setSoTimeout(10000);
                        var params = socket.getSSLParameters();
                        params.setServerNames(List.of(new SNIHostName(host)));
                        socket.setSSLParameters(params);
                        if (!scoped && attempt == 1) socket.setEnableSessionCreation(false);
                        socket.startHandshake();
                        if (denied || socket.getInputStream().read() != 42) {
                            throw new AssertionError(protocol + " wrong verdict for " + host);
                        }
                    } catch (SSLHandshakeException e) {
                        if (!denied || !e.toString().contains("denied")) throw e;
                    }
                    serve.get(12, TimeUnit.SECONDS);
                }
                System.out.println("PASS " + protocol + (scoped ? " SNI change" : " session reuse"));
            }
        }
    }
}
