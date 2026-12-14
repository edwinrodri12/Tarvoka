import tempfile
from pathlib import Path
import unittest
from unittest.mock import patch
from android_api36_device_preflight import inspect,validate_apk,PRODUCTION,PACKAGE

def fake(**changes):
    rows={
      ("get-state",):"device",
      ("shell","getconf","PAGE_SIZE"):"16384",
      ("shell","getprop","ro.build.version.sdk"):"36",
      ("shell","uname","-m"):"aarch64",
      ("shell","getprop","ro.product.cpu.abilist"):"arm64-v8a",
      ("shell","getprop","ro.kernel.qemu"):"0",
      ("shell","getprop","ro.boot.qemu"):"",
      ("shell","am","get-current-user"):"0",
      ("shell","pm","list","users"):"Users:\n UserInfo{0:Owner:13} running\n UserInfo{10:Work:30}",
      ("shell","pm","list","packages","--user","0","-u",PRODUCTION):"",
      ("shell","pm","list","packages","--user","10","-u",PRODUCTION):"",
    }
    keys={"page":("shell","getconf","PAGE_SIZE"),"sdk":("shell","getprop","ro.build.version.sdk"),
          "qemu":("shell","getprop","ro.kernel.qemu"),"abi":("shell","getprop","ro.product.cpu.abilist"),
          "users":("shell","pm","list","users"),"work":("shell","pm","list","packages","--user","10","-u",PRODUCTION)}
    for k,v in changes.items():rows[keys[k]]=v
    return lambda *args:rows[args]

class Tests(unittest.TestCase):
    def test_eligible_not_runtime(self):
        r=inspect(fake())
        self.assertTrue(r["eligible_for_separate_lab_review"])
        self.assertFalse(r["device_modified"])
        self.assertFalse(r["runtime_certified"])
    def test_wrong_device(self):
        r=inspect(fake(page="4096",sdk="35",qemu="1",abi="x86_64"))
        self.assertEqual(set(r["blockers"]),{"not_16k","not_api36","not_native_arm64","emulator_flag_present"})
    def test_both_packages_on_secondary_user(self):
        r=inspect(fake(work="package:"+PRODUCTION+"\npackage:"+PACKAGE))
        self.assertEqual(set(r["blockers"]),{"production_package_registered","lab_package_registered"})
        self.assertEqual(r["registered_user_ids"][PACKAGE],[10])
    def test_similar_package(self):
        self.assertTrue(inspect(fake(work="package:"+PACKAGE+".other"))["eligible_for_separate_lab_review"])
    def test_invalid_rows_fail_closed(self):
        for ch in ({"page":"unknown"},{"users":"Users:\n permission denied"},{"work":"Error: denied"},{"qemu":"yes"},
                   {"users":"Users:\n UserInfo{0:Owner:13}\n unknown"}):
            with self.subTest(ch=ch),self.assertRaises(ValueError):inspect(fake(**ch))
    def test_concurrent_change(self):
        run=fake();n=0
        def changed(*a):
            nonlocal n
            if a==("shell","pm","list","users"):
                n+=1
                if n==2:return "Users:\n UserInfo{0:Owner:13}"
            return run(*a)
        with self.assertRaisesRegex(ValueError,"user state changed"):inspect(changed)
    def test_exact_file_rejected(self):
        import hashlib
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"lab.apk";p.write_bytes(b"abc")
            with self.assertRaises(ValueError):validate_apk(p)
            with patch("android_api36_device_preflight.APK_BYTES",3):
                with self.assertRaisesRegex(ValueError,"SHA256"):validate_apk(p)
                with patch("android_api36_device_preflight.APK_SHA",hashlib.sha256(b"abc").hexdigest()):
                    validate_apk(p)
                    link=Path(t)/"link.apk";link.symlink_to(p)
                    with self.assertRaises(ValueError):validate_apk(link)
if __name__=="__main__":unittest.main(verbosity=2)
