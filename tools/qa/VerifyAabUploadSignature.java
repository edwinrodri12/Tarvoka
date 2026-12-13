import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.CodeSigner;
import java.security.MessageDigest;
import java.security.cert.Certificate;
import java.util.HashSet;
import java.util.HexFormat;
import java.util.Set;
import java.util.jar.JarEntry;
import java.util.jar.JarFile;
import java.util.regex.Pattern;

/** Narrow AAB JAR upload-signature gate. Not APK/Play app-signing certification. */
public final class VerifyAabUploadSignature {
    private static final Pattern FP = Pattern.compile("[0-9a-f]{64}");
    private static final Pattern SF = Pattern.compile("META-INF/[A-Z0-9_-]{1,8}\\.SF");
    private static final Pattern BLOCK = Pattern.compile("META-INF/[A-Z0-9_-]{1,8}\\.(RSA|DSA|EC)");

    private static void require(boolean ok, String message) {
        if (!ok) throw new IllegalArgumentException(message);
    }

    private static String digest(byte[] raw) throws Exception {
        return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(raw));
    }

    private static String fileDigest(Path path) throws Exception {
        var md = MessageDigest.getInstance("SHA-256");
        try (InputStream in = Files.newInputStream(path)) {
            byte[] buf = new byte[65536];
            for (int n; (n = in.read(buf)) != -1;) md.update(buf, 0, n);
        }
        return HexFormat.of().formatHex(md.digest());
    }

    private static boolean safe(String name) {
        if (name.isEmpty() || name.startsWith("/") || name.indexOf('\\') >= 0 || name.indexOf('\0') >= 0) return false;
        String path = name.endsWith("/") ? name.substring(0, name.length() - 1) : name;
        for (String part : path.split("/", -1)) {
            if (part.isEmpty() || part.equals(".") || part.equals("..")) return false;
        }
        return true;
    }

    private static void verify(Path path, String expected) throws Exception {
        require(FP.matcher(expected).matches(), "Expected lowercase SHA-256 upload certificate fingerprint");
        require(path.getFileName().toString().endsWith(".aab"), "Expected .aab file");
        String hash = fileDigest(path);
        Set<String> names = new HashSet<>();
        Set<String> payload = new HashSet<>();
        String sf = null, block = null;
        int count = 0;
        try (JarFile jar = new JarFile(path.toFile(), true)) {
            require(jar.getManifest() != null, "Missing JAR manifest");
            var entries = jar.entries();
            byte[] buffer = new byte[65536];
            while (entries.hasMoreElements()) {
                JarEntry entry = entries.nextElement();
                String name = entry.getName();
                require(safe(name) && names.add(name), "Ambiguous archive path: " + name);
                if (entry.isDirectory()) continue;
                if (name.equals("META-INF/MANIFEST.MF")) continue;
                if (SF.matcher(name).matches()) {
                    require(sf == null, "Multiple signature files");
                    sf = name.substring(0, name.lastIndexOf('.'));
                    continue;
                }
                if (BLOCK.matcher(name).matches()) {
                    require(block == null, "Multiple signature blocks");
                    block = name.substring(0, name.lastIndexOf('.'));
                    continue;
                }
                // JarFile verifies entry digests when the complete stream is read.
                try (InputStream stream = jar.getInputStream(entry)) {
                    while (stream.read(buffer) != -1) { /* consume verified entry */ }
                }
                CodeSigner[] signers = entry.getCodeSigners();
                require(signers != null && signers.length == 1, "Unsigned or multiple-signer payload: " + name);
                var certificates = signers[0].getSignerCertPath().getCertificates();
                require(!certificates.isEmpty(), "Missing signer certificate: " + name);
                Certificate cert = certificates.get(0);
                require(expected.equals(digest(cert.getEncoded())), "Unexpected upload certificate: " + name);
                payload.add(name);
                count++;
            }
        }
        require(sf != null && sf.equals(block), "Missing or mismatched JAR signature metadata");
        require(payload.contains("BundleConfig.pb") && payload.contains("base/manifest/AndroidManifest.xml"), "Missing signed AAB metadata");
        require(hash.equals(fileDigest(path)), "AAB changed during validation");
        System.out.printf("{\"schema\":1,\"status\":\"PASS\",\"aab_sha256\":\"%s\",\"upload_certificate_sha256\":\"%s\",\"signed_entries\":%d}%n", hash, expected, count);
    }

    public static void main(String[] args) {
        try {
            require(args.length == 2, "Usage: java VerifyAabUploadSignature.java FILE.aab EXPECTED_CERT_SHA256");
            verify(Path.of(args[0]), args[1]);
        } catch (Exception e) {
            System.err.println("AAB upload signature verification failed: " + e.getMessage());
            System.exit(1);
        }
    }
}
