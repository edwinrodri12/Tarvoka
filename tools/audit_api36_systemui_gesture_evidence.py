"""Exact counterbalanced native archive: distinguish SystemUI rejection from app delivery."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageChops

PIN = '3a3c7ec01612d51a2d8276a733f458eb81e101d8e32140df0a8b384e90548987'
HEAD = '6c6322f923f9145c5d0f3190a0ba7e22b777a858'
APK = 'ed6d44df59b5263e0a048789f95507066c0f9490916ef8093dea5d02e1601d7e'
MODES = ('normal','status-hidden','immersive','navigation-hidden')
PACKAGE = 'com.tarvoka.qa.edgecontrol'
CALLBACK = ['started edge=1','progress','committed']


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def section(text, start, end):
    require(text.count(start) == 1, 'Missing or ambiguous section: '+start)
    tail = text.split(start,1)[1]
    require(end in tail, 'Unterminated section')
    return tail.split(end,1)[0]


def sysui(text):
    state = section(text,'    SysUiState state:\n','    CRITICAL dump')
    handler = section(text,'    EdgeBackGestureHandler:\n','    BackPanelController:')
    fields = re.findall(r'(?m)^      mSysUiStateFlags=(\d+)$',state)
    disabled = re.findall(r'(?m)^        backGestureDisabled=(true|false)$',state)
    names = re.findall(r'(?m)^        (awake|navbar_hidden\|awake)$',state)
    require(len(fields)==len(disabled)==len(names)==1,'Ambiguous SystemUI state')
    for key,value in {'mIsEnabled':'true','mIsAttached':'true','mIsBackGestureAllowed':'true','mIsGestureHandlingEnabled':'true','mIsNavBarShownTransiently':'false','mGestureBlockingActivityRunning':'false','mDisabledForQuickstep':'false','mExcludeRegion':'SkRegion()','mEdgeWidthRight':'82','mRightInset':'0'}.items():
        require(re.findall(r'(?m)^      '+key+r'=(.*)$',handler)==[value], 'Unexpected handler field: '+key)
    records = re.findall(r'Gesture \[(\d+) \[[^\]]+\],([^\n]+)\]',handler)
    require(len(records)==len({t for t,_ in records}), 'Duplicate gesture record')
    return dict(flags=int(fields[0]),state=names[0],disabled=disabled[0]=='true',records=dict(records))


def new_gesture(before,after):
    require(before['records'].items() <= after['records'].items(), 'Prior gesture records lost or changed')
    diff=after['records'].keys()-before['records'].keys()
    require(len(diff)==1,'Expected exactly one new gesture record')
    stamp=next(iter(diff)); row=after['records'][stamp]
    match=re.fullmatch(r'alw=(TRUE|FALSE), t3fs=FALSE, left=FALSE, defLeft=FALSE, backAlw=TRUE, disbld=(TRUE|FALSE), qsDisbld=false, blkdAct=FALSE, pip=FALSE, disp=Point\(2280, 1080\), wl=82, il=0, wr=82, ir=0, excl=SkRegion\(\)',row)
    require(match is not None,'Unexpected gesture geometry or flags')
    allowed,disabled=(x=='TRUE' for x in match.groups())
    require(allowed != disabled,'Inconsistent gesture decision')
    return dict(timestamp_ms=int(stamp),allowed=allowed,disabled=disabled)


def focus(text,window,bars):
    require(re.findall(r'(?m)^\s*mCurrentFocus=(.*)$',text)==[window],'Window mismatch')
    require(re.findall(r'(?m)^\s*mSystemGestureExclusion=(.*)$',text)==['SkRegion()'],'Exclusion mismatch')
    require(set(re.findall(r'type=systemGestures frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=true[^\n]*sideHint=RIGHT\b',text))=={('2198','0','2280','1080')},'Right inset mismatch')
    require(set(re.findall(r'type=(statusBars|navigationBars)\b[^\n]*?visible=(true|false)\b',text))==set(bars.items()),'Bar mismatch')


def core(text,window):
    lines=text.splitlines()
    registrations=[l for l in lines if window+': Setting back callback ' in l]
    require(registrations and 'mPriority=0,' in registrations[-1] and 'mIsAnimationCallback=true' in registrations[-1],'Registration missing')
    return sum('startBackNavigation ' in l and 'currentFocus='+window in l for l in lines)


def audit(path):
    raw=Path(path).read_bytes()
    require(sha(raw)==PIN,'Archive SHA mismatch')
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=z.namelist(); require(len(names)==len(set(names))==184 and z.testzip() is None,'ZIP inventory/CRC mismatch')
        def read(n): return z.read(n).decode()
        require(read('harness_commit.txt').strip()==HEAD,'Harness mismatch')
        require(sha(z.read('control.apk'))==APK,'APK mismatch')
        source=dict(reversed(l.split()) for l in read('source.sha256').splitlines())
        require(set(source)=={'lab/control.apk','lab/ControlActivity.java','lab/AndroidManifest.xml'},'Source inventory')
        require(all(sha(z.read(k.removeprefix('lab/')))==v for k,v in source.items()),'Source hash mismatch')
        with zipfile.ZipFile(io.BytesIO(z.read('control.apk'))) as apk:
            require(apk.testzip() is None and len(apk.namelist())==6 and apk.read('classes.dex').startswith(b'dex\n'),'APK CRC/DEX mismatch')
        require(read('device.txt').splitlines()==['x86_64,arm64-v8a','4096'],'Device mismatch')
        result=json.loads(read('result.json'))
        require(result['complete'] is True and result['normal_reproducible'] is True and all(result[k] is False for k in ('game_installed','game_certified','hardware_certified')),'Receipt scope mismatch')
        rows=result['trials']; require(len(rows)==8 and len({r['pid'] for r in rows})==8 and len({r['window'] for r in rows})==8,'Trial identity mismatch')
        output=[]
        for i,(r,mode) in enumerate(zip(rows,MODES+MODES[::-1])):
            block,ordinal=i//4+1,i%4+1
            p=f'b{block}-t{ordinal}-{mode}'
            require(r==json.loads(read(p+'-receipt.json')) and (r['block'],r['ordinal'],r['mode'])==(block,ordinal,mode),'Trial receipt mismatch')
            require(r['valid'] is True and r['dispatched_input'] is True and r['swipe']==[2240,540,1940,540,450] and r['ready_records']==1,'Trial precondition mismatch')
            visible=mode in ('normal','status-hidden'); status=mode in ('normal','navigation-hidden')
            bars={'statusBars':str(status).lower(),'navigationBars':str(visible).lower()}
            require(r['bars']==r['bars_after']==bars,'Bar receipt mismatch')
            window=r['window']; require(re.fullmatch(r'Window\{\w+ u0 '+re.escape(PACKAGE+'/'+PACKAGE+'.ControlActivity')+r'\}',window),'Foreign window')
            for phase in ('stable1','stable2','dispatch','after'):
                focus(read(p+'-'+phase+'-displays.txt'),window,bars)
            for phase in ('stable1','stable2','after'):
                log=read(p+'-'+phase+'-log.txt')
                actual=re.findall(r'(?m)^I/TARVOKA_EDGE_CONTROL\(\s*'+r['pid']+r'\):\s*(.*)$',log)
                require(actual==['ready mode='+mode]+(CALLBACK if phase=='after' and visible else []),'App callback mismatch')
            require(core(read(p+'-before-core.txt'),window)==0 and core(read(p+'-after-core.txt'),window)==int(visible),'System dispatch mismatch')
            require(r['system_dispatches']==int(visible) and r['events']==(CALLBACK if visible else []) and r['delivery']==('DELIVERED' if visible else 'NOT_DISPATCHED'),'Delivery mismatch')
            before=sysui(read(p+'-before-systemui.txt')); after=sysui(read(p+'-after-systemui.txt'))
            for s in (before,after):
                require((s['flags'],s['state'],s['disabled'])==((268435456,'awake',False) if visible else (268435458,'navbar_hidden|awake',True)),'SystemUI state mismatch')
            event=new_gesture(before,after)
            require(event['allowed'] is visible and event['disabled'] is not visible,'Gesture verdict mismatch')
            images=[]
            for stage in ('before','after'):
                data=z.read(p+'-'+stage+'.png'); require(sha(data)==r['screenshots'][stage],'Frame hash mismatch')
                with Image.open(io.BytesIO(data)) as im:
                    require(im.format=='PNG' and im.size==(2280,1080),'Frame geometry mismatch'); images.append(im.convert('RGB'))
            bbox=ImageChops.difference(*images).getbbox(); require(not visible or bbox is not None,'Delivered without visual change')
            output.append(dict(mode=mode,block=block,ordinal=ordinal,pid=r['pid'],systemui_flags=after['flags'],systemui_state=after['state'],gesture=event,system_dispatches=int(visible),rgb_change_bbox=bbox))
        require(len({r['gesture']['timestamp_ms'] for r in output})==8 and all(a['gesture']['timestamp_ms']<b['gesture']['timestamp_ms'] for a,b in zip(output,output[1:])),'Gesture chronology mismatch')
        return dict(schema=1,archive_sha256=PIN,harness_commit=HEAD,apk_sha256=APK,scope='native emulator only; SystemUI state and gesture rejection observed, not hardware or game certification',trials=output,game_certified=False,hardware_certified=False)


if __name__=='__main__':
    if len(sys.argv)!=2: raise SystemExit('Usage: audit_api36_systemui_gesture_evidence.py ARCHIVE.zip')
    print(json.dumps(audit(sys.argv[1]),indent=2))
