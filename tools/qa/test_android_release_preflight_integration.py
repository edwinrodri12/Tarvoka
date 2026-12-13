"""Real local subprocess and JAR-signature integration; fake bundletool, no actual AAB."""
import json
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path

import run_android_release_preflight as runner
import verify_android_release_execution as verifier
from test_audit_android_release_candidate import xml
from test_audit_android_bundle_delivery import manifest
from test_audit_android_16k_pages import elf

# This deliberately fake tool returns fixture XML and config; it does not
# parse protobuf or validate Android bundles. No actual bundletool claim.
FAKE = r'''import java.io.*;
import java.util.zip.*;
import java.nio.charset.StandardCharsets;
public class FixtureBundletool {
    public static void main(String[] args) throws Exception {
        if (args.length < 2 || !args[args.length-1].startsWith("--bundle=")) System.exit(2);
        String path = args[args.length-1].substring(9);
        try (ZipFile z = new ZipFile(path)) {
            if (args.length == 2 && args[0].equals("validate")) return;
            if (args.length == 3 && args[0].equals("dump") && args[1].equals("config")) {
                System.out.print("{\"optimizations\":{\"uncompressNativeLibraries\":{\"alignment\":\"PAGE_ALIGNMENT_16K\"}}}");
                return;
            }
            if (args.length == 4 && args[0].equals("dump") && args[1].equals("manifest")) {
                String module = args[2].equals("--module=base") ? "base" : args[2].equals("--module=installTime") ? "installTime" : "invalid";
                try (InputStream in = z.getInputStream(z.getEntry(module+"/manifest/AndroidManifest.xml"))) {
                    System.out.print(new String(in.readAllBytes(), StandardCharsets.UTF_8));
                }
                return;
            }
        }
        System.exit(2);
    }
}
'''


class PreflightIntegrationTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory();cls.addClassCleanup(cls.tmp.cleanup)
        cls.root=Path(cls.tmp.name);cls.jar=cls.root/'fixture-not-bundletool.jar';cls.key=cls.root/'fixture.p12'
        src=cls.root/'FixtureBundletool.java';src.write_text(FAKE)
        cls.tool('javac','--release','17','-d',str(cls.root),str(src))
        cls.tool('jar','--create','--file',str(cls.jar),'--main-class','FixtureBundletool','-C',str(cls.root),'FixtureBundletool.class')
        cls.jar_pin=runner.sha256(cls.jar)
        cls.tool('keytool','-genkeypair','-alias','fixture','-keyalg','RSA','-keysize','2048','-validity','5','-dname','CN=TARVOKA test only','-keystore',str(cls.key),'-storetype','PKCS12','-storepass','fixturepass','-keypass','fixturepass')
        cert=cls.root/'fixture.der'
        cls.tool('keytool','-exportcert','-alias','fixture','-keystore',str(cls.key),'-storepass','fixturepass','-file',str(cert))
        cls.cert=runner.sha256(cert)
        cls.valid=cls.make('valid',manifest())
        cls.delayed=cls.make('delayed',manifest('on-demand'))

    @staticmethod
    def tool(*args):return subprocess.run(args,check=True,capture_output=True,text=True,timeout=60)

    @classmethod
    def make(cls,name,pack):
        unsigned=cls.root/(name+'-unsigned.aab');signed=cls.root/(name+'.aab')
        target='.godot/exported/123/export-'+'a'*32+'-Main.scn'
        rows={'BundleConfig.pb':b'fixture', 'base/manifest/AndroidManifest.xml':xml(),
              'base/lib/arm64-v8a/libgodot_android.so':elf(), 'base/lib/arm64-v8a/libc++_shared.so':elf(),
              'installTime/manifest/AndroidManifest.xml':pack,'installTime/assets/project.binary':b'project',
              'installTime/assets/scenes/Main.tscn.remap':f'[remap]\n\npath="res://{target}"\n'.encode(),
              'installTime/assets/'+target:b'scene','installTime/assets/data.bin':b'data'}
        with zipfile.ZipFile(unsigned,'w') as z:
            for n,v in rows.items():z.writestr(n,v)
        cls.tool('jarsigner','-keystore',str(cls.key),'-storepass','fixturepass','-keypass','fixturepass','-signedjar',str(signed),str(unsigned),'fixture')
        return signed

    def execute(self, candidate, out, cert=None):
        return runner.execute(candidate,self.jar,cert or self.cert,self.jar_pin,1,out)

    def test_real_signature_and_all_four_receipts(self):
        out=self.root/'integrated-valid'
        record=self.execute(self.valid,out)
        result=verifier.verify(self.valid,self.jar,self.cert,self.jar_pin,1,out)
        self.assertEqual(record['status'],result['status'])
        self.assertEqual(result['aab_sha256'],runner.sha256(self.valid))
        bound=json.loads((out/'release-receipts.json').read_text())
        self.assertEqual(bound['signed_entries'],9)
        self.assertEqual(bound['game_asset_entries'],4)
        self.assertEqual(result['game_asset_entries'],bound['game_asset_entries'])
        self.assertEqual(result['game_asset_inventory_sha256'],bound['game_asset_inventory_sha256'])

    def test_delayed_pack_rejected_before_signature(self):
        out=self.root/'integrated-delayed'
        with self.assertRaises(subprocess.CalledProcessError) as error:self.execute(self.delayed,out)
        self.assertIn(b'install-time',error.exception.stderr)
        self.assertFalse(out.exists())

    def test_unsigned_asset_and_wrong_signer_rejected(self):
        modified=self.root/'modified.aab'
        with zipfile.ZipFile(self.valid) as a,zipfile.ZipFile(modified,'w') as b:
            for n in a.namelist():b.writestr(n,a.read(n))
            b.writestr('installTime/assets/unsigned.bin',b'unsigned')
        for candidate,cert,label in ((modified,self.cert,'unsigned'),(self.valid,'0'*64,'wrongcert')):
            out=self.root/('integrated-'+label)
            with self.assertRaises(subprocess.CalledProcessError) as error:self.execute(candidate,out,cert)
            self.assertIn(b'AAB upload signature verification failed',error.exception.stderr)
            self.assertFalse(out.exists())


if __name__=='__main__':unittest.main()
