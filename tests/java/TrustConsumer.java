// spec: ca-certs trust-cases/CONSUMER.md, run by tests/trust-consumer-mavericks.sh
package sun.security.ssl;

import java.io.ByteArrayInputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.PublicKey;
import java.security.cert.CertificateException;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.util.ArrayList;
import java.util.Base64;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;
import javax.net.ssl.*;

public class TrustConsumer {
    private static final String HOST = "trust-case.test";

    private enum Mode { DEFAULT, CALLBACK, EXPLICIT, PIN_CLIENT, PIN_SERVER, SNI, NO_NAME, MIXED_CASE }

    // spec: rule 5 covers both application pins and callbacks that accept every chain.
    private record Callback(PublicKey pin) implements X509TrustManager {
        private void check(X509Certificate[] chain) {
            if (pin != null && !pin.equals(chain[0].getPublicKey())) {
                throw new AssertionError("fixture key mismatch");
            }
        }
        public void checkClientTrusted(X509Certificate[] chain, String type) { check(chain); }
        public void checkServerTrusted(X509Certificate[] chain, String type) { check(chain); }
        public X509Certificate[] getAcceptedIssuers() { return new X509Certificate[0]; }
    }

    private static X509Certificate[] parse(Path row, Mode mode) throws Exception {
        var cf = CertificateFactory.getInstance("X.509");
        var chain = new ArrayList<X509Certificate>();
        var blocks = Pattern.compile("(?s)-----BEGIN CERTIFICATE-----(.*?)-----END CERTIFICATE-----")
                .matcher(Files.readString(row.resolve("chain.pem")));
        while (blocks.find()) {
            byte[] raw = Base64.getMimeDecoder().decode(blocks.group(1));
            // spec: use the wire parser for table cases (including malformed DER), but pass
            // already-parsed certificates for pins and explicit roots to isolate the manager.
            if (mode == Mode.DEFAULT || mode == Mode.CALLBACK) {
                chain.add(MavergreenTrust.parse(cf, raw, HOST, List.of()));
            } else {
                chain.add((X509Certificate)cf.generateCertificate(new ByteArrayInputStream(raw)));
            }
        }
        if (chain.isEmpty()) throw new AssertionError("empty fixture chain");
        return chain.toArray(X509Certificate[]::new);
    }

    private static TrustManager[] managers(Path row, Mode mode, X509Certificate leaf) throws Exception {
        if (mode == Mode.CALLBACK) return new TrustManager[]{new Callback(null)};
        if (mode == Mode.PIN_SERVER || mode == Mode.PIN_CLIENT) {
            return new TrustManager[]{new Callback(leaf.getPublicKey())};
        }
        KeyStore roots = null;
        if (mode == Mode.EXPLICIT) {
            roots = KeyStore.getInstance("PKCS12");
            roots.load(null, null);
            var file = row.resolveSibling("001-bundle-root-accepts/outputs/bundle-anchors.pem");
            try (var in = Files.newInputStream(file)) {
                roots.setCertificateEntry("root", CertificateFactory.getInstance("X.509").generateCertificate(in));
            }
        }
        var factory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm());
        factory.init(roots);
        return factory.getTrustManagers();
    }

    private static SSLEngine engine(SSLContextImpl ctx, Mode mode) throws Exception {
        // spec: supply the handshake session and requested name without a network peer.
        String host = mode == Mode.MIXED_CASE ? "TRUST-case.TEST." : HOST;
        var engine = (SSLEngineImpl)ctx.engineCreateSSLEngine(host, 443);
        engine.setUseClientMode(true);
        var parameters = engine.getSSLParameters();
        parameters.setServerNames(mode == Mode.SNI ? List.of(new SNIHostName("Elsewhere.TEST")) : List.of());
        engine.setSSLParameters(parameters);
        engine.beginHandshake();
        var hc = engine.conContext.handshakeContext;
        hc.negotiatedProtocol = ProtocolVersion.TLS13;
        hc.handshakeSession = new SSLSessionImpl(hc, CipherSuite.TLS_AES_128_GCM_SHA256);
        return engine;
    }

    private static void verify(Path row, String expected, Mode mode) throws Exception {
        try {
            var chain = parse(row, mode);
            var ctx = new SSLContextImpl.TLSContext();
            ctx.engineInit(null, managers(row, mode, chain[0]), null);
            var tm = (X509ExtendedTrustManager)ctx.getX509TrustManager();
            switch (mode) {
                case PIN_CLIENT -> tm.checkClientTrusted(chain, "EC");
                case NO_NAME -> tm.checkServerTrusted(chain, "UNKNOWN");
                default -> tm.checkServerTrusted(chain, "UNKNOWN", engine(ctx, mode));
            }
            if (!expected.equals("accept")) throw new AssertionError(mode + " accepted, expected " + expected);
        } catch (CertificateException ex) {
            String verdict = "untrusted";
            for (Throwable e = ex; e != null; e = e.getCause()) {
                if (String.valueOf(e.getMessage()).contains("denied")) verdict = "denied";
                if (String.valueOf(e.getMessage()).contains("store-broken")) verdict = "store-broken";
            }
            if (!expected.equals(verdict)) throw new AssertionError(mode + " " + verdict + ", expected " + expected, ex);
        }
    }

    private static void resume(Path row, boolean allowed) throws Exception {
        var session = new SSLSessionImpl();
        session.setPeerCertificates(parse(row, Mode.DEFAULT));
        if (MavergreenTrust.resume(session) != allowed) throw new AssertionError("resume expected " + allowed);
    }

    private static void missing(Path row) throws Exception {
        var file = Path.of(System.getProperty("java.home"), "lib", "security", "cacerts");
        var cacerts = KeyStore.getInstance(file.toFile(), (char[])null);
        var roots = new HashSet<>();
        for (var name : Collections.list(cacerts.aliases())) roots.add(cacerts.getCertificate(name));
        var tm = (X509TrustManager)managers(row, Mode.DEFAULT, null)[0];
        if (roots.isEmpty() || !roots.equals(Set.of(tm.getAcceptedIssuers()))) {
            throw new AssertionError("missing ca-certs should use the JDK's cacerts");
        }
        verify(row, "accept", Mode.EXPLICIT);
    }

    public static void main(String[] args) throws Exception {
        Path row = Path.of(args[0]);
        String expected = args[1];
        if (expected.equals("missing")) {
            missing(row);
            return;
        }
        verify(row, expected, Mode.DEFAULT);
        verify(row, expected.equals("untrusted") ? "accept" : expected, Mode.CALLBACK);
        switch (row.getFileName().toString()) {
            case "001-bundle-root-accepts", "050-unknown-format" -> {
                verify(row, expected, Mode.EXPLICIT);
                resume(row, expected.equals("accept"));
            }
            case "041-denied-leaf" -> {
                verify(row, "denied", Mode.EXPLICIT);
                verify(row, "denied", Mode.PIN_CLIENT);
                verify(row, "denied", Mode.PIN_SERVER);
                resume(row, false);
            }
            case "068-host-issuer" -> verify(row, "denied", Mode.MIXED_CASE);
            case "069-other-host-issuer" -> {
                verify(row, "denied", Mode.SNI);
                verify(row, "denied", Mode.NO_NAME);
                resume(row, false);
            }
        }
    }
}
