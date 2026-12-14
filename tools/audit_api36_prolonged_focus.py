"""Independent foreground and reference replay for the pinned prolonged archive."""
import hashlib,io,json,re
from PIL import Image
PACKAGE='com.edwinrodri12.tarvoka.playableqa'
COMPONENT=PACKAGE+'/com.godot.game.GodotApp'
P='android/'
H='pending_orders/android/'
TEMPLATES={
 'home': ('history',H+'launch.png',[2096,76],[1920,10,2270,145]),
 'end_initial': ('history',H+'end_initial-before.png',[2106,942],[1950,885,2262,1000]),
 'menu_after_first': ('history',H+'battle-baseline.png',[2216,60],[2170,15,2257,102]),
 'save': ('normal',P+'save-before-tap.png',[629,625],[60,585,1196,665]),
 'resume': ('normal',P+'resume-before-tap.png',[629,363],[60,320,1196,408]),
}
TEMPLATES.update(end_after_first=TEMPLATES['end_initial'],home_relaunch=TEMPLATES['home'],end_relaunch=TEMPLATES['end_initial'])

def need(ok,msg):
    if not ok: raise ValueError(msg)

def sha(b):return hashlib.sha256(b).hexdigest()

def rgb(raw,box):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=='PNG' and im.size==(2280,1080),'Wrong reference raster')
        return im.convert('RGB').crop(tuple(box)).tobytes()

def focus(sample,pid,point=None):
    need(set(sample)=={'pid','activities','windows'} and sample['pid']==pid,'Focus PID mismatch')
    windows=sample['windows'];activities=sample['activities']
    current=re.findall(r'^\s*mCurrentFocus\s*=\s*(.*)$',windows,re.M)
    resumed=re.findall(r'^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$',activities,re.M)
    component=re.escape(COMPONENT)+r'(?=[\s}])'
    need(len(current)==1 and re.fullmatch(r'Window\{[^}]+\}',current[0]) and re.search(component,current[0]) and not re.search('Application Not Responding|Application Error|ImmersiveModeConfirmation|Splash Screen|Starting Window|Keyguard',current[0],re.I),'Foreign or blocked focus')
    need(resumed and all(re.search(component,row+' ') for row in resumed),'Foreign resumed activity')
    for bar,expected in [('statusBars',('0','0','2280','66','false','TOP')),('navigationBars',('0','1014','2280','1080','true','BOTTOM'))]:
        rows=set(re.findall(r'type='+bar+r'\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)',windows))
        need(rows=={expected},'Wrong system bar: '+bar)
    if point is not None:
        x,y=point;need(8<=x<=2272 and 8<=y<=1006,'Point overlaps bar')

def audit_focus(z,n,h,r):
    original,cold=r['original_pid'],r['cold_pid'];expected={};refs={'normal':n,'history':h};controls={}
    need(set(r['actions'])==set(TEMPLATES),'Control inventory mismatch')
    for name,a in r['actions'].items():
        src,path,point,box=TEMPLATES[name];raw=refs[src].read(path);pixels=rgb(raw,box)
        for phase,ar in [('before',a),('dispatch',a['dispatch'])]:
            need(ar['physical']==point and ar['box']==box and ar['reference_frame_sha256']==sha(raw) and ar['template_rgb_sha256']==sha(pixels),'Control reference mismatch: '+name)
            actual=z.read(P+name+'-'+phase+'.png')
            need(rgb(actual,box)==pixels,'Actual reference crop mismatch: '+name)
            if name.startswith('home'):
                need(rgb(actual,[10,870,2270,1000])==rgb(raw,[10,870,2270,1000]),'Home footer mismatch')
        for phase in ('before','dispatch','after'):
            expected[f'focus-{name}-{phase}.json']=(a['pid'],point)
        controls[name]=sha(pixels)
    for stage,row in r['frames'].items():
        trace=json.loads(z.read(P+stage+'-trace.json'))
        for idx,t in enumerate(trace,1):
            need(t['file']==f'{stage}-attempt-{idx:02d}.png','Trace filename mismatch')
            for suffix in ('','-after'):
                expected[f'focus-{stage}-attempt-{idx:02d}{suffix}.json']=(row['pid'],None)
        for phase in ('accepted','verified'):
            expected[f'focus-{stage}-{phase}.json']=(row['pid'],None)
    expected['focus-final.json']=(cold,None)
    actual={name.removeprefix(P) for name in z.namelist() if name.startswith(P+'focus-') and name.endswith('.json')}
    need(actual==set(expected),'Focus inventory mismatch')
    for name,(pid,point) in expected.items():focus(json.loads(z.read(P+name)),pid,point)
    for i in (1,2,3):
        activity=z.read(P+f'cycle-{i}-background.txt').decode()
        rows=re.findall(r'^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$',activity,re.M)
        matches=[re.findall(r'(?<![\w.])([\w.]+)/([\w.$]+)(?![\w.$])',row) for row in rows]
        need(matches and all(len(c)==1 and c[0][0]!=PACKAGE for c in matches) and len({c[0] for c in matches})==1,'Background activity mismatch')
    for name in ('initial','cold',*(f'cycle-{i}-resume' for i in (1,2,3))):
        need('Status: ok' in z.read(P+name+'-launch.txt').decode().splitlines(),'Launch evidence mismatch')
    need(z.read(P+'stopped-pid-status.txt').strip()==b'1' and not z.read(P+'stopped-pid.txt') and not z.read(P+'stopped-pid-stderr.txt'),'Force-stop evidence mismatch')
    device=json.loads(z.read(P+'device.json'));need('1' in device['qemu'] and device['sdk']=='36' and 'x86_64' in device['abis'].split(',') and device['navigation_mode']=='2','Wrong device scope')
    startup=z.read(P+'startup-preflight.json');need(sha(startup)==r['startup_sha256'],'Startup digest mismatch')
    s=json.loads(startup);need(s['expected_sdk']=='36' and s['broadcast_idle'].splitlines()[-1:]==['All broadcast queues are idle!'] and 3<=len(s['samples'])<=12,'Startup state mismatch')
    last=[]
    for row in s['samples'][-3:]:
        need(row['boot_completed']=='1' and not row['game_pid'] and row['bootanim'] in ('','stopped') and 'init' in row['process_names'].splitlines() and not any(re.fullmatch(r'bootanim(?:ation)?',line.strip().rsplit('/',1)[-1]) for line in row['process_names'].splitlines()),'Startup samples mismatch')
        current=[l.strip() for l in row['windows'].splitlines() if l.strip().startswith('mCurrentFocus=')]
        need(len(current)==1 and current[0].startswith('mCurrentFocus=Window{') and PACKAGE not in current[0] and not re.search(r'Application Not Responding:|Application Error:',current[0]),'Startup foreground mismatch')
        last.append(current[0])
    need(len(set(last))==1,'Startup foreground unstable')
    return {'focus_samples':len(expected),'action_bar_phases':3*len(r['actions']),'reference_controls':len(controls),'background_activities':3,'launch_receipts':5,'startup_sha256':sha(startup),'scope':'sampled emulator evidence only'}
