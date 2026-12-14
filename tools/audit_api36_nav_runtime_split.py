"""Exact API36 runtime: preserve actual gesture success AND visual clipping failure."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

RUNTIME_SHA='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
OLD_SHA='15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42'
HEAD='a39d334f05751d4851506e8470b582a8e8795e47'
APK='e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7'
REF='a56c4180388b739c6bec6ad6b128095cc390fcfe3da37e0e173df6c55b4e67f6'
PREFIX='pending_orders/android/'
PID='3909'
WINDOW='Window{18027c3 u0 com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp}'
STATES={'baseline':'1a3e3a6b2a5bf09da052755575eab69977de9ee4b44ad766194a02e390caf471',
        'after_a':'ed18a37a534b4ff9361436a57b188097b4ee0d250f5e2e1b4f299537a8f63b04',
        'after_b':'6d37ff4fa5efb9ec71f62a171636672a34a8af9cb1cec9d7c04f57be25245091'}
FRAMES={'end_initial':'e25a85e1e55213e848a494a088742a68463817db1db922bce3325b0b8890853e',
        'cancel_a':'e880a4eaec69ee3aa7fd2405e74c8df5df10dad5b4bfe0a4ebef5a357da6bfd4'}


def require(ok,msg):
    if not ok: raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def archive(path,pin,count):
    require(sha(Path(path).read_bytes())==pin,'Archive SHA mismatch')
    z=zipfile.ZipFile(path)
    require(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,'Archive inventory/CRC mismatch')
    return z


def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=='PNG' and im.size==(2280,1080),'PNG geometry mismatch')
        return im.convert('RGB')


def gold(p):
    r,g,b=p
    return r>=220 and 140<=g<=235 and b<=150 and r-g>=10 and g-b>=60


def clipping(old,new,box,expected):
    top=(box[0],box[1],box[2],1014)
    bottom=(box[0],1014,box[2],box[3])
    require(ImageChops.difference(old.crop(top),new.crop(top)).getbbox() is None,'Visible control geometry changed')
    old_count=sum(gold(p) for p in old.crop(bottom).getdata())
    new_count=sum(gold(p) for p in new.crop(bottom).getdata())
    require(old_count==expected and new_count==0,'Clipped pixel count mismatch')
    return {'crop':list(box),'original_gold_pixels_under_bar':old_count,
            'candidate_gold_pixels_under_bar':new_count,'visible_region_identical':True,'clipped':True}


def audit(runtime,old):
    with archive(runtime,RUNTIME_SHA,277) as z,archive(old,OLD_SHA,111) as prev:
        read=lambda name:z.read(PREFIX+name)
        load=lambda name:json.loads(read(name))
        require(all(z.read('pending_orders/'+n).decode().strip()==HEAD for n in ('source_commit.txt','harness_commit.txt')),'Commit mismatch')
        r=load('pending-order-receipt.json')
        require(r['schema']==7 and r['status']=='PASS' and r['physical_phone'] is False and r['manual_slot_absent'] is True and r['original_pid']==PID and r['cold_pid']=='5785','Runtime identity mismatch')
        require(r['apk_sha256']==APK and r['reference_sha256']==REF and r['states']==STATES and r['taps']==13 and r['back_events']==r['edge_callback_count']==1 and r['cancel_method']=='SYSTEM_EDGE_SWIPE','Runtime contract mismatch')
        require(len(r['checkpoints'])==15 and all(sha(read(n+'.json'))==v and v in STATES.values() for n,v in r['checkpoints'].items()),'Checkpoint mismatch')
        require(all(sha(read(n+'.json'))==v for n,v in STATES.items()),'State hash mismatch')
        require(len(r['focus'])==115 and all(sha(read(n))==v for n,v in r['focus'].items()),'Focus hash mismatch')
        files=[n for n in z.namelist() if n.endswith('.png')]
        require(len(files)==70,'PNG inventory mismatch')
        for n in files:image(z.read(n))
        replay=json.loads(z.read('pending_orders/archive-replay.json'))
        bars=json.loads(z.read('pending_orders/nav-visible-replay.json'))
        require(replay['status']=='PASS' and replay['focus_samples']==115 and replay['checkpoints']==15 and len(replay['frames'])==12 and replay['edge_callback_count']==1 and replay['predictive_progress_certified'] is False,'Replay scope mismatch')
        require(bars['verified_phases']==42 and bars['full_ui_safe_area_certified'] is False and len(bars['actions'])==14,'Bar replay scope mismatch')
        for name,phases in bars['actions'].items():
            action=load(name+'-tap.json')
            for phase,row in phases.items():
                fn=f'focus-tap-{name}-{phase}.json'
                require(sha(read(fn))==row['sha256']==r['focus'][fn],'Bar focus digest mismatch')
                f=load(fn)
                require(f['pid']==action['pid'],'Bar PID mismatch')
                require(row['bars']['navigationBars']=={'visible':True,'rect':[0,1014,2280,1080],'side':'BOTTOM'},'Navigation geometry mismatch')
                require(row['bars']['statusBars']=={'visible':False,'rect':[0,0,2280,66],'side':'TOP'},'Status geometry mismatch')
        act=load('cancel_a-tap.json')
        require(act['pid']==PID and act['method']=='SYSTEM_EDGE_SWIPE' and act['swipe']==[2240,540,1940,540,450] and act['physical'] is None,'Gesture identity mismatch')
        for phase in ('before','after'):
            require(sha(read('edge-'+phase+'-log.txt'))==act['edge_dispatch'][phase+'_log_sha256'],'Callback log hash mismatch')
            require(sha(read('cancel_a-'+phase+'.png'))==act['captures'][phase],'Callback frame hash mismatch')
        require(b'TARVOKA_BACK_BRIDGE' not in read('edge-before-log.txt'),'Callback before swipe')
        committed=[l for l in read('edge-after-log.txt').decode().splitlines() if 'TARVOKA_BACK_BRIDGE' in l]
        require(committed==['I/TARVOKA_BACK_BRIDGE( 3909): committed'],'Callback identity mismatch')
        log=read('final-logcat.txt').decode().splitlines()
        starts=[l for l in log if 'startBackNavigation currentTask=' in l and 'currentFocus='+WINDOW in l]
        require(len(starts)==1 and 'mPriority=0, mIsAnimationCallback=true' in starts[0],'System dispatch mismatch')
        require(sum('TARVOKA_BACK_BRIDGE' in l for l in log)==1,'Extra callback')
        require(all(sha(read(n))==v for n,v in r['terminal_evidence'].items()),'Terminal evidence mismatch')
        changed=ImageChops.difference(image(read('cancel_a-before.png')),image(read('cancel_a-after.png'))).getbbox()
        require(changed==(297,105,2259,1014),'Cancel visual change mismatch')
        clips={}
        for name,digest in FRAMES.items():
            n=name+'-before.png'
            raw=read(n)
            require(sha(raw)==digest==load(name+'-tap.json')['captures']['before'],'Visual provenance mismatch')
            oldraw=prev.read(PREFIX+n)
            require(sha(oldraw)==json.loads(prev.read(PREFIX+name+'-tap.json'))['captures']['before'],'Old visual provenance mismatch')
            a,b=image(oldraw),image(raw)
            require(ImageChops.difference(a.crop((0,0,2280,1014)),b.crop((0,0,2280,1014))).getbbox() is None,'Unexpected reflow in visible region')
            clips[name]={'old_sha256':sha(oldraw),'new_sha256':digest,'identical_above_bar':True,
                         'end_turn':clipping(a,b,(1950,946,2262,1061),964)}
            if name=='cancel_a':
                clips[name]['unit_card']=clipping(a,b,(10,900,520,1060),1084)
        # The home screen is also clipped. Bind both accepted frames to
        # their trace receipts, then compare the exact shared visible area.
        homes=[]
        for archive_zip,expected_pid,digest in ((prev,'4135','9e55b3ac5606128eadf61c6186a0d6a3403bc57deb845f758b119c4e6e74130a'),
                (z,PID,'6850a8a95b251a75fd0790362629f4f16cf324c8c5b01d139592846e14f3dae8')):
            raw=archive_zip.read(PREFIX+'launch.png')
            trace=json.loads(archive_zip.read(PREFIX+'launch-trace.json'))
            last=trace[-1]
            require(sha(raw)==digest==last['capture_sha256'] and last['pid']==expected_pid and last['status']=='READY','Home trace mismatch')
            require(archive_zip.read(PREFIX+last['file'])==raw,'Home accepted frame differs')
            homes.append(image(raw))
        a,b=homes
        require(ImageChops.difference(a.crop((0,0,2280,1014)),b.crop((0,0,2280,1014))).getbbox() is None,'Home visible region changed')
        old_nonblack=sum(p!=(0,0,0) for p in a.crop((0,1014,2280,1080)).getdata())
        new_nonblack=sum(p!=(0,0,0) for p in b.crop((0,1014,2280,1080)).getdata())
        require((old_nonblack,new_nonblack)==(150480,2948),'Home lower band mismatch')
        home={'identical_above_bar':True,'original_nonblack_pixels_under_bar':old_nonblack,
              'candidate_nonblack_pixels_under_bar':new_nonblack,'clipped':True,
              'scope':'accepted_home_frames_only'}
        return {'schema':1,'scope':'exact_api36_game_runtime_and_visual_failure',
                'runtime_sha256':RUNTIME_SHA,'apk_sha256':APK,'source_commit':HEAD,
                'original_pid':PID,'cold_pid':'5785','accepted_frames':12,'png_verified':len(files),
                'focus_verified':115,'bar_phases_verified':42,'checkpoints_verified':15,
                'system_dispatches':1,'committed_callbacks':1,'cancel_rgb_bbox':list(changed),
                'states':STATES,'clipping':clips,'home_clipping':home,'gesture_cancel_runtime_pass':True,
                'visual_safe_area_pass':False,'predictive_progress_certified':False,
                'full_ui_certified':False,'hardware_certified':False,'production_approved':False}


if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit('Usage: audit_api36_nav_runtime_split.py RUNTIME.zip ORIGINAL_RIGHT.zip')
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
