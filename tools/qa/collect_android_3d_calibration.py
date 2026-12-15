#!/usr/bin/env python3
"""Collect an actual API36 emulator pending-order calibration, never visual approval.

Uses the immutable 3D reference and the older *geometry/focus* primitives only.
Does not use 2D pixel classifiers, fixed 2D anchors, or emit legacy PASS receipts.
"""
import argparse
import importlib
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile
from PIL import Image
import admit_3d_api36_runtime as admission
import android_3d_metrics as metrics
import android_3d_menu_tour as menu_tour
import android_3d_measured_protocol as measured_protocol

LEGACY='444ce076acd88b087918b6bdac55a3108fcba1e6'
PKG='com.edwinrodri12.tarvoka.playableqa'
AUTO='tarvoka_autosave_v1.json'
MANUAL='tarvoka_battle_v1.json'
ACTIONS=('home','end_initial','select_a','preview_a','cancel_a','restage_a','confirm_a',
         'select_b','preview_b','home_cold','unselected_b_dest','select_b_cold','restage_b','confirm_b')
PENDING={'end_initial':(False,False),'select_a':(False,False),'preview_a':(False,True),
         'cancel_a':(True,False),'restage_a':(False,True),'confirm_a':(True,False),
         'select_b':(False,False),'preview_b':(False,True),'unselected_b_dest':(False,False),
         'select_b_cold':(False,False),'restage_b':(False,True),'confirm_b':(True,False)}
FAIL=re.compile(r'SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION')
need=admission.need


def write_json(path,value):
    with Path(path).open('x') as f:
        json.dump(value,f,sort_keys=True,indent=2)
        f.write('\n')


def run_sequence(device,ref,*,before_home=None):
    """Real adapter or deterministic test double. No state injection."""
    original=device.launch('initial')
    if before_home is not None:
        before_home(original)
    device.action('home',original,ref['points']['home'])
    device.action('end_initial',original,ref['points']['end_initial'])
    baseline=device.wait_save('baseline',ref['baseline'])
    device.unchanged('baseline-stable',baseline)
    for name in ('select_a','preview_a','cancel_a','restage_a'):
        device.action(name,original,ref['points'][name])
        device.unchanged(name,baseline)
    need(device.background_resume(original)==original,'Background changed game PID')
    device.unchanged('resumed-a',baseline)
    device.action('confirm_a',original,ref['points']['confirm_a'])
    a=device.wait_save('after_a',ref['after_a'])
    need(a!=baseline,'First move did not change save')
    device.unchanged('committed-a',a)
    for name in ('select_b','preview_b'):
        device.action(name,original,ref['points'][name])
        device.unchanged(name,a)
    device.stop()
    device.unchanged('stopped-pending-b',a)
    cold=device.launch('cold')
    need(cold!=original,'Cold launch reused PID')
    device.unchanged('cold-home-stable',a)
    device.action('home_cold',cold,ref['points']['home_cold'])
    for name in ('unselected_b_dest','select_b_cold','restage_b'):
        device.action(name,cold,ref['points'][name])
        device.unchanged(name,a)
    device.action('confirm_b',cold,ref['points']['confirm_b'])
    b=device.wait_save('after_b',ref['after_b'])
    need(b!=a,'Second move did not change save')
    device.unchanged('committed-b',b)
    terminal=device.finish(cold)
    return {'status':'CALIBRATION_COLLECTED_NOT_CERTIFIED','original_pid':original,'cold_pid':cold,
            'states':{k:admission.sha(v) for k,v in [('baseline',baseline),('after_a',a),('after_b',b)]},
            'terminal':terminal,'runtime_approved':False,'visual_approved':False,
            'physical_device_approved':False,'production_approved':False}


def point_in(point,rect):
    return rect[0]<=point[0]<rect[2] and rect[1]<=point[1]<rect[3]


