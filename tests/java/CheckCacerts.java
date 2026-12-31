import java.nio.file.Files;
import java.nio.file.Path;
import java.security.KeyStore;
import java.security.cert.Certificate;
import java.security.cert.CertificateFactory;
import java.util.HashSet;

// spec: PORT.md R34 -- compare certificates independently of their aliases or file names.
public class CheckCacerts {
    public static void main(String[] args) throws Exception {
        var expected = new HashSet<Certificate>();
        var factory = CertificateFactory.getInstance("X.509");
        try (var roots = Files.newDirectoryStream(Path.of(args[0]), "*.pem")) {
            for (Path root : roots) {
                try (var in = Files.newInputStream(root)) {
                    if (!expected.add(factory.generateCertificate(in))) {
                        throw new AssertionError("Duplicate root: " + root);
                    }
                }
            }
        }
        var actual = KeyStore.getInstance("PKCS12");
        try (var in = Files.newInputStream(Path.of(args[1]))) {
            actual.load(in, null);
        }
        for (var aliases = actual.aliases(); aliases.hasMoreElements();) {
            String alias = aliases.nextElement();
            if (!actual.isCertificateEntry(alias) || !expected.remove(actual.getCertificate(alias))) {
                throw new AssertionError("Unexpected or duplicate entry: " + alias);
            }
        }
        if (!expected.isEmpty()) throw new AssertionError("Missing roots: " + expected.size());
    }
}
