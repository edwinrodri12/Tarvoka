import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.CodeSigner;
import java.security.MessageDigest;
import java.security.cert.Certificate;
import java.security.cert.X509Certificate;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.Locale;
import java.util.Set;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;

/** Static AAB JAR signature integrity, pinned to one expected leaf certificate.
 *  This does not verify Play App Signing, certificate custody or installation.
 *  Run with JDK 17+ source-file mode; no secrets or keystore needed.
 */
public class VerifyAndroidBundleSigner {
    private static void require(boolean condition, String message) {
        if (!condition) throw new IllegalArgumentException(message);
    }

    private static String hash(InputStream input) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        byte[] buffer = new byte[65536];
        int count;
        while ((count = input.read(buffer)) != -1) {
            digest.update(buffer, 0, count);
        }
        return HexFormat.of().formatHex(digest.digest());
    }

    private static String fileHash(Path path) throws Exception {
        try (InputStream input = Files.newInputStream(path)) {
            return hash(input);
        }
    }

    private static void validatePath(String name, boolean directory) {
        String normalized = directory ? name.substring(0, name.length() - 1) : name;
        require(!normalized.isEmpty() && !normalized.contains("\\") &&
                !normalized.startsWith("/"), "Ambiguous archive path");
        for (String part : normalized.split("/", -1)) {
            require(!part.isEmpty() && !part.equals(".") && !part.equals(".."),
                    "Ambiguous archive path");
            require(part.codePoints().noneMatch(c -> Character.isISOControl(c)),
                    "Control character in archive path");
        }
    }

    private static String signerDigest(CodeSigner signer) throws Exception {
        Certificate leaf = signer.getSignerCertPath().getCertificates().get(0);
        require(leaf instanceof X509Certificate, "Expected X.509 signer certificate");
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256")
                .digest(leaf.getEncoded()));
    }

    private static void verify(Path path, String expected) throws Exception {
        require(expected.matches("[0-9a-fA-F]{64}"), "Invalid expected SHA-256 fingerprint");
        expected = expected.toLowerCase(Locale.ROOT);
        require(Files.isRegularFile(path), "Missing AAB file");
        String before = fileHash(path);
        long signedEntries = 0;
        Set<String> entries = new HashSet<>();
        Set<String> metadata = new HashSet<>();
        Set<String> signatureFiles = new HashSet<>();
        Set<String> signatureBlocks = new HashSet<>();

        try (JarFile jar = new JarFile(path.toFile(), true)) {
            require(jar.getManifest() != null, "Missing JAR signing manifest");
            var enumeration = jar.entries();
            while (enumeration.hasMoreElements()) {
                JarEntry entry = enumeration.nextElement();
                String name = entry.getName();
                require(entries.add(name), "Duplicate archive path");
                validatePath(name, entry.isDirectory());
                if (entry.isDirectory()) {
                    require(entry.getSize() == 0, "Nonempty archive directory");
                    continue;
                }
                String upper = name.toUpperCase(Locale.ROOT);
                if (upper.equals("META-INF/MANIFEST.MF")) {
                    require(metadata.add(upper), "Duplicate signing manifest");
                    continue;
                }
                if (upper.matches("META-INF/[A-Z0-9_-]{1,8}\\.SF")) {
                    require(metadata.add(upper), "Duplicate signature metadata");
                    signatureFiles.add(upper.substring(0, upper.lastIndexOf('.')));
                    continue;
                }
                if (upper.matches("META-INF/[A-Z0-9_-]{1,8}\\.(RSA|DSA|EC)")) {
                    require(metadata.add(upper), "Duplicate signature metadata");
                    String stem = upper.substring(0, upper.lastIndexOf('.'));
                    require(signatureBlocks.add(stem), "Multiple signature blocks");
                    continue;
                }
                // Reading the entire entry triggers JDK cryptographic verification.
                try (InputStream input = jar.getInputStream(entry)) {
                    hash(input);
                }
                CodeSigner[] signers = entry.getCodeSigners();
                require(signers != null && signers.length == 1,
                        "Unsigned or multiply signed payload entry: " + name);
                require(signerDigest(signers[0]).equals(expected),
                        "Unexpected certificate on payload entry: " + name);
                signedEntries++;
            }
        }
        require(metadata.contains("META-INF/MANIFEST.MF"), "Missing signing manifest entry");
        require(signatureFiles.size() == 1 && signatureFiles.equals(signatureBlocks),
                "Expected exactly one matching JAR signature metadata pair");
        require(entries.contains("BundleConfig.pb") &&
                entries.contains("base/manifest/AndroidManifest.xml"),
                "Missing AAB configuration or base manifest");
        require(signedEntries >= 2, "Missing signed payload");
        require(fileHash(path).equals(before), "AAB changed during verification");
        System.out.printf(Locale.ROOT,
                "{\"scope\":\"aab_jar_signature\",\"sha256\":\"%s\"," +
                "\"expected_signer_sha256\":\"%s\",\"signed_entries\":%d," +
                "\"every_payload_entry_signed_by_expected_cert\":true," +
                "\"play_signing_verified\":false,\"physical_validation\":false}%n",
                before, expected, signedEntries);
    }

    public static void main(String[] args) {
        if (args.length != 2) {
            System.err.println("Usage: java --source 17 tools/VerifyAndroidBundleSigner.java AAB CERT_SHA256");
            System.exit(2);
        }
        try {
            verify(Path.of(args[0]), args[1]);
        } catch (Exception ex) {
            System.err.println("AAB signer verification FAILED: " + ex.getMessage());
            System.exit(1);
        }
    }
}
