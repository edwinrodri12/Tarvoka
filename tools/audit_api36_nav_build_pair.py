"""Exact archived baseline/candidate APK and build receipts; not runtime approval."""
import hashlib
import io
import json
import re
import struct
import sys
import zipfile
from pathlib import Path

OLD='de497a6266027be60e29aaee766c40cb16189fda'
NEW='a39d334f05751d4851506e8470b582a8e8795e47'
APK='TARVOKA-playable-emulator-qa.apk'
ARCHIVES=(('bb9a37733197ce8b7a228c13d66d9bfc7aac3227fa76beab80dbe2ea2a02f0bf',8),
          ('a6cead51c1bb781de4283c8681b20e98056203fae2e6cff17de03b222de20172',8),
          ('a4a5f4b60493bc76b48c850350106cd9d31b330e7348a597292d4a5072254433',19),
          ('1c5f42b58b55d85941d390d1d5b443a1d19f021f51799cd77b7a935ebcad2fe5',21))
APK_HASHES=('d8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de',
            'e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7')
QA_PATHS={'tools/qa/android_pending_back_action.py','tools/qa/android_pending_order_trial.py',
          'tools/qa/audit_android_pending_order.py','tools/qa/test_android_pending_back_action.py'}
DELTA=QA_PATHS|{'.github/workflows/api36-game-nav-visible.yml','tools/prepare_android_api36_x86.py',
                'tools/test_api36_legacy_back.py','tools/qa/android_nav_visible_guard.py'}
NATIVE={'lib/x86_64/libc++_shared.so':'22b0fa946465327af7ad84a32787595d03d2667b53f2304ec72f0a80b34fc393',
        'lib/x86_64/libgodot_android.so':'e22959e2b4ef7b4cb8a1da646a6586020ba64fe87ee20b5304128fd0e956e80d'}
FOCUS=b'''
    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && Build.VERSION.SDK_INT >= 36) {
            getWindow().getDecorView().post(new Runnable() {
                @Override public void run() {
                    if (!hasWindowFocus() || isFinishing() || isDestroyed()) return;
                    android.view.WindowInsetsController controller = getWindow().getInsetsController();
                    if (controller == null) return;
                    controller.setSystemBarsBehavior(android.view.WindowInsetsController.BEHAVIOR_DEFAULT);
                    controller.hide(android.view.WindowInsets.Type.statusBars());
                    controller.show(android.view.WindowInsets.Type.navigationBars());
                    Log.i("TARVOKA_NAV_VISIBLE_LAB", "requested status-hidden navigation-visible");
                }
            });
        }
    }
'''


def require(ok,message):
    if not ok: raise ValueError(message)


def sha(data): return hashlib.sha256(data).hexdigest()


def archive(path,pin):
    require(sha(Path(path).read_bytes())==pin[0],'Archive SHA mismatch')
    z=zipfile.ZipFile(path)
    require(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,'Archive inventory/CRC mismatch')
    return z


def args(raw):
    require(len(raw)>=4,'Truncated command line')
    count=struct.unpack_from('<I',raw)[0];offset=4;values=[]
    require(count<=32,'Unexpected argument count')
    for _ in range(count):
        require(offset+4<=len(raw),'Truncated argument length')
        size=struct.unpack_from('<I',raw,offset)[0];offset+=4
        require(0<size<=1024 and offset+size<=len(raw),'Truncated argument')
        values.append(raw[offset:offset+size].decode('utf-8'));offset+=size
    require(offset==len(raw) and len(values)==len(set(values)),'Trailing or duplicate arguments')
    return values


def sources(raw):
    lines=raw.decode().splitlines()
    result={}
    for row in lines:
        m=re.fullmatch(r'([0-9a-f]{64})  ([A-Za-z0-9_./-]+)',row)
        require(m and m[2] not in result,'Malformed or duplicate source digest')
        result[m[2]]=m[1]
    require(len(result)==103,'Source inventory changed')
    return result


