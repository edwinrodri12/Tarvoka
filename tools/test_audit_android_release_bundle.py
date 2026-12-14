import copy
import hashlib
from pathlib import Path
import tempfile
import unittest
import zipfile

from audit_android_release_bundle import manifest_contract, asset_parity, universal_asset_parity, PROFILE_PREFIX, PROFILE_NAMES, RELEASE_ID, STUDIO_EXCLUSIONS, RETAINED_TERRAIN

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

    def test_exact_profile_relocations_and_mutations(self):
        with tempfile.TemporaryDirectory() as t:
            a=Path(t)/"bundle.aab"; b=Path(t)/"universal.apk"
            def write(p,files):
                with zipfile.ZipFile(p,"w") as z:
                    for n,v in files.items():z.writestr(n,v)
            original={"installTime/assets/game.gdc":b"game","base/assets/android.dat":b"base"}
            original.update({PROFILE_PREFIX+n:n.encode() for n in PROFILE_NAMES})
            apk={"assets/game.gdc":b"game","assets/android.dat":b"base"}
            apk.update({"assets/dexopt/"+n:n.encode() for n in PROFILE_NAMES})
            write(a,original);write(b,apk)
            r=universal_asset_parity(a,b)
            self.assertEqual(r["universal_assets_verified"],4)
            self.assertEqual(len(r["baseline_profile_relocations"]),2)
            for bad in ({**apk,"assets/unknown.bin":b"extra"},
                        {**apk,"assets/dexopt/baseline.prof":b"altered"},
                        {n:v for n,v in apk.items() if not n.endswith(".profm")},
                        {**apk,"assets/game.gdc":b"changed"}):
                write(b,bad)
                with self.assertRaisesRegex(ValueError,"Universal asset inventory"):universal_asset_parity(a,b)
            write(b,apk)
            for bad in ({**original,PROFILE_PREFIX+"unexpected":b"x"},
                        {n:v for n,v in original.items() if not n.endswith(".profm")},
                        {**original,"base/assets/dexopt/baseline.prof":b"collision"}):
                write(a,bad)
                with self.assertRaises(ValueError):universal_asset_parity(a,b)

    def test_ci_receipt_rejected_even_if_both_bundles_contain_it(self):
        with tempfile.TemporaryDirectory() as t:
            a=Path(t)/"debug.aab"; b=Path(t)/"release.aab"
            for p in (a,b):
                with zipfile.ZipFile(p,"w") as z:
                    z.writestr("installTime/assets/game.gdc",b"game")
                    z.writestr("installTime/assets/tools/api36_release_inputs.json",b"receipt")
            with self.assertRaisesRegex(ValueError,"CI input receipt leaked"):
                asset_parity(b,a,hashlib.sha256(a.read_bytes()).hexdigest())

    def test_exact_studio_exclusions_are_required_not_optional(self):
        with tempfile.TemporaryDirectory() as tmp:
            a=Path(tmp)/"debug.aab"; b=Path(tmp)/"release.aab"
            def write(p,files):
                with zipfile.ZipFile(p,"w") as z:
                    for n,v in files.items():z.writestr(n,v)
            retained={n:b"terrain" for n in RETAINED_TERRAIN}
            retained["installTime/assets/audio/move.wav"]=b"pcm"
            original={**retained,**{n:b"studio" for n in STUDIO_EXCLUSIONS}}
            write(a,original);pin=hashlib.sha256(a.read_bytes()).hexdigest()
            write(b,retained)
            out=asset_parity(b,a,pin,studio_clean=True)
            self.assertEqual(out["removed_paths"],sorted(STUDIO_EXCLUSIONS))
            self.assertEqual(out["entries"],len(retained))
            self.assertFalse(out["same_inventory"])
            with self.assertRaises(ValueError):asset_parity(b,a,pin)
            for bad in (original, {**retained,next(iter(STUDIO_EXCLUSIONS)):b"studio"},
                        {**retained,"installTime/assets/extra":b"extra"},
                        {k:v for k,v in retained.items() if k not in RETAINED_TERRAIN}):
                write(b,bad)
                with self.assertRaises(ValueError):asset_parity(b,a,pin,studio_clean=True)
            write(b,{**retained,"installTime/assets/audio/move.wav":b"changed"})
            with self.assertRaisesRegex(ValueError,"audio PCM"):asset_parity(b,a,pin,studio_clean=True)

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
