#!/usr/bin/env python3
"""Verify a build-only laboratory archive before any disposable emulator input."""
import hashlib
import re
import shutil
import stat
from pathlib import Path
from zipfile import ZipFile
import validate_api36_lab_prerequisite as upstream

APK='TARVOKA-playable-emulator-qa.apk'
NAME='tarvoka-integrated-api36-x86-lab-build-only'
BRANCH='qa/3d-sfx-ost43-api36-20261215'
PATH='.github/workflows/qa-integrated-3d-api36-lab.yml'
PACKAGE='com.edwinrodri12.tarvoka.playableqa'
NATIVE={'lib/x86_64/libgodot_android.so','lib/x86_64/libc++_shared.so'}
EXTRA=set('desktop-calibration-receipt.json lab-prerequisite.json identity.txt harness.txt api36-preparation.json safe-insets-preparation.json binary-manifest.json a03-distribution.json sfx-pack.json ost43-pack.json signature.txt badging.txt limits.txt'.split())
PAYLOAD=upstream.FILES|EXTRA|{APK}
need=upstream.need


def metadata(run,jobs,artifacts,run_id,head):
    need(type(run_id) is int and run_id>0 and re.fullmatch('[0-9a-f]{40}',head), 'Invalid expected build identity')
    need(run['id']==run_id and run['head_sha']==head and run['repository']['full_name'].lower()==upstream.REPO.lower() and run['head_branch']==BRANCH and run['path']==PATH and run['event']=='push' and run['status']=='completed' and run['conclusion']=='success','Exact lab build not approved')
    rows=jobs['jobs']
    need(jobs['total_count']==len(rows)==1,'Wrong lab job roster')
    j=rows[0]
    need(j['name']=='build' and j['run_id']==run_id and j['head_sha']==head and j['run_attempt']==run['run_attempt'] and j['status']=='completed' and j['conclusion']=='success','Wrong lab job identity')
    rows=artifacts['artifacts']
    need(artifacts['total_count']==len(rows),'Incomplete lab artifact roster')
    matches=[a for a in rows if a['name']==NAME]
    need(len(matches)==1,'Missing or duplicate lab archive')
    a=matches[0]; w=a['workflow_run']
    need(a['expired'] is False and w['id']==run_id and w['head_sha']==head and w['repository_id']==run['repository']['id'] and type(a['id']) is int and a['id']>0 and type(a['size_in_bytes']) is int and 0<a['size_in_bytes']<=512*1024*1024 and re.fullmatch('sha256:[0-9a-f]{64}',a['digest']),'Wrong lab artifact provenance')
    return a


def checksums(raw):
    rows={}
    for line in raw.decode('ascii').splitlines():
        m=re.fullmatch(r'([0-9a-f]{64})  \./(.+)',line)
        need(m is not None and m[2] not in rows,'Malformed or duplicate lab checksum')
        rows[m[2]]=m[1]
    need(set(rows)==PAYLOAD,'Wrong lab checksum inventory')
    return rows


def verify_receipts(folder,head):
    def read(name):return upstream.parse((folder/name).read_bytes())
    need((folder/'identity.txt').read_text().splitlines()==[upstream.SOURCE,upstream.TREE] and (folder/'harness.txt').read_text().splitlines()==[head],'Wrong lab source or harness')
    p=read('lab-prerequisite.json')
    flags=('android_runtime_approved','physical_device_approved','production_approved')
    need(p.get('schema')==1 and p.get('status')=='ADMITTED_API36_LAB_INPUT_ONLY' and p.get('source_commit')==upstream.SOURCE and p.get('source_tree')==upstream.TREE and p.get('upstream_run')==upstream.RUN and p.get('upstream_head')==upstream.HEAD and all(p.get(k) is False for k in flags),'Wrong upstream lab prerequisite')
    c=read('desktop-calibration-receipt.json')
    need(c.get('schema')==1 and c.get('source_commit')==upstream.SOURCE and c.get('source_tree')==upstream.TREE and c.get('desktop_only') is True and c.get('physical_device_approved') is False and c.get('production_approved') is False and set(c['sha256'])==upstream.FILES and upstream.file_sha(folder/'desktop-calibration-receipt.json')==p['calibration_sha256'],'Wrong lab calibration')
    for name,digest in c['sha256'].items():
        need(upstream.file_sha(folder/name)==digest,'Lab calibration changed: '+name)
    prep=read('api36-preparation.json')
    need(prep.get('scope')=='api36_x86_behavior_only' and prep.get('package')==PACKAGE and prep.get('target_sdk')==36 and prep.get('activity_back_dispatcher_bridge') is True and prep.get('navigation_visibility_experiment')=='api36_status_hidden_navigation_visible' and prep.get('arm64_certified') is False and prep.get('production_approved') is False and set(prep['native'])==NATIVE,'Wrong x86 preparation')
    plugin=read('safe-insets-preparation.json')
    need(plugin.get('scope')=='api36_safe_hud_experiment' and plugin.get('plugin')=='org.godotengine.plugin.v2.TarvokaSafeInsets' and plugin.get('class')=='com.godot.game.TarvokaSafeInsets' and plugin.get('production_approved') is False,'Wrong plugin preparation')
    return prep


