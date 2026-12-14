"""Replay the exact counterbalanced native bar matrix; never certify TARVOKA."""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET
from PIL import Image, ImageChops

SHA = 'da07ee2fa199611ec5ce58267fd639a38856110886abe2290d6e71965cc2cbbd'
HEAD = 'd7b317f208eeee55cf6c70c04f19a99364de271c'
APK = '7679803692230a3d938df5838bc07e3dad46b28f2ce65dc39c5a174ca220fd3d'
COMPONENT = 'com.tarvoka.qa.edgecontrol/com.tarvoka.qa.edgecontrol.ControlActivity'
MODES = {'normal': (True,True), 'status-hidden': (False,True),
         'navigation-hidden': (True,False), 'immersive': (False,False)}
EVENTS = ['started edge=1','progress','committed']


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def focus(dump, status, nav):
    rows = re.findall(r'(?m)^\s*mCurrentFocus=(.*)$',dump)
    require(len(rows)==1 and re.fullmatch(r'Window\{\w+ u0 '+re.escape(COMPONENT)+r'\}',rows[0]),'Focus mismatch')
    require(re.findall(r'(?m)^\s*mRotation=(.*)$',dump)==['1 mDeferredRotationPauseCount=0'],'Rotation mismatch')
    require(re.findall(r'(?m)^\s*mSystemGestureExclusion=(.*)$',dump)==['SkRegion()'],'Exclusion mismatch')
    require(set(re.findall(r'type=systemGestures frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=true[^\n]*sideHint=RIGHT\b',dump))=={('2198','0','2280','1080')},'Inset mismatch')
    for name,visible in [('statusBars',status),('navigationBars',nav)]:
        require(set(re.findall(r'type='+name+r'\b[^\n]*?visible=(true|false)\b',dump))=={str(visible).lower()},'Bar mismatch')
    return rows[0]


def system_counts(log,window):
    return (sum(window+': Setting back callback ' in line and 'mPriority=0, mIsAnimationCallback=true' in line for line in log.splitlines()),
            sum('startBackNavigation currentTask=' in line and 'currentFocus='+window in line for line in log.splitlines()))


