import copy
import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile

from audit_android_release_bundle import manifest_contract, asset_parity, RELEASE_ID

MANIFEST = '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="'+RELEASE_ID+'"><uses-sdk android:minSdkVersion="21" android:targetSdkVersion="36"/><application android:extractNativeLibs="true"/></manifest>'
BADGING = "package: name='"+RELEASE_ID+"' versionCode='1'\nsdkVersion:'21'\ntargetSdkVersion:'36'\nnative-code: 'arm64-v8a'\n"
CONFIG={"optimizations":{"uncompressNativeLibraries":{"alignment":"PAGE_ALIGNMENT_16K"}}}


class ReleaseBundleTests(unittest.TestCase):
    def test_valid_nondebug_manifest(self):
        out=manifest_contract(MANIFEST,BADGING,CONFIG)
        self.assertFalse(out["debuggable"])
        self.assertEqual(out["target_sdk"],36)

    def test_debug_or_test_only_refused(self):
        for attr in ("debuggable","testOnly"):
            with self.subTest(attr=attr),self.assertRaises(ValueError):
                manifest_contract(MANIFEST.replace("<application ","<application android:"+attr+'="true" '),BADGING,CONFIG)
        with self.assertRaises(ValueError):
            manifest_contract(MANIFEST,BADGING+"application-debuggable\n",CONFIG)

    def test_package_sdk_abi_and_alignment_drift(self):
        for m,b in ((MANIFEST.replace(RELEASE_ID,"com.edwinrodri12.tarvoka"),BADGING),
                    (MANIFEST.replace('Version="36"','Version="34"'),BADGING),
                    (MANIFEST,BADGING.replace("arm64-v8a","x86_64"))):
            with self.subTest(m=m,b=b),self.assertRaises(ValueError):manifest_contract(m,b,CONFIG)
        c=copy.deepcopy(CONFIG);c["optimizations"]["uncompressNativeLibraries"]["alignment"]="PAGE_ALIGNMENT_4K"
        with self.assertRaises(ValueError):manifest_contract(MANIFEST,BADGING,c)

    def test_asset_inventory_same_paths_report_changed(self):
        with tempfile.TemporaryDirectory() as t:
            a=Path(t)/"debug.aab";b=Path(t)/"release.aab"
            def write(p,files):
                with zipfile.ZipFile(p,"w") as z:
                    for n,v in files.items():z.writestr("installTime/assets/"+n,v)
            original={"game.gdc":b"debug","audio/move.wav":b"pcm"}
            write(a,original);write(b,{**original,"game.gdc":b"release"})
            pin=hashlib.sha256(a.read_bytes()).hexdigest()
            result=asset_parity(b,a,pin)
            self.assertEqual(result["changed_paths"],["installTime/assets/game.gdc"])
            self.assertEqual(result["identical_bytes"],1)
            write(b,{"game.gdc":b"release"})
            with self.assertRaisesRegex(ValueError,"inventory differs"):asset_parity(b,a,pin)
            write(b,{**original,"audio/move.wav":b"wrong"})
            with self.assertRaisesRegex(ValueError,"audio PCM"):asset_parity(b,a,pin)
            with self.assertRaisesRegex(ValueError,"Wrong debug reference"):asset_parity(b,a,"0"*64)


if __name__=="__main__":
    unittest.main(verbosity=2)
