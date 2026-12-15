#!/usr/bin/env python3
"""Prove the host bridge test rejects actual generated Java regressions.

Only temporary copies of the generator are modified. No Android build.
"""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT/'prepare_android_api36_x86.py'
TEST = ROOT/'qa/test_safe_ui_back_bridge_host.py'
VARIANTS = (
    ('api35_bar_policy', 'if (hasFocus && Build.VERSION.SDK_INT >= 36)',
     'if (hasFocus && Build.VERSION.SDK_INT >= 35)', 'focus policy only API36'),
    ('double_back_dispatch', '\t\t\t\t\tGodotApp.super.onBackPressed();',
     '\t\t\t\t\tfor(int i=0;i<2;i++) GodotApp.super.onBackPressed();',
     'one superclass dispatch per committed Back'),
    ('lost_focus_guard', 'if (!hasWindowFocus() || isFinishing() || isDestroyed()) return;',
     'if (isFinishing() || isDestroyed()) return;', 'inactive focus request emitted focus'),
)


def run():
    original=SOURCE.read_text()
    for name,old,new,expected in VARIANTS:
        with tempfile.TemporaryDirectory(prefix='tarvoka-back-negative-') as directory:
            if original.count(old)!=1:
                raise ValueError('Mutation anchor: '+name)
            (Path(directory)/SOURCE.name).write_text(original.replace(old,new))
            env={**os.environ,'PYTHONPATH':directory+os.pathsep+str(ROOT)}
            result=subprocess.run(['python3',str(TEST)],env=env,text=True,capture_output=True,timeout=60)
            if result.returncode==0 or expected not in result.stderr:
                raise ValueError('Unexpected mutation result '+name+' '+result.stderr)
            print('REJECTED',name,expected)


if __name__=='__main__':
    run()
