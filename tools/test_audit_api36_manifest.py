import os
from pathlib import Path
import unittest
import xml.etree.ElementTree as ET

from audit_api36_manifest import ANDROID, LAB, PACKAGE, LAUNCHER, RECEIVER, FILE_PROVIDER, aapt_tree, inspect, projection, paths, xml

# The immutable manifests are fetched from the successful bundle laboratory.
# Synthetic mutation cases must never be accepted merely because the baseline passes.
ROOT = Path(os.environ["TARVOKA_MANIFEST_FIXTURES"])
BASE = (ROOT / "bundle-manifest.xml").read_bytes()
PACK = (ROOT / "install-time-manifest.xml").read_bytes()
APK = (ROOT / "apk-manifest.txt").read_bytes()
PROVIDER = (ROOT / "provider-tree.txt").read_bytes()


class ManifestTests(unittest.TestCase):
    def test_actual_bundle_and_apk(self):
        r = inspect(BASE, PACK, APK, PROVIDER, "lab")
        self.assertTrue(r["manifest_contract_passed"])
        self.assertFalse(r["production_approved"])
        self.assertEqual(r["base_apk_projection"]["requested_permissions"], [])
        self.assertEqual(len(r["base_apk_projection"]["components"]), 6)
        self.assertTrue(any(p["broad_scope_review"] for p in r["file_provider_paths"]))

    def test_permission_mutations(self):
        for name in ("uses-permission", "uses-permission-sdk-23", "permission", "queries"):
            with self.subTest(name=name):
                root = xml(BASE)
                ET.SubElement(root, name, {ANDROID+"name": "android.permission.INTERNET"})
                with self.assertRaises(ValueError):
                    projection(root, "lab")

    def test_exported_provider(self):
        root = xml(BASE)
        p = next(x for x in root.find("application").findall("provider") if x.get(ANDROID+"name") == FILE_PROVIDER)
        p.set(ANDROID+"exported","true")
        with self.assertRaises(ValueError):
            projection(root,"lab")

    def test_receiver_permission_and_action(self):
        for key,value in (("permission","android.permission.INTERNET"), ("exported","false")):
            root=xml(BASE)
            root.find("application/receiver").set(ANDROID+key,value)
            with self.assertRaises(ValueError):
                projection(root,"lab")
        root=xml(BASE)
        root.find("application/receiver/intent-filter/action").set(ANDROID+"name","unexpected")
        with self.assertRaises(ValueError):
            projection(root,"lab")

    def test_launcher_deep_link_rejected(self):
        root=xml(BASE)
        ET.SubElement(root.find("application/activity/intent-filter"),"data",{ANDROID+"scheme":"https"})
        with self.assertRaises(ValueError):
            projection(root,"lab")

    def test_application_overrides(self):
        for key,val in (("allowBackup","true"),("requestLegacyExternalStorage","true"),
                        ("usesCleartextTraffic","true"),("networkSecurityConfig","@xml/network")):
            root=xml(BASE)
            root.find("application").set(ANDROID+key,val)
            with self.assertRaises(ValueError):
                projection(root,"lab")

    def test_binary_mutation(self):
        root=aapt_tree(APK)
        self.assertEqual(root.get("package"),LAB)
        changed=APK.replace(b'android:targetSdkVersion(0x01010270)=(type 0x10)0x24',
                            b'android:targetSdkVersion(0x01010270)=(type 0x10)0x23')
        self.assertNotEqual(changed,APK)
        with self.assertRaises(ValueError):
            inspect(BASE,PACK,changed,PROVIDER,"lab")

    def test_bundle_apk_mismatch(self):
        root=xml(BASE)
        root.find("application").set(ANDROID+"enableOnBackInvokedCallback","false")
        with self.assertRaises(ValueError):
            inspect(ET.tostring(root),PACK,APK,PROVIDER,"lab")

    def test_asset_pack_mutation(self):
        changed=PACK.replace(b'dist:include="true"',b'dist:include="false"')
        self.assertNotEqual(changed,PACK)
        with self.assertRaises(ValueError):
            inspect(BASE,changed,APK,PROVIDER,"lab")

    def test_lab_cannot_be_release(self):
        with self.assertRaises(ValueError):
            projection(xml(BASE),"release")
        root=xml(BASE.replace(LAB.encode(),PACKAGE.encode()))
        with self.assertRaises(ValueError):
            projection(root,"release")
        app=root.find("application")
        app.set(ANDROID+"debuggable","false")
        app.remove(app.find("profileable"))
        self.assertFalse(projection(root,"release")["debuggable"])

    def test_provider_paths(self):
        p=ET.fromstring('<paths><files-path name="exports" path="exports/"/></paths>')
        self.assertFalse(paths(p)[0]["broad_scope_review"])
        p=ET.fromstring('<paths><files-path name="all" path="/"/></paths>')
        self.assertTrue(paths(p)[0]["broad_scope_review"])
        p=ET.fromstring('<paths><files-path name="a" path="x"/><files-path name="a" path="y"/></paths>')
        with self.assertRaises(ValueError):
            paths(p)

    def test_parser_fail_closed(self):
        for payload in (b"E: manifest (line=1)\n  A: x=(type 0x99)0x1",
                        b"E: manifest (line=1)\n  A: x=\"a\"\n  A: x=\"b\"",
                        b"E: manifest (line=1)\nE: manifest (line=2)"):
            with self.assertRaises(ValueError):
                aapt_tree(payload)
        with self.assertRaises(ValueError):
            xml(b"<!DOCTYPE manifest><manifest/>")


if __name__ == "__main__":
    unittest.main(verbosity=2)
