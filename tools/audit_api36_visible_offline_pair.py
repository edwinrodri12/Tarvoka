"""Compare the same successful visible-navigation APK with and without network isolation."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image,ImageChops

P='pending_orders/android/'
NORMAL='57a0292c86144be83084947ac10dd4c6f0ba156827f9691731110c2b46065053'
OFFLINE='362004c824cd776cce71769793f5a006df3c7b92e6ed252100a28450a4d7de32'
APK='e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7'
HEAD='a39d334f05751d4851506e8470b582a8e8795e47'
OFFLINE_HEAD='37eb553c551f90833af67030395db19f4b005631'
STAGES=('before-install','after-install-startup','before-launch-initial','after-launch-initial','frame-launch','before-tap-home','after-tap-home','frame-battle-initial','before-tap-end_initial','after-tap-end_initial','frame-battle-baseline','checkpoint-baseline-stable','before-tap-select_a','after-tap-select_a','checkpoint-selected-a','before-tap-preview_a','after-tap-preview_a','frame-battle-preview-a','checkpoint-preview-a','before-tap-cancel_a','after-tap-cancel_a','checkpoint-cancel-a','before-tap-restage_a','after-tap-restage_a','frame-battle-restaged-a','checkpoint-restaged-a','before-background','after-background','before-launch-resume','after-launch-resume','frame-battle-resumed-pending','checkpoint-resumed-a','before-tap-confirm_a','after-tap-confirm_a','frame-battle-committed-a','checkpoint-committed-a','before-tap-select_b','after-tap-select_b','checkpoint-selected-b','before-tap-preview_b','after-tap-preview_b','frame-battle-preview-b','checkpoint-preview-b','before-force-stop','after-force-stop','checkpoint-stopped-pending-b','before-launch-cold','after-launch-cold','frame-cold-home','checkpoint-cold-home-stable','before-tap-home_cold','after-tap-home_cold','frame-battle-cold','before-tap-unselected_b_dest','after-tap-unselected_b_dest','checkpoint-cold-unselected-destination','before-tap-select_b_cold','after-tap-select_b_cold','checkpoint-cold-selected-b','before-tap-restage_b','after-tap-restage_b','frame-battle-restaged-b','checkpoint-cold-restaged-b','before-tap-confirm_b','after-tap-confirm_b','frame-battle-committed-b','checkpoint-committed-b','final')


def need(ok,msg):
    if not ok:raise ValueError(msg)


def sha(raw):return hashlib.sha256(raw).hexdigest()


def archive(path,pin,count):
    raw=Path(path).read_bytes();need(sha(raw)==pin,'Archive SHA mismatch')
    z=zipfile.ZipFile(io.BytesIO(raw));need(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,'Archive CRC/inventory mismatch');return z


def network(raw):
    d=json.loads(raw);need(set(d)=={'airplane','wifi','connectivity'} and d['airplane']=='enabled' and d['wifi']=='0','Network settings not isolated')
    c=d['connectivity'];need(re.findall(r'(?m)^Active default network: (.*)$',c)==['none'],'Active or ambiguous default network')
    m=re.findall(r'(?ms)^Current Networks:\n(.*?)^Status for known UIDs:',c)
    need(len(m)==1 and not m[0].strip(),'Current network inventory not empty')


def image(data):
    with Image.open(io.BytesIO(data)) as im:
        need(im.format=='PNG' and im.size==(2280,1080),'Invalid screenshot');return im.convert('RGB')


def inspect(z,offline):
    read=lambda n:z.read(P+n);load=lambda n:json.loads(read(n))
    r=load('pending-order-receipt.json');a=json.loads(z.read('pending_orders/archive-replay.json'));v=json.loads(z.read('pending_orders/nav-visible-replay.json'))
    need(z.read('pending_orders/source_commit.txt').decode().strip()==HEAD and z.read('pending_orders/harness_commit.txt').decode().strip()==(OFFLINE_HEAD if offline else HEAD),'Source/harness mismatch')
    need(r['apk_sha256']==a['apk_sha256']==v['apk_sha256']==APK and r['schema']==7 and r['status']==a['status']=='PASS' and r['physical_phone'] is False and r['manual_slot_absent'] is True,'Runtime identity mismatch')
    need(r['taps']==a['taps']==13 and r['back_events']==a['back_events']==r['edge_callback_count']==a['edge_callback_count']==1 and r['cancel_method']=='SYSTEM_EDGE_SWIPE','Action mismatch')
    need(len(r['focus'])==a['focus_samples']==115 and v['verified_phases']==42 and len(r['checkpoints'])==a['checkpoints']==15 and len(a['frames'])==12,'Runtime evidence count mismatch')
    for n,h in r['focus'].items():need(sha(read(n))==h,'Focus digest mismatch')
    for n,h in r['checkpoints'].items():need(sha(read(n+'.json'))==h,'Save checkpoint mismatch')
    for n,h in r['states'].items():need(sha(read(n+'.json'))==h==a['states'][n],'State mismatch')
    for n,h in r['terminal_evidence'].items():need(sha(read(n))==h,'Terminal evidence mismatch')
    for n,f in a['frames'].items():need(sha(read(n+'.png'))==f['sha256'],'Accepted frame mismatch')
    pid=r['original_pid'];cold=r['cold_pid'];need(pid!=cold and pid==a['original_pid'] and cold==a['cold_pid'],'PID mismatch')
    act=load('cancel_a-tap.json');need(act['pid']==pid and act['method']=='SYSTEM_EDGE_SWIPE' and act['swipe']==[2240,540,1940,540,450] and act['physical'] is None,'Gesture mismatch')
    before,after=read('edge-before-log.txt'),read('edge-after-log.txt');need(sha(before)==act['edge_dispatch']['before_log_sha256'] and sha(after)==act['edge_dispatch']['after_log_sha256'],'Callback log mismatch')
    expected=f'I/TARVOKA_BACK_BRIDGE({int(pid):5d}): committed';need(b'TARVOKA_BACK_BRIDGE' not in before and [l for l in after.decode().splitlines() if 'TARVOKA_BACK_BRIDGE' in l]==[expected],'Callback count/PID mismatch')
    f=load('focus-tap-cancel_a-dispatch.json');w=re.findall(r'(?m)^\s*mCurrentFocus=(Window\{[^}]+\})$',f['windows']);need(len(w)==1 and 'playableqa/com.godot.game.GodotApp' in w[0],'Gesture window mismatch')
    lines=read('final-logcat.txt').decode().splitlines();dispatch=[i for i,l in enumerate(lines) if 'startBackNavigation currentTask=' in l and 'currentFocus='+w[0] in l];commits=[i for i,l in enumerate(lines) if l==expected]
    need(len(dispatch)==len(commits)==1 and dispatch[0]<commits[0] and 'mPriority=0, mIsAnimationCallback=true' in lines[dispatch[0]],'System delivery chronology mismatch')
    need(read('battle-restaged-a.png')==read('battle-resumed-pending.png'),'Hot resume changed frame')
    if offline:
        snapshots=r['offline_network']['snapshots'];need(tuple(snapshots)==STAGES and len(STAGES)==68 and r['offline_network']['mode']=='offline','Network snapshot order mismatch')
        files={n[len(P+'offline-network/'): -5] for n in z.namelist() if n.startswith(P+'offline-network/') and n.endswith('.json') and not re.fullmatch(r'preflight-reject-\d{2}\.json',n.rsplit('/',1)[-1])}
        need(files==set(STAGES),'Network snapshot inventory mismatch')
        for stage,h in snapshots.items():
            raw=read('offline-network/'+stage+'.json');need(sha(raw)==h,'Network digest mismatch');network(raw)
        need(json.loads(z.read('pending_orders/offline-replay.json'))==dict(mode='offline',snapshots=68,continuous_network_attestation=False),'Network replay mismatch')
    else:need('offline_network' not in r,'Normal run unexpectedly isolated')
    return r,a,dict(original_pid=pid,cold_pid=cold,system_dispatches=1,committed_callbacks=1,hot_resume_frame_identical=True)


def audit(normal,offline):
    with archive(normal,NORMAL,277) as x,archive(offline,OFFLINE,346) as y:
        r,a,left=inspect(x,False);s,b,right=inspect(y,True)
        need(r['reference_sha256']==s['reference_sha256'] and r['states']==s['states'] and r['checkpoints']==s['checkpoints'],'Cross-trial save delta')
        need(set(a['frames'])==set(b['frames']),'Cross-trial frame roster mismatch')
        frames={}
        for n in a['frames']:
            p,q=x.read(P+n+'.png'),y.read(P+n+'.png');diff=ImageChops.difference(image(p),image(q));box=diff.getbbox()
            frames[n]={'png_bytes_identical':p==q,'rgb_difference_bbox':box}
        need([n for n,v in frames.items() if v['png_bytes_identical']]==['launch','cold-home','battle-committed-b'],'Unexpected exact frame matches')
        return dict(schema=1,scope='same APK two real emulator trials, sampled isolation only',apk_sha256=APK,normal=left,offline=right,offline_network_boundaries=68,continuous_network_attestation=False,save_checkpoints_identical=15,accepted_frames_compared=12,byte_identical_frames=3,frames=frames,gesture_runtime_pass_both=True,network_causality_proven=False,visual_safe_area_certified=False,hardware_certified=False,production_approved=False)


if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit('Usage: audit_api36_visible_offline_pair.py NORMAL.zip OFFLINE.zip')
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
