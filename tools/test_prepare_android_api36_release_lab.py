import copy
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from prepare_android_api36_lab import NATIVE
from prepare_android_api36_release_lab import prepare, pinned_release, release_preset, RELEASE_ID, RELEASE_HEAD
from test_prepare_android_api36_lab import CONFIG, PRESET as DEBUG_PRESET

PRESET = DEBUG_PRESET.replace("[preset.0.options]", 'exclude_filter="tests/*,scenes/*Studio*.tscn"\n[preset.0.options]')


class ReleasePreparationTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.project=self.root/"project";self.project.mkdir()
        self.native=self.root/"native";self.native.mkdir()
        self.receipt=self.root/"receipt.json"
        self.commit=self.root/"source_commit.txt";self.commit.write_text(RELEASE_HEAD+"\n")
        self.template=self.root/"template.zip"
        self.p=self.project/"export_presets.cfg";self.p.write_text(PRESET)
        self.jni=["Java_Example_"+str(i) for i in range(37)]
        self.report={"scope":"experimental_release_native_static_only","target":"template_release",
                     "native_alignment_pass":True,"debug_required_jni":37,"runtime_certified":False,
                     "production_approved":False,"apk_exported":False,"debug":{},"release":{}}
        # libc++ fixture cannot have the real SHA preimage. Use a scoped mock
        # of the immutable debug reference only, not the preparation logic.
        from unittest.mock import patch
        self.pins={n:hashlib.sha256(("debug"+n).encode()).hexdigest() for n in NATIVE}
        self.patch=patch.dict(NATIVE,self.pins,clear=True);self.patch.start();self.addCleanup(self.patch.stop)
        for n in NATIVE:
            data=(("debug" if n.startswith("libc++") else "release")+n).encode()
            (self.native/n).write_bytes(data)
            self.report["debug"][n]={"sha256":self.pins[n],"jni":self.jni if n.startswith("libgodot") else []}
            self.report["release"][n]={"sha256":hashlib.sha256(data).hexdigest(),"file":n,"soname":n,
                                      "bytes":len(data),"segments":[{"alignment":16384,"page_aligned":True}],
                                      "jni":self.jni if n.startswith("libgodot") else []}
        self.write()
        self.make_template()

    def write(self):
        data=json.dumps(self.report).encode()
        self.receipt.write_bytes(data)
        self.sha=hashlib.sha256(data).hexdigest()

    def make_template(self, missing_release=False):
        def aar(tag):
            buf=io.BytesIO()
            with zipfile.ZipFile(buf,"w") as z:
                for n in NATIVE:z.writestr("jni/arm64-v8a/"+n,(tag+n).encode())
                z.writestr("classes.jar",b"preserve")
            return buf.getvalue()
        self.debug_aar=aar("old-debug")
        with zipfile.ZipFile(self.template,"w") as z:
            z.writestr("config.gradle",CONFIG)
            z.writestr("gradle/wrapper/gradle-wrapper.properties","distributionUrl=https\\://services.gradle.org/distributions/gradle-8.2-bin.zip\n")
            z.writestr("gradlew","fixture")
            z.writestr("libs/debug/godot-lib.template_debug.aar",self.debug_aar)
            if not missing_release:z.writestr("libs/release/godot-lib.template_release.aar",aar("old-release"))

    def prepare(self):
        return prepare(self.project,self.template,self.native,self.receipt,self.sha,self.commit)

    def test_release_only_and_exact_debug_preservation(self):
        result=self.prepare()
        self.assertEqual(result["export_flag"],"--export-release")
        self.assertFalse(result["production_approved"])
        self.assertIn(RELEASE_ID,self.p.read_text())
        b=self.project/"android/build"
        self.assertEqual((b/"libs/debug/godot-lib.template_debug.aar").read_bytes(),self.debug_aar)
        with zipfile.ZipFile(b/"libs/release/godot-lib.template_release.aar") as z:
            for n in NATIVE:self.assertEqual(z.read("jni/arm64-v8a/"+n),(self.native/n).read_bytes())
            self.assertEqual(z.read("classes.jar"),b"preserve")

    def test_exact_ci_receipt_exclusion(self):
        s=release_preset(PRESET)
        self.assertIn('exclude_filter="tests/*,scenes/*Studio*.tscn,tools/api36_release_inputs.json"',s)
        self.assertNotIn('exclude_filter="tools/*"',s)
        for bad in (DEBUG_PRESET,PRESET.replace("tests/*","tools/api36_release_inputs.json"),
                    PRESET.replace("tests/*","tests/*,tests/*")):
            with self.subTest(preset=bad),self.assertRaises(ValueError):
                release_preset(bad)

    def test_receipt_pin_and_commit(self):
        self.receipt.write_text("{}")
        with self.assertRaisesRegex(ValueError,"SHA256"):self.prepare()
        self.write();self.commit.write_text("0"*40)
        with self.assertRaisesRegex(ValueError,"build commit"):self.prepare()
        self.assertFalse((self.project/"android").exists())

    def test_debug_reuse_denied_even_with_rehashed_receipt(self):
        n="libgodot_android.so";data=("debug"+n).encode()
        (self.native/n).write_bytes(data)
        self.report["release"][n].update(sha256=self.pins[n],bytes=len(data))
        self.write()
        with self.assertRaisesRegex(ValueError,"Debug engine reused"):self.prepare()

    def test_invalid_alignment_jni_or_claim_denied(self):
        base=copy.deepcopy(self.report)
        for change in ("alignment","jni","claim"):
            self.report=copy.deepcopy(base)
            if change=="alignment":self.report["release"]["libgodot_android.so"]["segments"][0]["alignment"]=4096
            if change=="jni":self.report["release"]["libgodot_android.so"]["jni"]=[]
            if change=="claim":self.report["production_approved"]=True
            self.write()
            with self.subTest(change=change),self.assertRaises(ValueError):self.prepare()

    def test_missing_release_aar_leaves_checkout_unchanged(self):
        self.make_template(missing_release=True)
        with self.assertRaisesRegex(ValueError,"separate release"):self.prepare()
        self.assertEqual(self.p.read_text(),PRESET)
        self.assertEqual(list(self.project.iterdir()),[self.p])

    def test_existing_android_or_signing_settings_denied(self):
        (self.project/"android").mkdir()
        with self.assertRaises(ValueError):self.prepare()
        with self.assertRaises(ValueError):release_preset(PRESET+'\nkeystore/release="secret.jks"\n')


if __name__=="__main__":
    unittest.main(verbosity=2)
