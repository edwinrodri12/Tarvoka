import unittest
from android_x86_page_device import DeviceContract, PACKAGE, PRODUCTION, normalize_component, home_sample_valid, settle_after_install
import tempfile
import json
from pathlib import Path


class DeviceContractTests(unittest.TestCase):
    def setUp(self):
        self.d=DeviceContract('emulator-5554',36,16384)
        self.path='/data/app/~~abc/com.edwinrodri12.tarvoka.playableqa-abc==/base.apk'
        self.pin='a'*64
        self.rows={('get-serialno',):'emulator-5554',('shell','uname','-m'):'x86_64',('shell','getconf','PAGE_SIZE'):'16384',
                   ('shell','pm','list','packages','-u'):'package:android',('shell','pm','path',PACKAGE):'package:'+self.path,
                   ('shell','dumpsys','package',PACKAGE):'Packages:\n  primaryCpuAbi=x86_64',('shell','sha256sum',self.path):self.pin+'  '+self.path}
        for name,value in {'ro.kernel.qemu':'1','ro.boot.qemu':'1','ro.build.version.sdk':'36','sys.boot_completed':'1',
                           'ro.product.cpu.abilist':'x86_64,x86','ro.product.cpu.abilist64':'x86_64','ro.build.fingerprint':'google/test/test:16/QA',
                           'bionic.linker.16kb.app_compat.enabled':'false','pm.16kb.app_compat.disabled':'true'}.items():self.rows['shell','getprop',name]=value

    def query(self,*args):return self.rows[args]

    def test_good_device_and_installed_bytes(self):
        self.assertEqual(self.d.inspect(self.query)['page_size'],'16384');self.d.ensure_clean(self.query)
        self.assertEqual(self.d.verify_installed(self.query,self.pin)['installed_apk_sha256'],self.pin)

    def test_reject_wrong_identity_page_and_boot(self):
        for key,bad in [(('get-serialno',),'emulator-5556'),(('shell','getconf','PAGE_SIZE'),'4096'),(('shell','uname','-m'),'aarch64'),(('shell','getprop','ro.product.cpu.abilist64'),'arm64-v8a,x86_64'),(('shell','getprop','sys.boot_completed'),'0'),(('shell','getprop','ro.build.version.sdk'),'35')]:
            with self.subTest(key=key):
                old=self.rows[key];self.rows[key]=bad
                with self.assertRaises(ValueError):self.d.inspect(self.query)
                self.rows[key]=old
        self.rows['shell','getprop','ro.kernel.qemu']='0';self.rows['shell','getprop','ro.boot.qemu']='0'
        with self.assertRaises(ValueError):self.d.inspect(self.query)

    def test_compat_fallback_and_unknown_rejected(self):
        key=('shell','getprop','bionic.linker.16kb.app_compat.enabled')
        for bad in ('','true','fatal'):
            self.rows[key]=bad
            with self.assertRaisesRegex(ValueError,'fallback'):self.d.inspect(self.query)
        self.rows[key]='false';self.rows['shell','getprop','pm.16kb.app_compat.disabled']='false'
        with self.assertRaisesRegex(ValueError,'fallback'):self.d.inspect(self.query)
        self.rows['shell','getconf','PAGE_SIZE']='4096'
        self.assertEqual(DeviceContract('emulator-5554',36,4096).inspect(self.query)['page_size'],'4096')

    def test_existing_packages_rejected(self):
        for p in (PACKAGE,PRODUCTION):
            self.rows['shell','pm','list','packages','-u']='package:android\npackage:'+p
            with self.assertRaisesRegex(ValueError,'existing'):self.d.ensure_clean(self.query)

    def test_installed_wrong_path_abi_digest(self):
        pathkey=('shell','pm','path',PACKAGE)
        for bad in ('','package:/data/app/a/../base.apk','package:/data/app/a/base.apk\npackage:/data/app/a/split.apk'):
            self.rows[pathkey]=bad
            with self.assertRaises(ValueError):self.d.verify_installed(self.query,self.pin)
        self.rows[pathkey]='package:'+self.path
        self.rows['shell','dumpsys','package',PACKAGE]='primaryCpuAbi=arm64-v8a'
        with self.assertRaises(ValueError):self.d.verify_installed(self.query,self.pin)
        self.rows['shell','dumpsys','package',PACKAGE]='primaryCpuAbi=x86_64'
        self.rows['shell','sha256sum',self.path]='b'*64+'  '+self.path
        with self.assertRaisesRegex(ValueError,'bytes differ'):self.d.verify_installed(self.query,self.pin)

    def test_reject_invalid_contract(self):
        for args in [('usb-123',36,16384),('emulator-5554',33,16384),('emulator-5554',36,8192),('emulator-5554','36',16384)]:
            with self.assertRaises(ValueError):DeviceContract(*args)