def audit(path):
    require(sha(Path(path).read_bytes())==SHA,'Archive SHA mismatch')
    with zipfile.ZipFile(path) as z:
        require(len(z.namelist())==len(set(z.namelist()))==135 and z.testzip() is None,'Archive inventory/CRC mismatch')
        def read(name): return z.read(name).decode('utf-8')
        require(read('harness_commit.txt').strip()==HEAD,'Harness mismatch')
        require(read('device.txt').splitlines()==['x86_64,arm64-v8a','4096'],'Device mismatch')
        source=dict(reversed(line.split()) for line in read('source.sha256').splitlines())
        require(set(source)=={'lab/control.apk','lab/AndroidManifest.xml','lab/ControlActivity.java'},'Source inventory mismatch')
        for name in ('control.apk','AndroidManifest.xml','ControlActivity.java'):
            require(sha(z.read(name))==source['lab/'+name],'Source digest mismatch')
        require(source['lab/control.apk']==APK,'APK mismatch')
        with zipfile.ZipFile(io.BytesIO(z.read('control.apk'))) as apk:
            require(apk.testzip() is None and len(apk.namelist())==6 and apk.read('classes.dex').startswith(b'dex\n'),'APK CRC/DEX mismatch')
        harness=dict(reversed(line.split()) for line in read('harness.sha256').splitlines())
        require(harness=={'tools/qa/api36_platform_edge_control.py':'d3c5fb44cb935132926030c3a8595b14e73daad437629c1f5a9cc60dae8cd8d5','.github/workflows/api36-platform-edge-control.yml':'37246fe348e81b89b6c70e841b549b51fb55f88b0c0f2dd77ce504e24ad28581'},'Harness receipt mismatch')
        warm=json.loads(read('warmup-result.json'))
        require(warm['gesture_sent'] is False and warm['ready_records']==1 and warm['pid']=='2262','Warmup mismatch')
        require(focus(read('warmup-displays.txt'),True,True)==focus(read('warmup-stable-displays.txt'),True,True)==warm['window'],'Warmup focus mismatch')
        report=json.loads(read('result.json'))
        require(report['schema']==3 and report['matrix_valid'] is True and all(report[k] is False for k in ('game_installed','game_certified','hardware_certified')),'Scope mismatch')
        require(report['orders']==[list(MODES),list(reversed(MODES))],'Order mismatch')
        expected=[f'r{n}-{m}' for n,order in enumerate(report['orders'],1) for m in order]
        require(list(report['trials'])==expected,'Trial order mismatch')
        observations={}
        for key in expected:
            row=report['trials'][key];mode=key[3:];status,nav=MODES[mode]
            pid=row['pid'];events=EVENTS if nav else [];label='DELIVERED' if nav else 'NOT_DELIVERED'
            require(row['mode']==mode and row['trial']==key and row['valid'] is True and row['ready_records']==1 and row['events']==events and row['exact_sequence'] is nav,'Trial mismatch')
            require(row['swipe']==[2240,540,1940,540,450] and row['right_region']==[2198,0,2280,1080],'Gesture geometry mismatch')
            require(report['delivery_by_trial'][key]==label and report['delivery_by_mode'][mode]==[label,label],'Delivery mismatch')
            window=row['window']
            for phase in ('before','dispatch','after'):
                require(focus(read(key+'-'+phase+'-displays.txt'),status,nav)==window,'Window changed')
                resumed=re.findall(r'(?m)^\s*(?:topResumedActivity|ResumedActivity|mResumedActivity)\s*[:=]\s*(.*)$',read(key+'-'+phase+'-activities.txt'))
                require(resumed and all(re.search(r'\bu0 com\.tarvoka\.qa\.edgecontrol/\.ControlActivity\b',r) for r in resumed),'Resumed activity mismatch')
            for phase in ('before','after'):
                messages=re.findall(r'(?m)^I/TARVOKA_EDGE_CONTROL\(\s*'+re.escape(pid)+r'\): (.*)$',read(key+'-'+phase+'-log.txt'))
                require(messages==['ready mode='+mode]+(events if phase=='after' else []),'App callback mismatch')
            require(system_counts(read(key+'-system-before.txt'),window)==(1,0),'Pre-dispatch callback mismatch')
            require(system_counts(read(key+'-system-after.txt'),window)==(1,int(nav)),'Post-dispatch callback mismatch')
            require(row['system_registration_records']==1 and row['system_dispatch_records']==int(nav),'System receipt mismatch')
            images=[]
            for phase in ('before','after'):
                data=z.read(key+'-'+phase+'.png')
                require(sha(data)==row['screenshot_sha256'][phase],'PNG SHA mismatch')
                with Image.open(io.BytesIO(data)) as im:
                    require(im.format=='PNG' and im.size==(2280,1080),'PNG geometry mismatch');images.append(im.convert('RGB'))
            box=ImageChops.difference(*images).getbbox()
            require(bool(box)==nav,'Visual result mismatch')
            observations[key]={'pid':pid,'window':window,'navigation_visible':nav,'registered':1,'dispatches':int(nav),'callbacks':events,'rgb_change_bbox':box}
        require(len({r['pid'] for r in observations.values()})==8 and len({r['window'] for r in observations.values()})==8,'Process/window reuse')
        action=json.loads(read('r1-navigation-hidden-education-action.json'))
        require(action==report['trials']['r1-navigation-hidden']['education']=={'observed':True,'tap_count':1,'point':[1663,521]},'Education mismatch')
        nodes=list(ET.fromstring(read('r1-navigation-hidden-education-xml')).iter('node'))
        buttons=[n for n in nodes if n.get('resource-id')=='com.android.systemui:id/ok' and n.get('text')=='Got it' and n.get('clickable')=='true' and n.get('enabled')=='true' and n.get('package')=='com.android.systemui']
        require(len(buttons)==1 and buttons[0].get('bounds')=='[1566,455][1761,587]','Education button mismatch')
        return {'schema':1,'scope':'exact_native_matrix_only','archive_sha256':SHA,'source_commit':HEAD,'apk_sha256':APK,'trials':observations,'valid_trials':8,'visible_deliveries':4,'hidden_deliveries':0,'matrix_valid':True,'game_certified':False,'hardware_certified':False,'universal_platform_causality_proven':False}


if __name__=='__main__':
    if len(sys.argv)!=2: raise SystemExit('Usage: audit_api36_bar_matrix_v2_archive.py MATRIX.zip')
    print(json.dumps(audit(sys.argv[1]),indent=2))