def audit(paths):
    require(len(paths)==4,'Four archives required')
    a,b,x,y=[archive(path,pin) for path,pin in zip(paths,ARCHIVES)]
    try:
        for game,build,head,apkhash in ((a,x,OLD,APK_HASHES[0]),(b,y,NEW,APK_HASHES[1])):
            require(game.read('source_commit.txt').decode().strip()==build.read('source_commit.txt').decode().strip()==head,'Source commit mismatch')
            require(sha(game.read(APK))==apkhash and game.read('apk.sha256').decode().split()[0]==build.read('apk.sha256').decode().split()[0]==apkhash,'APK digest mismatch')
            require(game.read('main-source.sha256')==build.read('main-source.sha256'),'Source manifest mismatch')
            require(build.read('api36-signature.txt').decode().startswith('Verifies\n'),'Missing archived signature verification')
        require(y.read('nav-original-commit.txt').decode().strip()==OLD and set(y.read('nav-source-delta.txt').decode().splitlines())==DELTA,'Unexpected recorded source delta')
        sa,sb=map(sources,(a.read('main-source.sha256'),b.read('main-source.sha256')))
        require(set(sa)==set(sb) and {k for k in sa if sa[k]!=sb[k]}==QA_PATHS,'Declared source delta mismatch')
        refs={}
        for name in ('battle-reference','pending-reference'):
            raw=a.read(name+'.json');digest=sha(raw)
            require(raw==b.read(name+'.json') and a.read(name+'.sha256').decode().split()[0]==b.read(name+'.sha256').decode().split()[0]==digest,'Reference changed')
            refs[name]=digest
        for name in ('api36-manifest.txt','api36-config.gradle','badging.txt'):
            require(x.read(name)==y.read(name),'Build receipt changed: '+name)
        old_java=x.read('api36-back-bridge.java');new_java=y.read('api36-back-bridge.java')
        require(old_java.rstrip().endswith(b'}') and new_java==old_java.rstrip()[:-1]+FOCUS+b'}\n','Unexpected Java delta')
        require(new_java.count(b'GodotApp.super.onBackPressed();')==1,'Back bridge changed')
        require(y.read('api36-export-presets.cfg')==x.read('api36-export-presets.cfg').rstrip()+b'\nscreen/immersive_mode=false\n','Unexpected export preset delta')
        prep=json.loads(y.read('api36-preparation.json'))
        require(prep['native']==NATIVE and prep['activity_patched_sha256']==sha(new_java) and prep['navigation_visibility_experiment']=='api36_status_hidden_navigation_visible' and prep['production_approved'] is False,'Preparation receipt mismatch')
        with zipfile.ZipFile(io.BytesIO(a.read(APK))) as p,zipfile.ZipFile(io.BytesIO(b.read(APK))) as q:
            require(p.testzip() is None and q.testzip() is None,'APK CRC mismatch')
            pa={k:sha(p.read(k)) for k in p.namelist()};pb={k:sha(q.read(k)) for k in q.namelist()}
            require(len(pa)==len(pb)==len(p.namelist())==len(q.namelist())==1445 and set(pa)==set(pb),'APK inventory changed')
            require({k:pa[k] for k in pa if k.startswith('lib/')}==NATIVE and {k:pb[k] for k in pb if k.startswith('lib/')}==NATIVE,'Native payload changed')
            changed={k for k in pa if pa[k]!=pb[k]}
            external=sorted(k for k in changed if not k.startswith('assets/'))
            require(len(changed)==594 and external==['META-INF/ANDROIDD.RSA','META-INF/ANDROIDD.SF','META-INF/MANIFEST.MF','classes3.dex'],'Unexpected APK delta')
            core=['classes.dex','classes2.dex','AndroidManifest.xml','resources.arsc','assets/scripts/ui/Main.gdc']
            require(all(pa[k]==pb[k] for k in core),'Core payload changed')
            old_args,new_args=args(p.read('assets/_cl_')),args(q.read('assets/_cl_'))
            require(old_args==['--xr_mode_regular','--use_immersive'] and new_args==['--xr_mode_regular'],'Unexpected packaged arguments')
            return {'scope':'exact_archived_build_pair_only','source_commits':[OLD,NEW],'apk_sha256':list(APK_HASHES),'reference_sha256':refs,
                    'declared_sources':len(sa),'declared_changed_paths':sorted(QA_PATHS),'recorded_checkout_delta':sorted(DELTA),
                    'apk_entries_each':len(pa),'apk_changed_entries':len(changed),'recompiled_assets_changed':len(changed)-len(external),'external_changes':external,
                    'native_identical':NATIVE,'core_identical':{k:pa[k] for k in core},'packaged_arguments':[old_args,new_args],
                    'manifest_gradle_badging_receipts_equal':True,'java_focus_only_delta':True,'archived_signature_verification_present':True,
                    'all_game_asset_bytes_identical':False,'runtime_certified':False,'hardware_certified':False,'production_approved':False}
    finally:
        for z in (a,b,x,y):z.close()


if __name__=='__main__':
    print(json.dumps(audit(sys.argv[1:]),indent=2))