def checked_geometry(row,bars,expected_pending,physical=None,control=None):
    """Exact measured full-canvas sample; refuse mismatched device geometry."""
    need(set(row)=={'snapshot','viewport','safe','hud','controls'},'Wrong HUD receipt shape')
    need(row['snapshot']=='1,0,0,2280,1080,0,0,2280,1014' and row['viewport']==[0,0,1520,720],
         'Native surface differs from pinned 3D reference')
    need(bars['navigationBars']['rect']==[0,1014,2280,1080],'Navigation geometry differs from reference')
    safe=[0,0,2280,1006]
    def mapped(rect):
        need(isinstance(rect,list) and len(rect)==4 and all(type(x) in (int,float) and abs(x)<100000 for x in rect) and rect[2]>0 and rect[3]>0,'Invalid HUD rectangle')
        x,y,w,h=rect
        return [x*1.5,y*1.5,(x+w)*1.5,(y+h)*1.5]
    def encloses(outer,inner):
        return all(outer[i]-.05<=inner[i] if i<2 else inner[i]<=outer[i]+.05 for i in range(4))
    projected=mapped(row['safe']);hud=mapped(row['hud'])
    need(encloses(safe,projected) and encloses(projected,safe) and encloses(safe,hud),'HUD exceeds measured safe area')
    controls=row['controls']
    need(isinstance(controls,dict) and {'end_turn_button','menu_button','objective_button'}<=set(controls),'Missing essential HUD controls')
    need(('order_cancel' in controls)==expected_pending,'Pending-order control visibility mismatch')
    result={}
    for name,rect in controls.items():
        bounds=mapped(rect)
        need(rect[2]>=44 and rect[3]>=44 and encloses(hud,bounds) and encloses(safe,bounds),'Unsafe HUD control '+name)
        result[name]=bounds
    if physical is not None:
        need(point_in(physical,[8,8,2272,1006]),'Tap outside safe margin')
        if control:
            need(control in result and point_in(physical,result[control]),'Tap misses actual measured control')
        else:
            need(not any(point_in(physical,b) for b in result.values()),'Provisional map tap overlaps measured HUD control')
    return result


def load_legacy(root):
    root=Path(root).resolve(strict=True)
    def git(*args):return subprocess.check_output(['git','-C',str(root),*args],text=True).strip()
    need(git('rev-parse','HEAD')==LEGACY and git('status','--porcelain','--untracked-files=all')=='','Legacy geometry helper checkout is not the exact clean revision')
    folder=root/'tools/qa'
    sys.path.insert(0,str(folder))
    names=('android_active_battle_lifecycle','android_safe_menu_runtime','android_safe_hud_phase_proof','android_pending_back_action','android_nav_visible_guard','android_battle_startup','android_battle_focus')
    modules=[importlib.import_module(name) for name in names]
    need(all(Path(m.__file__).resolve().parent==folder for m in modules),'Geometry helper import escaped pinned checkout')
    return modules


