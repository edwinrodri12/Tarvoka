import unittest
import json
import tempfile
from pathlib import Path
import hashlib
from review_m03_live_board_archive import manifest,device,verify_report,PKG,APK,PASS,staged_revision,ADAPTER,GENERATED
H="a"*64
class ArchiveContract(unittest.TestCase):
    def setUp(self):
        self.a={
            "device_sdk.txt":b"33\n","device_abis.txt":b"x86_64\n","initial-packages.txt":b"",
            "install.txt":b"Success\n","immersive-confirmation.txt":b"confirmed\n",
            "badging.txt":("package: name='"+PKG+"' versionCode='1'\n").encode(),
            "entries.txt":b"lib/x86_64/libgodot_android.so\n",
            "signing.txt":b"Signer #1 certificate SHA-256 digest: "+H.encode(),
            "runtime-logcat.txt":b"M03_ANDROID_LIVE_BOARD_PASS\n",
            "apk.sha256":(H+"  "+APK+"\n").encode(),
        }
    def test_legacy_without_staged_receipts(self):
        self.assertEqual(staged_revision({},Path(".")),("1.39",None))
    def test_reject_partial_staged_receipts(self):
        with self.assertRaisesRegex(ValueError,"incomplete staged"):staged_revision({"adapter.sha256":b""},Path("."))
    def test_actual_adapter_regeneration(self):
        from prepare_m03_android_live_board import prepare
        with tempfile.TemporaryDirectory() as temp:
            source=Path(temp)/"source"
            art=source/"scripts/ui/M03CorvetteV1.gd"
            runner=source/"tests/android_m03_live_board/runner.gd"
            scene=source/"tests/android_m03_live_board/runner.tscn"
            adapter=source/ADAPTER
            for path in (art,runner,adapter):path.parent.mkdir(parents=True,exist_ok=True)
            art.write_text('root.set_meta("m03_art_revision","1.40")')
            runner.write_text('const EXPECTED_REVISION:="CANONICAL_REVISION"\n')
            scene.write_text('res://tests/android_m03_live_board/runner.gd')
            adapter.write_bytes(Path(__file__).with_name("prepare_m03_android_live_board.py").read_bytes())
            out=Path(temp)/"out"
            prepare(art,runner,scene,out/"qa_android_m03_live_board",Path(temp)/"revision.txt")
            def row(p,root):
                return hashlib.sha256((root/p).read_bytes()).hexdigest()+"  "+p+"\n"
            a={"adapter.sha256":row(ADAPTER,source).encode(),"generated.sha256":"".join(row(p,out) for p in sorted(GENERATED)).encode(),"expected-revision.txt":b"1.40\n"}
            revision,proof=staged_revision(a,source)
            self.assertEqual(revision,"1.40")
            self.assertEqual(set(proof["generated_sha256"]),GENERATED)
            a["expected-revision.txt"]=b"1.39\n"
            with self.assertRaisesRegex(ValueError,"authored revision"):staged_revision(a,source)
            a["expected-revision.txt"]=b"1.40\n"
            a["generated.sha256"]=a["generated.sha256"].replace(a["generated.sha256"][:64],b"0"*64,1)
            with self.assertRaisesRegex(ValueError,"generated runner SHA"):staged_revision(a,source)
    def test_valid(self): self.assertEqual(device(self.a),H)
    def test_reject_duplicate(self):
        with self.assertRaisesRegex(ValueError,"duplicate"):manifest((H+"  x\n"+H+"  x\n").encode(),{"x"})
    def test_reject_missing(self):
        with self.assertRaisesRegex(ValueError,"incomplete"):manifest((H+"  x\n").encode(),{"x","y"})
    def test_reject_unexpected(self):
        with self.assertRaisesRegex(ValueError,"unexpected"):manifest((H+"  ../x\n").encode(),{"x"})
    def test_device_mutations(self):
        for name,value in [("device_sdk.txt",b"34"),("device_abis.txt",b"arm64-v8a"),("initial-packages.txt",("package:"+PKG).encode()),("install.txt",b"Failure"),("immersive-confirmation.txt",b""),("badging.txt",b"other"),("entries.txt",b"lib/arm64-v8a/libgodot_android.so"),("signing.txt",b""),("runtime-logcat.txt",b"M03_ANDROID_LIVE_BOARD_PASS\nSCRIPT ERROR: false")]:
            with self.subTest(name=name):
                a=dict(self.a);a[name]=value
                with self.assertRaises(ValueError):device(a)
    def test_report_exact(self):
        data=(json.dumps({"frames":5})+"\n"+PASS+"\n").encode()
        verify_report(data,{"frames":5})
        with self.assertRaisesRegex(ValueError,"differs"):verify_report(data,{"frames":4})
    def test_report_no_pass(self):
        with self.assertRaisesRegex(ValueError,"inventory"):verify_report(b"{}\n",{})
if __name__=="__main__":unittest.main()
