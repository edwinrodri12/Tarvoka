#!/usr/bin/env python3
"""Extend the previous source gate for the newer mobile viewport/Activity bridge.

This is a proposed convergence target, not a release certification. Keep the
older gate unchanged, and review any subsequent source revision before repinning.
"""
import argparse
from copy import deepcopy
import json
from pathlib import Path
import tempfile
from check_combined_source_parity import PINS, git, inspect, require

OLD_MAPPER='4702e09e34196ccd0295d6300bc0a3fccc3cccbf'
NEW_MAPPER='89a5140fd4cb08b321ed1fc86730d7a55685cb06'
MAPPER='scripts/ui/MobileSafeRect.gd'
BRIDGE={
    'scripts/ui/Main.gd':'f6b22d4b73418415de45e706064aafef6106086c',
    'scripts/ui/ImmersiveBattleHud.gd':'26c179584eef8ca1e6016d435c41cf71647031ad',
    'tools/android/TarvokaSafeInsets.java':'2b3d2dc52af9574c306c51e9a84e090f2f72a1fb',
    'tools/install_android_safe_insets_lab.py':'3861b68342f5d6b526da38550a7804724c86fd0b',
    'tests/test_mobile_safe_viewport_rebase.gd':'9e6b8d557d3185abe2c09c1d1858add7403c2241',
}
AUDIO_WIRING={
    'scenes/Main.tscn':'e42e5f973fafee0e0e18211d5bdca74170532ee0',
    'scripts/ui/TouchBoard.gd':'1cbfd492fa68a612dae991dbb7caea450f3d7945',
    'project.godot':'2c953e7d450583cd0b57ca9ba5a76ef5895a3764',
}


def proposed_pins():
    pins=deepcopy(PINS)
    require(pins['safe@571731d9'].pop(MAPPER)==OLD_MAPPER,'Unexpected historical mapper pin')
    pins['mobile_bridge@c0c0811c']={MAPPER:NEW_MAPPER,**BRIDGE}
    pins['audio_wiring@b30e03c0']=dict(AUDIO_WIRING)
    flat=[path for group in pins.values() for path in group]
    require(len(flat)==len(set(flat))==31,'Unexpected pin inventory')
    return pins


def candidate_report(repo,commit):
    report=inspect(repo,commit,proposed_pins())
    report['source_plan']='proposed viewport-rebase and Activity bridge with unified audio'
    report['mapper_transition']={'old':OLD_MAPPER,'proposed':NEW_MAPPER,'source_commit':'c0c0811cc5f4b7cab3e60a9affaf8a56aac35f51'}
    report['additional_validation_required']=['viewport rebase native regression','actual API36 combined APK','ARM64 release packaging and physical device','audio Settings safe-area composition','imported corrected atlas','owner-reviewed WebGL conflicts']
    report['production_approved']=False
    return report


def self_test():
    pins=proposed_pins()
    require(PINS['safe@571731d9'][MAPPER]==OLD_MAPPER,'Historical plan mutated')
    require(pins['mobile_bridge@c0c0811c'][MAPPER]==NEW_MAPPER,'New mapper missing')
    require(len(AUDIO_WIRING)==3 and len(BRIDGE)==5,'Boundary roster')
    with tempfile.TemporaryDirectory() as tmp:
        repo=Path(tmp)
        git(repo,'init','-q');git(repo,'config','user.email','qa@example.invalid');git(repo,'config','user.name','QA')
        fixture={}
        for group,entries in pins.items():
            fixture[group]={}
            for path in entries:
                target=repo/path;target.parent.mkdir(parents=True,exist_ok=True)
                target.write_text(path+'\n')
                fixture[group][path]=git(repo,'hash-object',path).decode().strip()
        git(repo,'add','.');git(repo,'commit','-qm','fixture')
        commit=git(repo,'rev-parse','HEAD').decode().strip()
        require(inspect(repo,commit,fixture)['status']=='PASS','Complete 31-path fixture rejected')
        for path in (MAPPER,'scripts/ui/Main.gd','tools/android/TarvokaSafeInsets.java','scenes/Main.tscn','scripts/ui/TouchBoard.gd','project.godot'):
            git(repo,'checkout','-q','--detach',commit)
            (repo/path).write_text('incorrect older or detached integration\n')
            git(repo,'add',path);git(repo,'commit','-qm','mutated')
            bad=git(repo,'rev-parse','HEAD').decode().strip()
            result=inspect(repo,bad,fixture)
            require(result['status']=='FAIL' and any(row['path']==path for g in result['groups'].values() for row in g['changed']),'Changed boundary accepted: '+path)
    print('PASS 31 distinct source pins, historical plan intact, six boundary mutations rejected')


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('--repo',type=Path,default=Path('.'));p.add_argument('--commit');p.add_argument('--self-test',action='store_true');args=p.parse_args()
    if args.self_test:
        self_test();return 0
    if not args.commit:
        p.error('--commit required')
    report=candidate_report(args.repo,args.commit)
    print(json.dumps(report,indent=2,sort_keys=True))
    return 0 if report['status']=='PASS' else 1


if __name__=='__main__':
    raise SystemExit(main())