def verify_apk(folder,prep):
    import audit_api36_manifest as manifest
    from admit_integrated_3d_package import A03,PREFIX,PCM,original_hashes
    def read(name):return upstream.parse((folder/name).read_bytes())
    music=read('ost43-pack.json'); sfx=read('sfx-pack.json'); a03=read('a03-distribution.json')
    originals=original_hashes(Path(__file__).resolve().parents[2]/'docs/OST43_MASTERS.sha256')
    tracks=music.get('tracks',[])
    need(music.get('count')==43 and music.get('bytes')==78513394 and len(tracks)==43 and {t['id']:t['sha256'] for t in tracks}==originals and set(music['apk_resources'])==set(originals),'Wrong lab original masters')
    need(sfx.get('count')==67 and sfx.get('loops')==18 and sfx.get('pcm_bytes')==3352912 and sfx.get('reference_comparison') is True and sfx.get('pcm_identity_sha256')==PCM and len(sfx['resources'])==67,'Wrong lab SFX identity')
    need(a03.get('status')=='a03_package_pass' and a03.get('android_runtime_tested') is False and a03.get('artistic_approval') is False and set(a03['compiled_resources'])==A03,'Wrong lab A03 receipt')
    with ZipFile(folder/APK) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and {'AndroidManifest.xml','classes.dex'}<=set(names),'Invalid lab APK inventory')
        need({n for n in names if n.startswith('lib/') and n.endswith('.so')}==NATIVE,'Lab contains unexpected architecture')
        for n,digest in prep['native'].items():
            need(upstream.sha(z.read(n))==digest,'Stock native bytes differ: '+n)
        need(manifest.audit(z.read('AndroidManifest.xml'))==read('binary-manifest.json'),'Binary manifest receipt differs')
        def member(n,row):
            info=z.getinfo(n)
            need(type(row['bytes']) is int and 0<info.file_size==row['bytes']<=16*1024*1024 and upstream.sha(z.read(info))==row['sha256'],'Lab package bytes differ: '+n)
        seen=set()
        for track,row in music['apk_resources'].items():
            n=row['member']
            need(re.fullmatch(r'assets/\.godot/imported/'+re.escape(track)+r'\.ogg-[0-9a-f]{32}\.oggvorbisstr',n) and n not in seen,'Wrong lab music remap')
            member(n,row); seen.add(n)
        need({n for n in names if any(n.startswith('assets/.godot/imported/'+t+'.ogg-') for t in originals) and n.endswith('.oggvorbisstr')}==seen,'Unexpected lab music inventory')
        need({n for n in names if n.startswith('assets/'+PREFIX) and n.endswith('.res')}=={'assets/'+n for n in sfx['resources']},'Unexpected lab SFX inventory')
        for n,row in sfx['resources'].items():
            need(re.fullmatch(re.escape(PREFIX)+r'[a-z0-9_]+\.res',n),'Wrong lab SFX remap')
            member('assets/'+n,row)
        for n,row in a03['compiled_resources'].items():member('assets/'+n,row)


def admit(run,jobs,artifacts,archive,output,run_id,head):
    a=metadata(run,jobs,artifacts,run_id,head)
    with upstream.checked_zip(archive,a) as z:
        names={i.filename for i in z.infolist() if not i.is_dir()}
        need(names==PAYLOAD|{'SHA256SUMS'},'Wrong lab payload roster')
        rows=checksums(upstream.bounded_read(z,'SHA256SUMS'))
        output.mkdir(parents=True,exist_ok=False)
        for n,expected in rows.items():
            target=output/n
            target.parent.mkdir(parents=True,exist_ok=True)
            with z.open(n) as src,target.open('xb') as dst:
                shutil.copyfileobj(src,dst,1024*1024)
            need(upstream.file_sha(target)==expected,'Lab payload checksum differs: '+n)
    prep=verify_receipts(output,head)
    verify_apk(output,prep)
    return {'schema':1,'status':'ADMITTED_INTEGRATED_API36_BUILD_ONLY','source_commit':upstream.SOURCE,'source_tree':upstream.TREE,'build_harness':head,'build_run':run_id,'archive_sha256':a['digest'].removeprefix('sha256:'),'archive_size':a['size_in_bytes'],'apk_sha256':rows[APK],'payload_sha256':rows,'emulator_runtime_approved':False,'physical_device_approved':False,'production_approved':False}
