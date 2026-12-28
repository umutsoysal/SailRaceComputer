import com.android.aapt.Resources.XmlElement;
import com.android.aapt.Resources.XmlNode;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.Collections;
import java.util.HexFormat;
import java.util.jar.JarFile;

// Check the AAB itself. Gradle can successfully produce a debug-signed release.
class VerifyBundle {
    // SHA-256 of the public upload certificate on Play-accepted build 9.
    static final String UPLOAD = "d5f5eaf0d4746e9ca2af45e19414d0c3c2d2ce6ec362a0e2956f130ab721ae63";

    static void check(XmlElement element, String key, String expected) {
        var attr = element.getAttributeList().stream().filter(a -> a.getName().equals(key))
                .findFirst().orElseThrow(() -> new IllegalStateException("Missing " + key));
        if (!expected.equals(attr.getValue()))
            throw new IllegalStateException(key + " is " + attr.getValue() + ", expected " + expected);
    }

    public static void main(String[] args) throws Exception {
        try (var jar = new JarFile(args[0], true)) {
            var sha = MessageDigest.getInstance("SHA-256");
            int count = 0;
            for (var entry : Collections.list(jar.entries())) {
                if (entry.isDirectory() || entry.getName().startsWith("META-INF/")) continue;
                try (var stream = jar.getInputStream(entry)) {
                    stream.transferTo(OutputStream.nullOutputStream());
                }
                var signers = entry.getCodeSigners();
                if (signers == null || signers.length != 1)
                    throw new SecurityException("Missing or ambiguous signer for " + entry.getName());
                var cert = signers[0].getSignerCertPath().getCertificates().get(0);
                if (!UPLOAD.equals(HexFormat.of().formatHex(sha.digest(cert.getEncoded()))))
                    throw new SecurityException("Unexpected upload certificate. Check Play App integrity.");
                count++;
            }
            var manifest = jar.getJarEntry("base/manifest/AndroidManifest.xml");
            var root = XmlNode.parseFrom(jar.getInputStream(manifest)).getElement();
            check(root, "package", "com.sailrace.sail_race_computer");
            check(root, "versionName", args[1]);
            check(root, "versionCode", args[2]);
            var app = root.getChildList().stream().map(XmlNode::getElement)
                    .filter(e -> e.getName().equals("application")).findFirst().orElseThrow();
            check(app, "label", "Race Maite");
            System.out.println("Verified Android identity, version, label and upload signer on " + count + " entries.");
        }
    }
}