class Device:
    def __init__(self,out,apk,legacy,*,measured=False):
        self.out=Path(out);self.apk=Path(apk)
        self.measured=measured
        if measured:legacy=measured_protocol.bind_legacy(legacy)
        self.qa,self.menu,self.phase,self.back,self.nav,self.startup,self.focus_proof=legacy
        self.actions=[];self.component=None
        self.metrics=None

    def record_metrics(self,name,pid,begin_ns):
        if self.metrics is not None:
            self.metrics.sample(name,pid,time.monotonic_ns()-begin_ns)

    def setup(self):
        q=self.qa
        devices=q.string('devices','-l').splitlines()
        rows=[l for l in devices[1:] if l.strip()]
        need(len(rows)==1 and re.match(r'^emulator-\d+\s+device(?:\s|$)',rows[0]),'Requires one isolated online emulator')
        info={'qemu':[q.string('shell','getprop',p) for p in ('ro.kernel.qemu','ro.boot.qemu')],
              'abis':q.string('shell','getprop','ro.product.cpu.abilist'),'sdk':q.string('shell','getprop','ro.build.version.sdk'),
              'navigation_mode':q.string('shell','settings','get','secure','navigation_mode'),'page_size':q.string('shell','getconf','PAGE_SIZE')}
        need('1' in info['qemu'] and 'x86_64' in info['abis'].split(',') and info['sdk']=='36' and info['navigation_mode']=='2' and info['page_size']=='4096','Wrong isolated emulator configuration')
        packages=q.string('shell','pm','list','packages',PKG)
        need('package:'+PKG not in packages.splitlines(),'Refusing existing game installation')
        write_json(self.out/'device.json',dict(info,initial_packages=packages))
        installed=q.string('install','--no-incremental','--no-streaming',str(self.apk))
        (self.out/'install.txt').write_text(installed+'\n');need('Success' in installed.splitlines(),'Install failed')
        self.component=q.string('shell','cmd','package','resolve-activity','--brief','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER',PKG).splitlines()[-1]
        need(self.component.startswith(PKG+'/'),'Unexpected launcher')
        (self.out/'launcher.txt').write_text(self.component+'\n')
        q.adb('logcat','-c')
        self.startup.settle_install(self.out,PKG,q.adb,q.string,time.sleep,'36')

    def launch(self,stage):
        raw=self.qa.string('shell','am','start','-W','-n',self.component)
        (self.out/(stage+'-launch.txt')).write_text(raw+'\n');need('Status: ok' in raw.splitlines(),'Launch failed')
        time.sleep(3);pid=self.qa.pid()
        (self.out/(stage+'-pid.txt')).write_text(pid+'\n');return pid

    def log(self,pid):
        raw=self.qa.string('logcat','-d','--pid='+pid,'-v','brief')
        need(not FAIL.search(raw),'Runtime error in PID log');return raw

    def focus(self,pid,tag=None):
        row=self.qa.focus(pid,self.out/('focus-'+tag+'.json') if tag else None)
        self.back.require_foreground(row,self.component);return row

    def stable_hud(self,pid,pending,action,control=None,*,check_point=True):
        previous=None;deadline=time.monotonic()+60;reason='No current geometry'
        while time.monotonic()<deadline:
            focus=self.focus(pid);raw=self.log(pid)
            try:
                bars=self.nav.check(focus['windows'],action)
                row=self.phase.latest(raw,pid)
                physical=action['physical'] if check_point else None
                geometry=checked_geometry(row,bars,pending,physical,control)
                key=(row,bars)
                if previous==key:return raw,row,focus,geometry
                previous=key
            except (ValueError,KeyError,TypeError) as exc:
                previous=None;reason=str(exc)
            time.sleep(.5)
        raise ValueError('No stable actual HUD: '+reason)

    def capture(self,name,phase,pid,action,bars):
        before=self.focus(pid,name+'-'+phase+'-before-capture')
        need(self.nav.check(before['windows'],action)==bars,'Navigation changed before screenshot')
        p=self.out/(name+'-'+phase+'.png')
        with p.open('xb') as f:f.write(self.qa.adb('exec-out','screencap','-p'))
        after=self.focus(pid,name+'-'+phase+'-after-capture')
        need(self.nav.check(after['windows'],action)==bars,'Navigation changed after screenshot')
        with Image.open(p) as im:
            need(im.format=='PNG' and im.size==(2280,1080),'Wrong physical capture dimensions')
            im.load();need(any(lo!=hi for lo,hi in im.convert('RGB').getextrema()),'Uniform physical capture')
        return admission.file_sha(p)

    def action(self,name,pid,point):
        need(len(self.actions)<len(ACTIONS) and ACTIONS[len(self.actions)]==name,'Unexpected action sequence')
        action=self.back.action_record(name,point,pid,True,edge=True)
        if name in ('home','home_cold'):
            raw,row,focus=self.menu.await_stable(pid,self.component,'home',timeout=120)
            hit=self.menu.geometry(row,focus['windows'])['continue']
            need(not hit['disabled'] and point_in(action['physical'],hit['hit']),'Pinned entry misses actual Continue button')
        else:
            raw,row,focus,_=self.stable_hud(pid,PENDING[name][0],action,'end_turn_button' if name=='end_initial' else None)
        (self.out/(name+'-dispatch-layout.log')).write_text(raw+'\n')
        write_json(self.out/('focus-'+name+'-stable-layout.json'),focus)
        expected_bars=self.nav.check(focus['windows'],action)
        before=self.capture(name,'before',pid,action,expected_bars)
        dispatch=self.focus(pid,name+'-dispatch')
        bars=self.nav.check(dispatch['windows'],action)
        need(bars==expected_bars,'Navigation changed before dispatch')
        # Recheck exact current geometry after the potentially slow screenshot.
        current=self.log(pid)
        if name in ('home','home_cold'):
            now=self.menu.latest(current,pid)
            need(now==row,'Home layout changed before input')
            self.menu.geometry(now,dispatch['windows'])
        else:
            need(self.phase.latest(current,pid)==row,'HUD layout changed before input')
        (self.out/(name+'-final-dispatch-layout.log')).write_text(current+'\n')
        if name=='cancel_a':
            need(self.qa.string('shell','settings','get','secure','navigation_mode')=='2','Navigation mode changed')
            region=self.back.edge_precheck(self.out,pid,dispatch['windows'],current)
        begin_ns=time.monotonic_ns()
        self.back.dispatch(action,self.qa.adb,self.qa.pid)
        time.sleep(2)
        expected=PENDING[name][1] if name in PENDING else False
        # Post-action checks validate layout/visibility, not the old tap position.
        raw,after_row,after_focus,_=self.stable_hud(pid,expected,action,check_point=False)
        need(self.nav.check(after_focus['windows'],action)==bars,'Navigation changed after input')
        (self.out/(name+'-after-layout.log')).write_text(raw+'\n')
        write_json(self.out/('focus-'+name+'-after-layout.json'),after_focus)
        after=self.capture(name,'after',pid,action,bars)
        need(self.phase.latest(self.log(pid),pid)==after_row,'HUD layout changed after screenshot')
        if name=='cancel_a':
            action['edge_dispatch']={'region':region,**self.back.edge_aftercheck(self.out,pid,self.log(pid))}
        action['captures']={'before':before,'after':after}
        write_json(self.out/(name+'-tap.json'),action)
        self.actions.append(name)
        self.record_metrics(name,pid,begin_ns)

    def wait_save(self,name,state):
        return self.qa.wait_save(AUTO,state,self.out,name)

    def unchanged(self,name,expected):
        raw=self.qa.snapshot(AUTO);(self.out/('save-'+name+'.json')).write_bytes(raw)
        need(raw==expected,'Save changed unexpectedly: '+name)
        listing=self.qa.string('shell','run-as',PKG,'ls','-1','files')
        (self.out/('slots-'+name+'.txt')).write_text(listing+'\n')
        need(AUTO in listing.splitlines() and not set(listing.splitlines())&{MANUAL,MANUAL+'.bak',MANUAL+'.tmp'},'Missing autosave or unexpected manual slot')

    def background_resume(self,pid):
        self.qa.adb('shell','input','keyevent','KEYCODE_HOME');time.sleep(3)
        raw=self.qa.string('shell','dumpsys','activity','activities')
        (self.out/'background-activities.txt').write_text(raw+'\n');self.back.background_component(raw)
        background_pid=self.qa.pid()
        (self.out/'background-pid.txt').write_text(background_pid+'\n')
        need(background_pid==pid,'Background stopped original PID')
        return self.launch('resume')

    def stop(self):
        self.qa.adb('shell','am','force-stop',PKG);self.qa.confirm_stopped(self.out)

    def finish(self,pid):
        need(tuple(self.actions)==ACTIONS,'Missing calibrated actions')
        self.focus(pid,'final')
        events=self.qa.string('logcat','-d','-b','events','-v','brief')
        log=self.qa.string('logcat','-d','-v','brief')
        (self.out/'events.txt').write_text(events+'\n');(self.out/'final-logcat.txt').write_text(log+'\n')
        need(not any(PKG in l and re.search(r'am_crash|am_anr',l) for l in events.splitlines()) and not FAIL.search(log),'Runtime failure in terminal logs')
        need(self.qa.pid()==pid,'Final PID changed')
        return {'terminal_files':self.back.terminal_receipt(self.out),'focus':self.focus_proof.manifest(self.out),'actions':list(self.actions)}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('archive',type=Path);p.add_argument('--archive-sha256',required=True);p.add_argument('--archive-size',type=int,required=True);p.add_argument('--build-harness',required=True)
    p.add_argument('--legacy-root',type=Path,required=True);p.add_argument('--out',type=Path,required=True)
    p.add_argument('--measured-surfaces',action='store_true',help='Requires separately validated receipt-identity candidate')
    args=p.parse_args()
    admitted=admission.admit(args.archive,archive_sha256=args.archive_sha256,archive_size=args.archive_size,build_harness=args.build_harness)
    measured_protocol.require_mode(admitted,args.measured_surfaces)
    args.out.mkdir(parents=True,exist_ok=False);write_json(args.out/'admission.json',admitted)
    legacy=load_legacy(args.legacy_root)
    with tempfile.TemporaryDirectory(prefix='tarvoka-calibration-') as tmp:
        root=Path(tmp)
        with zipfile.ZipFile(args.archive) as z:
            for name in (admission.APK,'pending-reference.json'):
                with z.open(name) as stream,(root/name).open('xb') as dest:shutil.copyfileobj(stream,dest)
                need(admission.file_sha(root/name)==admitted['payload_sha256'][name],'Input changed after admission')
        ref=admission.unique_json((root/'pending-reference.json').read_bytes())
        device=Device(args.out,root/admission.APK,legacy,measured=args.measured_surfaces)
        device.setup()
        device.metrics=metrics.Probe(args.out,device.qa.adb,device.qa.pid)
        menu_hashes={}
        def before_home(pid):
            menu_hashes.update(menu_tour.collect(args.out,pid,device.component,legacy))
        result=run_sequence(device,ref,before_home=before_home)
        if args.measured_surfaces:result["surface_protocol"]=measured_protocol.MODE
        result["menu_tour_sha256"]=menu_hashes
        result["metrics_sha256"]=admission.file_sha(args.out/"metrics/samples.json")
        result.update(apk_sha256=admitted['apk_sha256'],reference_sha256=admitted['payload_sha256']['pending-reference.json'])
        write_json(args.out/'calibration-receipt.json',result)
        print(result['status'])


if __name__=='__main__':main()