class StartupTests(unittest.TestCase):
    HOME='com.android.launcher/com.android.launcher.Home'
    def row(self):
        return dict(windows='mCurrentFocus=Window{abc u0 com.android.launcher/.Home}',
                    bootanim='stopped',boot_completed='1',provisioned='1',user_setup='1',
                    meminfo='MemTotal: 3900000 kB\nMemAvailable: 1900000 kB')
    def test_home_requires_setup_memory_and_focus(self):
        self.assertEqual(normalize_component('com.android.launcher/.Home'),self.HOME)
        self.assertTrue(home_sample_valid(self.row(),self.HOME))
        for key,bad in [('bootanim','running'),('provisioned','0'),('user_setup','0'),
                        ('meminfo','MemTotal: 2500000 kB'),('windows','mCurrentFocus=Window{abc u0 com.google.android.gms/.Welcome}'),
                        ('windows','mCurrentFocus=Window{abc u0 Application Not Responding: com.android.launcher/.Home}'),
                        ('windows',self.row()['windows']+'\n'+self.row()['windows'])]:
            with self.subTest(key=key):
                row=self.row();row[key]=bad
                self.assertFalse(home_sample_valid(row,self.HOME))
    def test_no_animation_requires_positive_disable_and_live_inventory(self):
        row=self.row()
        row.update(bootanim='',bootanim_disabled=['1',''],process_names='NAME\ninit\nsystem_server\nsurfaceflinger')
        self.assertTrue(home_sample_valid(row,self.HOME))
        for key,value in [('boot_completed','0'),('bootanim_disabled',['','']),
                          ('bootanim_disabled',['1','0']),('bootanim','running'),
                          ('process_names',''),('process_names','NAME\nsystem_server'),
                          ('process_names','NAME\nsystem_server\nsurfaceflinger\n/system/bin/bootanimation'),
                          ('process_names','NAME\nsystem_server\nsurfaceflinger\nbootanim')]:
            with self.subTest(key=key,value=value):
                self.assertFalse(home_sample_valid(dict(row,**{key:value}),self.HOME))
        self.assertFalse(home_sample_valid(dict(self.row(),boot_completed=''),self.HOME))

    def test_no_animation_reads_actual_properties_and_inventory(self):
        with tempfile.TemporaryDirectory() as tmp:
            calls=[]
            def query(*args):
                calls.append(args)
                if args[1]=='cmd':return 'com.android.launcher/.Home'
                if args[1]=='dumpsys':return self.row()['windows']
                if args[1]=='settings':return '1'
                if args[1]=='cat':return self.row()['meminfo']
                if args[1]=='ps':return 'NAME\nsystem_server\nsurfaceflinger'
                if args[1]=='getprop':
                    return {'init.svc.bootanim':'','sys.boot_completed':'1',
                            'ro.boot.debug.sf.nobootanimation':'1','debug.sf.nobootanimation':''}[args[2]]
                self.fail(str(args))
            settle_after_install(query,lambda:'All broadcast queues are idle!',tmp,lambda _:None)
            receipt=json.loads((Path(tmp)/'page-startup-preflight.json').read_text())
            self.assertEqual(receipt['status'],'PASS')
            self.assertEqual(len(receipt['samples']),3)
            self.assertEqual(calls.count(('shell','ps','-A','-o','NAME')),3)

    def test_requires_three_consecutive_samples(self):
        with tempfile.TemporaryDirectory() as tmp:
            calls=[]
            seq=iter([True,False,True,True,True])
            def query(*args):
                if args[1:3]==('cmd','package'):return 'priority=0\ncom.android.launcher/.Home'
                if args[1:3]==('dumpsys','window'):
                    good=next(seq);calls.append(good)
                    return self.row()['windows'] if good else 'mCurrentFocus=Window{abc u0 com.google.android.gms/.Welcome}'
                if args[1]=='getprop':return '1' if args[2]=='sys.boot_completed' else 'stopped'
                if args[1]=='settings':return '1'
                if args[1]=='cat':return self.row()['meminfo']
                self.fail(str(args))
            settle_after_install(query,lambda:'All broadcast queues are idle!',tmp,lambda _:None)
            receipt=json.loads((Path(tmp)/'page-startup-preflight.json').read_text())
            self.assertEqual(receipt['status'],'PASS')
            self.assertEqual(len(calls),5)
    def test_failed_broadcast_and_unstable_home_preserved(self):
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError,'broadcast'):
                settle_after_install(lambda *a:self.fail('queried too early'),lambda:'not idle',tmp,lambda _:None)
            self.assertEqual(json.loads((Path(tmp)/'page-startup-preflight.json').read_text())['status'],'FAIL')
        with tempfile.TemporaryDirectory() as tmp:
            def query(*args):
                if args[1]=='cmd':return 'com.android.launcher/.Home'
                if args[1]=='dumpsys':return 'mCurrentFocus=Window{abc u0 com.google.android.gms/.Welcome}'
                if args[1]=='getprop':return '1' if args[2]=='sys.boot_completed' else 'stopped'
                if args[1]=='settings':return '1'
                return self.row()['meminfo']
            with self.assertRaisesRegex(ValueError,'did not stabilize'):
                settle_after_install(query,lambda:'All broadcast queues are idle!',tmp,lambda _:None)
            receipt=json.loads((Path(tmp)/'page-startup-preflight.json').read_text())
            self.assertEqual(receipt['status'],'FAIL')
            self.assertEqual(len(receipt['samples']),30)


if __name__=='__main__':unittest.main()
