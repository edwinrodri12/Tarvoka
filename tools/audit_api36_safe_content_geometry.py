"""Replay geometry smoke evidence against a pinned APK and real visible home pixels."""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image
from audit_api36_home_faction_row import archived_frame, inspect, ORIGINAL_SHA, ORIGINAL_FRAME

HEAD='f6a2745f1fee8a1300eb21067c293535a59fa144'
COMPONENT='com.edwinrodri12.tarvoka.playableqa/com.godot.game.GodotApp'
APK='TARVOKA-playable-emulator-qa.apk'
TAG='TARVOKA_SAFE_CONTENT_LAB'
PATTERN=re.compile(r'I/'+TAG+r'\s*\(\s*([1-9][0-9]*)\): root=(\d+),(\d+),(\d+),(\d+) insets=(\d+),(\d+),(\d+),(\d+) padding=(\d+),(\d+),(\d+),(\d+) children=(\d+)')


def require(ok,msg):
    if not ok:raise ValueError(msg)


def sha(data):return hashlib.sha256(data).hexdigest()


def archive(path,pin):
    require(re.fullmatch(r'[0-9a-f]{64}',pin) and sha(Path(path).read_bytes())==pin,'Archive SHA mismatch')
    z=zipfile.ZipFile(path)
    require(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None,'Archive inventory/CRC mismatch')
    return z


def digest_record(raw,name):
    m=re.fullmatch(r'([0-9a-f]{64})  '+re.escape(name)+r'\n?',raw.decode())
    require(m is not None,'Invalid digest record for '+name)
    return m[1]


def geometry(raw,pid):
    rows=[m for l in raw.splitlines() if (m:=PATTERN.fullmatch(l)) and m[1]==pid]
    require(rows,'No measured geometry for exact process')
    n=list(map(int,rows[-1].groups()[1:]))
    require(n[:12]==[0,0,2280,1080,0,0,0,66,0,0,0,66] and n[12]>0,'Measured geometry mismatch')
    return {'root':n[:4],'insets':n[4:8],'padding':n[8:12],'children':n[12]}


def foreground(raw,pid):
    f=json.loads(raw)
    require(set(f)=={'pid','activities','windows'} and f['pid']==pid,'Focus process mismatch')
    windows=f['windows']
    focus=re.findall(r'(?m)^\s*mCurrentFocus=(.*)$',windows)
    require(len(focus)==1 and re.fullmatch(r'Window\{[0-9a-f]+ u0 '+re.escape(COMPONENT)+r'\}',focus[0]),'Unexpected window focus')
    resumed=re.findall(r'(?m)^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$',f['activities'])
    require(resumed and all(COMPONENT in row for row in resumed),'Unexpected resumed activity')
    require(re.findall(r'(?m)^\s*mRotation=(.*)$',windows)==['1 mDeferredRotationPauseCount=0'],'Unstable rotation')
    bars={}
    for kind,expected in (('statusBars',('0','0','2280','66','false','TOP')),('navigationBars',('0','1014','2280','1080','true','BOTTOM'))):
        rows=set(re.findall(r'type='+kind+r'\b[^\n]*?frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=(true|false)[^\n]*?sideHint=(\w+)',windows))
        require(rows=={expected},'Unexpected actual '+kind+' geometry')
        bars[kind]={'visible':expected[4]=='true','rect':list(map(int,expected[:4])),'side':expected[5]}
    return focus[0],bars


def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        require(im.format=='PNG' and im.size==(2280,1080),'Screenshot geometry mismatch')
        return np.asarray(im.convert('RGB'))


