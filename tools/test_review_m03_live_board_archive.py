import unittest
import json
from review_m03_live_board_archive import manifest,device,verify_report,PKG,APK,PASS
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
