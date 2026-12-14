import struct
import tempfile
import zlib
import unittest
from pathlib import Path

from collect_api36_release_lifecycle import PACKAGE, CANDIDATE, collect, installed_identity, wait_state, png_dimensions
from api36_release_lab_device import isolated, PRODUCTION


def tiny_png():
    def chunk(kind, data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1,1,8,2,0,0,0))
            +chunk(b"IDAT",zlib.compress(b"\x00\xff\x00\x00"))+chunk(b"IEND",b""))


class FakeDevice:
    path="/data/app/~~test/com.edwinrodri12.tarvoka.api36releaseqa-test/base.apk"
    component=PACKAGE+"/.GodotApp"
    png=tiny_png()

    def __init__(self):
        self.sha=CANDIDATE
        self.page="16384"
        self.process=""
        self.foreground=False
        self.starts=0
        self.homes=0
        self.fail_resume=False
        self.fatal=False
        self.foreign_focus=False
        self.production=False
        self.secondary=False
        self.registered=True
        self.sdk="36"
        self.emulator="0"
        self.bad_inventory=False
        self.changing_users=False
        self.user_reads=0
        self.ambiguous_focus=False
        self.foreign_user=False
        self.resumed_pair=True
        self.resume_conflict=False
        self.resume_duplicate=False

    def run(self,*args):
        if args==("get-state",): return "device"
        if args==("shell","getconf","PAGE_SIZE"): return self.page
        if args==("shell","uname","-m"): return "aarch64"
        if args==("shell","getprop","ro.product.cpu.abilist"): return "arm64-v8a"
        if args==("shell","getprop","ro.build.version.sdk"): return self.sdk
        if args[:2]==("shell","getprop") and args[2] in ("ro.kernel.qemu","ro.boot.qemu"): return self.emulator
        if args==("shell","pm","list","users"):
            self.user_reads+=1
            return "Users:\n UserInfo{0:Owner:13}\n UserInfo{10:Lab:10}"+("\n malformed" if self.bad_inventory else "")+("\n UserInfo{11:Other:10}" if self.changing_users and self.user_reads>1 else "")
        if args[:4]==("shell","pm","list","packages"):
            user=args[5];rows=[]
            if self.production and user=="10":rows.append("package:"+PRODUCTION)
            if self.registered and (user=="0" or self.secondary):rows.append("package:"+PACKAGE)
            return "\n".join(rows)
        if args==("shell","am","get-current-user"): return "0"
        if args==("shell","pm","path","--user","0",PACKAGE): return "package:"+self.path
        if args==("shell","sha256sum",self.path): return self.sha+"  "+self.path
        if args[:4]==("shell","cmd","package","resolve-activity"): return self.component
        if args==("shell","ps","-A"): return ("USER PID NAME\nu0_a12 99 "+PACKAGE) if self.process else "USER PID NAME"
        if args[:4]==("shell","am","start","-W"):
            self.starts+=1
            self.process="100" if self.fail_resume and self.starts>1 else "99"
            self.foreground=True
            return "Status: ok"
        if args==("shell","pidof",PACKAGE): return self.process
        if args==("shell","dumpsys","activity","activities"):
            component=self.component if self.foreground else "com.android.launcher/.Launcher"
            first="topResumedActivity=ActivityRecord{abc u0 "+component+" t1}"
            second="ResumedActivity: ActivityRecord{abc u0 "+("com.android.launcher/.Launcher" if self.resume_conflict else component)+" t1}"
            if self.resume_duplicate:second=first
            return first+("\n"+second if self.resumed_pair else "")
        if args==("shell","dumpsys","window","displays"):
            component=self.component if self.foreground and not self.foreign_focus else "com.android.launcher/.Launcher"
            user="10" if self.foreign_user else "0"
            return "mCurrentFocus=Window{123 u"+user+" "+component+"}"+("\n mCurrentFocus=Window{456 u0 com.android.launcher/.Launcher}" if self.ambiguous_focus else "")
        if args==("shell","input","keyevent","KEYCODE_HOME"):
            self.homes+=1
            self.foreground=False
            return ""
        if args[:2]==("logcat","-d"): return "FATAL EXCEPTION" if self.fatal else "Godot started"
        raise AssertionError(args)

    def capture(self): return self.png


