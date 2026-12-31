import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.security.cert.CertificateFactory;
import java.security.cert.X509Certificate;
import java.util.HashMap;
import java.util.HexFormat;
import java.util.Locale;
import javax.naming.ldap.LdapName;

// spec: PORT.md R34 -- java CacertsAliases.java TRUSTED_PEMS OPENJDK_CACERTS NEW_DIRECTORY
public class CacertsAliases {
    private static X509Certificate read(Path path) throws Exception {
        try (var in = Files.newInputStream(path)) {
            return (X509Certificate) CertificateFactory.getInstance("X.509").generateCertificate(in);
        }
    }

    private static String familyAlias(X509Certificate cert) throws Exception {
        String name = "root";
        for (var rdn : new LdapName(cert.getSubjectX500Principal().getName()).getRdns()) {
            if (!(rdn.getValue() instanceof String value)) continue;
            if (rdn.getType().equalsIgnoreCase("CN")) {
                name = value;
                break;
            }
            if (rdn.getType().equalsIgnoreCase("O")) name = value;
        }
        name = name.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]", "");
        if (name.isEmpty()) name = "root";
        byte[] hash = MessageDigest.getInstance("SHA-256").digest(cert.getEncoded());
        return name.substring(0, Math.min(80, name.length())) + "-" + HexFormat.of().formatHex(hash, 0, 6);
    }

    public static void main(String[] args) throws Exception {
        var names = new HashMap<X509Certificate, String>();
        try (var upstream = Files.newDirectoryStream(Path.of(args[1]))) {
            for (Path file : upstream) {
                String alias = file.getFileName().toString();
                if (alias.startsWith(".") || alias.equals("README")) continue;
                if (names.put(read(file), alias.toLowerCase(Locale.ROOT)) != null) {
                    throw new IllegalArgumentException("Duplicate upstream certificate at " + file);
                }
            }
        }
        Path out = Files.createDirectory(Path.of(args[2]));
        try (var trusted = Files.newDirectoryStream(Path.of(args[0]), "*.pem")) {
            for (Path pem : trusted) {
                X509Certificate cert = read(pem);
                String alias = names.get(cert);
                if (alias == null) alias = familyAlias(cert);
                Files.copy(pem, out.resolve(alias));
            }
        }
    }
}
