import copy
import unittest
from audit_api36_split_payload import compare, PROFILE_PREFIX, PROFILES

NATIVE={"libgodot_android.so":"engine","libc++_shared.so":"cpp"}
def fixture():
    a={"installTime/assets/project.binary":"project","installTime/assets/chapter":"level",
       "base/assets/extra":"base"}
    a.update({"base/lib/arm64-v8a/"+n:v for n,v in NATIVE.items()})
    b={"base.apk":{"AndroidManifest.xml":"m","assets/extra":"base"},
       "assets.apk":{"AndroidManifest.xml":"m","assets/project.binary":"project","assets/chapter":"level"},
       "arm.apk":{"AndroidManifest.xml":"m",**{"lib/arm64-v8a/"+n:v for n,v in NATIVE.items()}}}
    return a,b

class SplitTests(unittest.TestCase):
    def test_partition(self):
        a,b=fixture();r=compare(a,b,NATIVE)
        self.assertEqual(r["asset_count"],3);self.assertEqual(r["native_count"],2)
    def test_missing_asset_pack(self):
        a,b=fixture();del b["assets.apk"]
        with self.assertRaisesRegex(ValueError,"Selected assets mismatch"):compare(a,b,NATIVE)
    def test_duplicate(self):
        a,b=fixture();b["base.apk"]["assets/chapter"]="level"
        with self.assertRaisesRegex(ValueError,"Duplicate"):compare(a,b,NATIVE)
    def test_changed_native_and_unexpected_abi(self):
        a,b=fixture();b["arm.apk"]["lib/arm64-v8a/libgodot_android.so"]="wrong"
        with self.assertRaisesRegex(ValueError,"native payload"):compare(a,b,NATIVE)
        a,b=fixture();b["arm.apk"]["lib/x86_64/libgodot_android.so"]="engine"
        with self.assertRaisesRegex(ValueError,"native payload"):compare(a,b,NATIVE)
    def test_extra_and_changed_asset(self):
        for n in ("assets/new","assets/chapter"):
            a,b=fixture();b["assets.apk"][n]="unexpected"
            with self.assertRaisesRegex(ValueError,"assets mismatch"):compare(a,b,NATIVE)
    def test_profile_provenance(self):
        a,b=fixture()
        for n in PROFILES:
            a[PROFILE_PREFIX+n]=n;b["base.apk"]["assets/dexopt/"+n]=n
        self.assertEqual(compare(a,b,NATIVE)["asset_count"],5)
        b["base.apk"]["assets/dexopt/baseline.prof"]="wrong"
        with self.assertRaisesRegex(ValueError,"assets mismatch"):compare(a,b,NATIVE)
    def test_manifest_required(self):
        a,b=fixture();del b["arm.apk"]["AndroidManifest.xml"]
        with self.assertRaisesRegex(ValueError,"Missing manifest"):compare(a,b,NATIVE)

if __name__=="__main__":unittest.main(verbosity=2)
