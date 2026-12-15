"""Shell routing with stubbed ADB/collector, never a real Android execution."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

import android_3d_measured_protocol as protocol
import admit_3d_api36_runtime as admission


class Driver(unittest.TestCase):
    def test_routes_and_rejects_before_device_probe(self):
        driver=Path(__file__).with_name('run_3d_runtime_calibration.sh').resolve()
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp);bin=root/'bin';bin.mkdir();legacy=root/'legacy';legacy.mkdir()
            trace=root/'trace.txt'
            shim=bin/'python3'
            shim.write_text('#!/bin/sh\nif [ "$1" = "-" ]; then exec "$REAL_PYTHON" "$@"; fi\nprintf "python %s\\n" "$*" >> "$TRACE"\nprintf "{}\\n"\n')
            adb=bin/'adb';adb.write_text('#!/bin/sh\nprintf "adb %s\\n" "$*" >> "$TRACE"\ncase "$*" in get-state) echo device;; "shell getprop sys.boot_completed") echo 1;; *) exit 1;; esac\n')
            shim.chmod(0o755);adb.chmod(0o755)
            def run(i,kind,mode,surface,source,tree):
                d=root/str(i);d.mkdir();trace.write_text('')
                (d/'runtime-input.json').write_text(json.dumps(dict(source_commit=source,source_tree=tree,archive_sha256='a'*64,archive_size=1,build_harness='b'*40)))
                env=dict(os.environ,PATH=str(bin)+':'+os.environ['PATH'],TRACE=str(trace),REAL_PYTHON=sys.executable,TARVOKA_TRIAL=kind,TARVOKA_SURFACE_PROTOCOL=surface)
                r=subprocess.run(['bash',str(driver),mode,str(d),str(legacy)],env=env,capture_output=True,text=True,timeout=10)
                return r,trace.read_text(),d
            for i,(kind,mode) in enumerate((('pending','collect'),('pending','replay'),('active','collect'),('active','replay'))):
                with self.subTest(kind=kind,mode=mode):
                    r,log,d=run(i,kind,mode,protocol.MODE,protocol.SOURCE,protocol.TREE)
                    self.assertEqual(r.returncode,0,r.stderr);self.assertEqual(log.count('--measured-surfaces'),1)
                    self.assertIn('collect_android_3d_active.py' if kind=='active' else ('collect_android_3d_calibration.py' if mode=='collect' else 'audit_3d_runtime_calibration.py'),log)
                    self.assertEqual(log.count('adb '),2 if mode=='collect' else 0)
            r,log,_=run(4,'pending','replay','legacy',admission.SOURCE,admission.TREE)
            self.assertEqual(r.returncode,0,r.stderr);self.assertNotIn('--measured-surfaces',log)
            for i,(surface,source,tree) in enumerate(((protocol.MODE,admission.SOURCE,admission.TREE),('legacy',protocol.SOURCE,protocol.TREE),(protocol.MODE,protocol.SOURCE,'0'*40),('unknown',protocol.SOURCE,protocol.TREE)),5):
                with self.subTest(surface=surface,source=source,tree=tree):
                    r,log,d=run(i,'pending','collect',surface,source,tree)
                    self.assertNotEqual(r.returncode,0);self.assertEqual(log,'');self.assertFalse((d/'device').exists())


if __name__=='__main__':unittest.main()