def audit(runtime,apk,original,runtime_sha,apk_archive_sha):
    ref=archived_frame(original,ORIGINAL_SHA,ORIGINAL_FRAME)
    with archive(runtime,runtime_sha) as z,archive(apk,apk_archive_sha) as a:
        for name in ('source_commit.txt','main-source.sha256','apk.sha256','pending-reference.sha256'):
            require(z.read(name)==a.read(name),'Runtime/build provenance mismatch: '+name)
        require(a.read('source_commit.txt').decode().strip()==HEAD,'Unexpected candidate source')
        apksha=digest_record(a.read('apk.sha256'),APK)
        require(sha(a.read(APK))==apksha,'APK bytes mismatch')
        with zipfile.ZipFile(io.BytesIO(a.read(APK))) as packaged:
            require(packaged.testzip() is None,'APK CRC mismatch')
        require(sha(a.read('pending-reference.json'))==digest_record(a.read('pending-reference.sha256'),'pending-reference.json'),'Pending reference mismatch')
        read=lambda name:z.read('android/'+name)
        r=json.loads(read('geometry-receipt.json'))
        require(r['schema']==1 and r['scope']=='native_root_geometry_smoke_only' and r['apk_sha256']==apksha and r['game_taps']==0 and r['gesture_sent'] is False,'Geometry receipt scope mismatch')
        require(all(r[k] is False for k in ('visual_safe_area_certified','battle_certified','production_approved','hardware_certified')),'Overstated geometry receipt')
        pid=r['initial']['pid']
        require(re.fullmatch(r'[1-9][0-9]*',pid) and pid==r['resume']['pid'],'Process changed after resume')
        require('Success' in read('install.txt').decode().splitlines(),'Install evidence missing')
        background=read('background-activities.txt').decode()
        resumed=re.findall(r'(?m)^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$',background)
        require(resumed and all('com.edwinrodri12.tarvoka.playableqa/' not in row for row in resumed),'Background transition missing')
        rows={};frames={}
        for name in ('initial','resume'):
            row=r[name]
            require('Status: ok' in read(name+'-launch.txt').decode().splitlines(),'Launch evidence missing')
            before,bars=foreground(read(name+'-focus.json'),pid)
            after,endbars=foreground(read(name+'-focus-after.json'),pid)
            require(before==after and bars==endbars==row['bars'],'Focus or bar geometry changed during screenshot')
            log=read(name+'-process-log.txt').decode()
            require(geometry(log,pid)==row['geometry'],'Logged geometry/receipt disagreement')
            raw=read(name+'.png');require(sha(raw)==row['png_sha256'],'Screenshot digest mismatch')
            frame=image(raw);frames[name]=frame
            visual=inspect(ref,frame,bars['navigationBars']['rect'][1])
            rows[name]={'window':before,'geometry':row['geometry'],'bars':bars,'png_sha256':sha(raw),'visual':visual}
        require(rows['initial']['geometry']==rows['resume']['geometry'],'Geometry changed after resume')
        final=read('final-logcat.txt').decode()
        require(not re.search(r'(?m)^I/TARVOKA_BACK_BRIDGE\s*\(\s*'+pid+r'\):',final),'Unexpected game Back callback during geometry-only trial')
        require(not re.search(r'(?m)^E/(?:AndroidRuntime|TARVOKA_SAFE_CONTENT_LAB)\s*\(\s*'+pid+r'\):.*(?:FATAL EXCEPTION|invalid content geometry)',final),'Runtime geometry error')
        delta=float(np.mean(np.any(frames['initial'][:1014]!=frames['resume'][:1014],axis=2)))
        return {'scope':'pinned_geometry_and_eight_emblem_visual_replay','source_commit':HEAD,'runtime_archive_sha256':runtime_sha,'apk_archive_sha256':apk_archive_sha,
                'apk_sha256':apksha,'pid':pid,'frames':rows,'same_process_resume':True,'visible_rgb_changed_fraction':round(delta,6),
                'geometry_pass':True,'home_faction_row_pass':all(row['visual']['faction_row_pass'] for row in rows.values()),
                'battle_certified':False,'gesture_certified':False,'full_ui_certified':False,'hardware_certified':False,'production_approved':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('runtime',type=Path);p.add_argument('apk',type=Path);p.add_argument('original',type=Path)
    p.add_argument('--runtime-sha',required=True);p.add_argument('--apk-archive-sha',required=True)
    a=p.parse_args();r=audit(a.runtime,a.apk,a.original,a.runtime_sha,a.apk_archive_sha)
    print(json.dumps(r,indent=2))
    if not r['home_faction_row_pass']:raise SystemExit(1)
