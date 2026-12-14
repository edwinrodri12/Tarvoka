import unittest
from unittest.mock import patch
from android_x86_page_device import DeviceContract, PACKAGE, PRODUCTION, RELEASE
from android_release_save_observer import ReleaseObserver, SLOTS
from test_android_x86_page_device import DeviceContractTests


class ReleaseObserverTests(unittest.TestCase):
    def setUp(self):
        fixture=DeviceContractTests();fixture.setUp()
        self.rows=fixture.rows
        self.rows['shell','id','-u']='0'
        self.rows['shell','dumpsys','package',RELEASE]='Packages:\n  versionCode=1 minSdk=23 targetSdk=36\n  flags=[ HAS_CODE ]\n  pkgFlags=[ HAS_CODE ]\n  primaryCpuAbi=x86_64'
        self.env=dict(GITHUB_ACTIONS='true',RUNNER_ENVIRONMENT='github-hosted',ANDROID_SERIAL='emulator-5554')
        self.contract=DeviceContract('emulator-5554',36,16384,RELEASE)
        self.refusal=dict(returncode=1,message='run-as: package not debuggable: '+RELEASE)
        self.raw=b'{"version":1}'
        self.calls=[]
        def read(*args):
            self.calls.append(args);return self.raw
        self.observer=ReleaseObserver(self.contract,lambda *args:self.rows[args],read,lambda:self.refusal,environment=self.env)

    def test_exact_read_only_slots(self):
        row=self.observer.verify();self.assertEqual(row['status'],'PASS')
        for n in sorted(SLOTS):
            self.assertEqual(self.observer.snapshot(n),self.raw)
        self.assertEqual(self.calls,[('exec-out','cat','/data/user/0/'+RELEASE+'/files/'+n) for n in sorted(SLOTS)])

    def test_unverified_unknown_and_invalid_save_refused(self):
        with self.assertRaises(ValueError):self.observer.snapshot(next(iter(SLOTS)))
        self.observer.verify()
        for name in ('../other','/data/system/accounts.db','unknown.json'):
            with self.assertRaises(ValueError):self.observer.snapshot(name)
        self.assertFalse(self.calls)
        for raw in (b'',b'[]',b'cat failed',b'x'*262145):
            self.raw=raw
            with self.assertRaises(ValueError):self.observer.snapshot(next(iter(SLOTS)))

    def test_refuse_environment_or_wrong_root(self):
        for key,bad in (('GITHUB_ACTIONS','false'),('RUNNER_ENVIRONMENT','self-hosted'),('ANDROID_SERIAL','emulator-5556')):
            old=self.env[key];self.env[key]=bad
            with self.assertRaises(ValueError):self.observer.verify()
            self.env[key]=old
        self.rows['shell','id','-u']='2000'
        with self.assertRaisesRegex(ValueError,'root of disposable'):self.observer.verify()
        self.assertFalse(self.calls)

    def test_refuse_debug_test_mode_and_unproven_refusal(self):
        key=('shell','dumpsys','package',RELEASE);old=self.rows[key]
        for bad in (old.replace('HAS_CODE','HAS_CODE DEBUGGABLE'),old.replace('HAS_CODE','HAS_CODE TEST_ONLY'),old.replace('targetSdk=36','targetSdk=35'),'targetSdk=36'):
            self.rows[key]=bad
            with self.assertRaises(ValueError):self.observer.verify()
        self.rows[key]=old
        for refusal in (dict(returncode=0,message='not debuggable'),dict(returncode=1,message='permission denied')):
            self.refusal=refusal
            with self.assertRaisesRegex(ValueError,'run-as'):self.observer.verify()
        self.assertFalse(self.calls)

    def test_revalidate_device_before_every_read(self):
        self.observer.verify();self.rows['shell','getconf','PAGE_SIZE']='4096'
        with self.assertRaisesRegex(ValueError,'page size'):self.observer.snapshot(next(iter(SLOTS)))
        self.assertFalse(self.calls)

    def test_package_scope_and_clean_inventory(self):
        with self.assertRaises(ValueError):DeviceContract('emulator-5554',36,16384,PRODUCTION)
        with self.assertRaises(ValueError):DeviceContract('emulator-5554',36,16384,'other')
        self.observer.contract=DeviceContract('emulator-5554',36,16384,PACKAGE)
        with self.assertRaisesRegex(ValueError,'release contract'):self.observer.verify()
        self.rows['shell','pm','list','packages','-u']='package:android\npackage:'+RELEASE
        with self.assertRaisesRegex(ValueError,'existing'):self.contract.ensure_clean(lambda *args:self.rows[args])


if __name__=='__main__':unittest.main()
