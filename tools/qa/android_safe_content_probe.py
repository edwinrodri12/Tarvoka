"""Disposable API36 safe-content smoke: no game taps or stale tactical anchors."""
import hashlib
import io
import json
import re
import sys
import time
from pathlib import Path
from PIL import Image
import android_active_battle_lifecycle as qa
import android_nav_visible_guard as guard
from android_pending_back_action import require_foreground,background_component

TAG='TARVOKA_SAFE_CONTENT_LAB'
PATTERN=re.compile(r'I/'+TAG+r'\s*\(\s*([1-9][0-9]*)\): root=(\d+),(\d+),(\d+),(\d+) insets=(\d+),(\d+),(\d+),(\d+) padding=(\d+),(\d+),(\d+),(\d+) children=(\d+)')


def check_receipt(log,pid):
    rows=[m for line in log.splitlines() if (m:=PATTERN.fullmatch(line)) and m[1]==pid]
    qa.require(rows,'Missing measured safe-content geometry')
    values=list(map(int,rows[-1].groups()[1:]))
    x,y,w,h,l,t,r,b,pl,pt,pr,pb,children=values
    qa.require((x,y,w,h)==(0,0,2280,1080),'Unexpected content root geometry')
    qa.require((l,t,r,b)==(0,0,0,66),'Unexpected live system insets')
    qa.require((pl,pt,pr,pb)==(0,0,0,66) and children>0,'Content padding not proven')
    return {'root':[x,y,w,h],'insets':[l,t,r,b],'padding':[pl,pt,pr,pb],'children':children}


def shot(out,name,pid,component):
    focus=qa.focus(pid,out/(name+'-focus.json'))
    require_foreground(focus,component)
    bars=guard.bars(focus['windows'])
    log=qa.string('logcat','-d','--pid='+pid,'-v','brief')
    (out/(name+'-process-log.txt')).write_text(log+'\n')
    geometry=check_receipt(log,pid)
    raw=qa.adb('exec-out','screencap','-p')
    (out/(name+'.png')).write_bytes(raw)
    with Image.open(io.BytesIO(raw)) as im:
        qa.require(im.format=='PNG' and im.size==(2280,1080),'Unexpected screen geometry')
        content=im.convert('RGB').crop((0,0,2280,1014))
        qa.require(content.getbbox() is not None and len(content.getcolors(256) or [])!=1,'Blank content')
    end=qa.focus(pid,out/(name+'-focus-after.json'))
    require_foreground(end,component)
    qa.require(guard.bars(end['windows'])==bars,'System bar geometry changed')
    return {'pid':pid,'geometry':geometry,'bars':bars,'png_sha256':hashlib.sha256(raw).hexdigest()}


def main(apk,out):
    out.mkdir(parents=True,exist_ok=False)
    qa.require(qa.string('shell','getprop','ro.kernel.qemu')=='1','Refusing physical device')
    qa.require(qa.string('shell','getprop','ro.build.version.sdk')=='36','Wrong API')
    qa.require(qa.string('shell','settings','get','secure','navigation_mode')=='2','Wrong navigation mode')
    qa.require('package:'+qa.PKG not in qa.string('shell','pm','list','packages',qa.PKG).splitlines(),'Existing package')
    try:
        installed=qa.string('install','--no-incremental','--no-streaming',str(apk))
        (out/'install.txt').write_text(installed)
        qa.require('Success' in installed.splitlines(),'Install failed')
        component=qa.string('shell','cmd','package','resolve-activity','--brief','-a','android.intent.action.MAIN','-c','android.intent.category.LAUNCHER',qa.PKG).splitlines()[-1]
        qa.require(component.startswith(qa.PKG+'/'),'Wrong component')
        qa.adb('logcat','-c')
        qa.startup_proof.settle_install(out,qa.PKG,qa.adb,qa.string,time.sleep,'36')
        def launch(name):
            raw=qa.string('shell','am','start','-W','-n',component)
            (out/(name+'-launch.txt')).write_text(raw)
            qa.require('Status: ok' in raw.splitlines(),'Launch failed')
            time.sleep(12)
            return qa.pid()
        pid=launch('initial')
        first=shot(out,'initial',pid,component)
        qa.adb('shell','input','keyevent','KEYCODE_HOME')
        time.sleep(3)
        background=qa.string('shell','dumpsys','activity','activities')
        (out/'background-activities.txt').write_text(background)
        background_component(background)
        qa.require(qa.pid()==pid and launch('resume')==pid,'Process changed after resume')
        second=shot(out,'resume',pid,component)
        qa.require(first['geometry']==second['geometry'],'Content geometry changed on resume')
        result={'schema':1,'scope':'native_root_geometry_smoke_only','apk_sha256':hashlib.sha256(apk.read_bytes()).hexdigest(),
                'initial':first,'resume':second,'game_taps':0,'gesture_sent':False,
                'visual_safe_area_certified':False,'battle_certified':False,'production_approved':False,'hardware_certified':False}
        (out/'geometry-receipt.json').write_text(json.dumps(result,indent=2)+'\n')
        print(json.dumps(result,indent=2))
    finally:
        (out/'final-logcat.txt').write_text(qa.string('logcat','-d','-v','brief'))


if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit('Usage: android_safe_content_probe.py APK OUTPUT')
    main(Path(sys.argv[1]),Path(sys.argv[2]))