class LifecycleCollectionTests(unittest.TestCase):
    def run_collection(self,d):
        with tempfile.TemporaryDirectory() as t:
            return collect(d.run,d.capture,Path(t),pause=lambda _:None)

    def test_three_resumes_and_no_runtime_claim(self):
        d=FakeDevice()
        r=self.run_collection(d)
        self.assertEqual((d.starts,d.homes),(4,3))
        self.assertEqual([x["pid"] for x in r["stages"]],["99"]*4)
        self.assertTrue(r["same_pid_three_resumes"])
        self.assertEqual(len(r["background_focus"]),3)
        self.assertTrue(all(not x["foreground"] for x in r["background_focus"]))
        self.assertTrue(all(x["focus_before"]["foreground"] and x["focus_after"]["foreground"] for x in r["stages"]))
        self.assertTrue(r["visual_review_required"])
        self.assertFalse(r["runtime_certified"])

    def test_wrong_apk_blocks_before_launch(self):
        d=FakeDevice(); d.sha="0"*64
        with self.assertRaisesRegex(ValueError,"not the pinned"):
            self.run_collection(d)
        self.assertEqual(d.starts,0)

    def test_4k_blocks(self):
        d=FakeDevice(); d.page="4096"
        with self.assertRaisesRegex(ValueError,"16KiB"):
            self.run_collection(d)
        self.assertEqual(d.starts,0)

    def test_production_and_secondary_users_block_before_launch(self):
        for attr in ("production","secondary"):
            d=FakeDevice();setattr(d,attr,True)
            with self.assertRaises(ValueError):self.run_collection(d)
            self.assertEqual(d.starts,0)
    def test_api36_required(self):
        d=FakeDevice();d.sdk="35"
        with self.assertRaisesRegex(ValueError,"API36"):self.run_collection(d)
        self.assertEqual(d.starts,0)
    def test_read_only_preflight_absent_package(self):
        d=FakeDevice()
        with self.assertRaises(ValueError):isolated(d.run)
        d.registered=False
        r=isolated(d.run)
        self.assertFalse(r["lab_registered"]);self.assertEqual(d.starts,0)
    def test_emulator_or_incomplete_or_changing_users_block(self):
        for name,value in (("emulator","1"),("bad_inventory",True),("changing_users",True)):
            d=FakeDevice();setattr(d,name,value)
            with self.subTest(name=name),self.assertRaises(ValueError):self.run_collection(d)
            self.assertEqual(d.starts,0)
    def test_ambiguous_display_or_foreign_user_blocks(self):
        for name in ("ambiguous_focus","foreign_user"):
            d=FakeDevice();d.process="99";d.foreground=True;setattr(d,name,True)
            with self.subTest(name=name),self.assertRaisesRegex(ValueError,"did not settle"):
                wait_state(d.run,True,"99",pause=lambda _:None,attempts=2,component=d.component)
    def test_real_api36_paired_resumed_records(self):
        d=FakeDevice();d.process="99";d.foreground=True
        d.component=PACKAGE+"/com.godot.game.GodotApp"
        # Format from the actual API36 x86 pending-order artifact16718230067;
        # package ID replaced by the exact isolated release ID.
        def run(*args):
            if args==("shell","dumpsys","activity","activities"):
                return ("  topResumedActivity=ActivityRecord{225405037 u0 "+d.component+" t8}\n"
                        "  ResumedActivity: ActivityRecord{225405037 u0 "+d.component+" t8}")
            if args==("shell","dumpsys","window","displays"):
                return "  mCurrentFocus=Window{284aad9 u0 "+d.component+"}"
            return d.run(*args)
        self.assertTrue(wait_state(run,True,"99",pause=lambda _:None,attempts=1,component=d.component)["foreground"])
        for flag in ("resume_conflict","resume_duplicate"):
            e=FakeDevice();e.process="99";e.foreground=True;setattr(e,flag,True)
            with self.subTest(flag=flag),self.assertRaisesRegex(ValueError,"did not settle"):
                wait_state(e.run,True,"99",pause=lambda _:None,attempts=1,component=e.component)
    def test_capture_rechecks_focus_before_home(self):
        d=FakeDevice()
        def capture():
            d.foreign_focus=True
            return d.png
        with tempfile.TemporaryDirectory() as tmp:
            with self.assertRaisesRegex(ValueError,"Foreground changed during capture"):
                collect(d.run,capture,Path(tmp),pause=lambda _:None)
        self.assertEqual(d.homes,0)
    def test_existing_process_blocks(self):
        d=FakeDevice(); d.process="99"
        with self.assertRaisesRegex(ValueError,"already running"):
            self.run_collection(d)
        self.assertEqual(d.starts,0)

    def test_replaced_process_blocks(self):
        d=FakeDevice(); d.fail_resume=True
        with self.assertRaisesRegex(ValueError,"process changed"):
            self.run_collection(d)

    def test_fatal_logs_do_not_pass(self):
        d=FakeDevice(); d.fatal=True
        self.assertFalse(self.run_collection(d)["no_fatal_patterns_observed"])

    def test_missing_foreground_evidence_blocks(self):
        d=FakeDevice(); d.process="99"
        with self.assertRaisesRegex(ValueError,"did not settle"):
            wait_state(d.run,True,"99",pause=lambda _:None,attempts=2)

    def test_foreign_window_focus_blocks(self):
        d=FakeDevice(); d.process="99"; d.foreground=True; d.foreign_focus=True
        with self.assertRaisesRegex(ValueError,"did not settle"):
            wait_state(d.run,True,"99",pause=lambda _:None,attempts=2)

    def test_png_crc_and_end(self):
        self.assertEqual(png_dimensions(tiny_png()),(1,1))
        b=bytearray(tiny_png()); b[20]^=1
        for invalid in (bytes(b),tiny_png()[:-1],tiny_png()+b"x",b"\x89PNG\r\n\x1a\n"+bytes(32)):
            with self.subTest(length=len(invalid)), self.assertRaises(ValueError):
                png_dimensions(invalid)

    def test_unexpected_split_apk_blocks(self):
        d=FakeDevice()
        def run(*args):
            if args[:3]==("shell","pm","path"): return "package:"+d.path+"\npackage:/data/app/split.apk"
            return d.run(*args)
        with self.assertRaisesRegex(ValueError,"one installed"):
            installed_identity(run,"0")

if __name__=="__main__":
    unittest.main(verbosity=2)
