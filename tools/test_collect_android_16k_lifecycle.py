import struct
import tempfile
import zlib
import unittest
from pathlib import Path

from collect_android_16k_lifecycle import PACKAGE, CANDIDATE, collect, installed_identity, wait_state, png_dimensions


def tiny_png():
    def chunk(kind, data):
        return struct.pack(">I",len(data))+kind+data+struct.pack(">I",zlib.crc32(kind+data))
    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",1,1,8,2,0,0,0))
            +chunk(b"IDAT",zlib.compress(b"\x00\xff\x00\x00"))+chunk(b"IEND",b""))


class FakeDevice:
    path="/data/app/~~test/com.edwinrodri12.tarvoka-test/base.apk"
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

    def run(self,*args):
        if args==("get-state",): return "device"
        if args==("shell","getconf","PAGE_SIZE"): return self.page
        if args==("shell","uname","-m"): return "aarch64"
        if args==("shell","getprop","ro.product.cpu.abilist"): return "arm64-v8a"
        if args==("shell","getprop","ro.build.version.sdk"): return "35"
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
            return "topResumedActivity=ActivityRecord{"+component+"}"
        if args==("shell","dumpsys","window","displays"):
            component=self.component if self.foreground and not self.foreign_focus else "com.android.launcher/.Launcher"
            return "mCurrentFocus=Window{123 u0 "+component+"}"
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
