#!/usr/bin/env python3
"""Host integration of real pinned ARM64 ELF and Java bytes in a minimal fixture.

The container ZIP is synthetic, not an official Godot template or compiled AAB.
No Gradle, device runtime, signing or production qualification is implied.
"""
import argparse
import hashlib
import json
import tempfile
from pathlib import Path
import zipfile

import prepare_arm64_safe_ui_template as prep
from install_android_safe_insets_lab import install
from test_prepare_arm64_safe_ui_template import MANIFEST, ACTIVITY

NATIVE_ARCHIVE = '0dc5ef2ab44a3380a4e0a48e636df27f61b99d0a7abcdb575bfcdc1e042326be'
ADAPTER = 'dd74916ebed2580ab1c16d930f085286424bd43573be70ab01c97e3300caf607'
PINS = {'libgodot_android.so':prep.GODOT_PIN,'libc++_shared.so':prep.LIBC_PIN}


def require(ok, why):
    if not ok:
        raise ValueError(why)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write(z, name, raw):
    info=zipfile.ZipInfo(name, (2026,12,14,0,0,0))
    info.compress_type=zipfile.ZIP_STORED
    z.writestr(info,raw)


def audit(native_archive, adapter_path):
    require(prep.digest(native_archive)==NATIVE_ARCHIVE,'Wrong native archive')
    source=adapter_path.read_bytes()
    require(sha(source)==ADAPTER,'Wrong exact API35 adapter')
    with zipfile.ZipFile(native_archive) as z:
        require(len(z.namelist())==2 and set(z.namelist())==set(PINS) and z.testzip() is None,'Wrong native inventory')
        native={n:z.read(n) for n in sorted(PINS)}
    require({n:sha(raw) for n,raw in native.items()}==PINS,'Wrong native ELF bytes')
    with tempfile.TemporaryDirectory(prefix='tarvoka-arm64-real-inputs-') as tmp:
        root=Path(tmp)
        rows={}
        for mode in ('exact','modified_libc'):
            project=root/mode/'game';project.mkdir(parents=True)
            out=project.parent/'evidence';out.mkdir()
            java=project/'tools/android/TarvokaSafeInsets.java';java.parent.mkdir(parents=True)
            java.write_bytes(source)
            preset=project/'export_presets.cfg';preset.write_bytes(b'fixture preset unchanged\n')
            aar=project.parent/'release.aar'
            with zipfile.ZipFile(aar,'w') as z:
                for n,raw in native.items():
                    if mode=='modified_libc' and n=='libc++_shared.so':
                        raw=bytes([raw[0]^1])+raw[1:]
                    write(z,'jni/arm64-v8a/'+n,raw)
            template=project.parent/'fixture.zip'
            with zipfile.ZipFile(template,'w') as z:
                write(z,prep.RELEASE,aar.read_bytes())
                write(z,prep.DEBUG,b'fixture debug AAR')
                write(z,'AndroidManifest.xml',MANIFEST)
                write(z,'src/com/godot/game/GodotApp.java',ACTIVITY)
                write(z,'config.gradle',b'fixture config')
                write(z,'gradlew',b'#!/bin/sh\n')
            receipt={'status':'PASS','native_pins':dict(PINS),'prepared_sha256':prep.digest(template)}
            if mode=='modified_libc':
                try:
                    prep.prepare(project,template,receipt,out,install)
                except ValueError as error:
                    require(str(error)=='Prepared ARM64 native bytes differ','Unexpected rejection: '+str(error))
                else:
                    raise ValueError('Modified real ELF accepted')
                require(not (project/'android').exists() and not (out/'safe-insets.json').exists(),'Failed preparation leaked output')
                rows[mode]={'rejected':True,'rollback':True}
                continue
            report=prep.prepare(project,template,receipt,out,install)
            build=project/'android/build'
            require(report['status']=='PASS' and report['production_approved'] is False and report['runtime_certified'] is False,'Wrong preparation status')
            require(prep.digest(build/prep.RELEASE)==prep.digest(aar),'Release AAR changed')
            require((build/prep.DEBUG).read_bytes()==b'fixture debug AAR','Debug AAR changed')
            require((build/'src/com/godot/game/TarvokaSafeInsets.java').read_bytes()==source,'Installed adapter differs')
            require(json.loads((out/'safe-insets.json').read_text())['source_sha256']==ADAPTER,'Wrong adapter receipt')
            require((build/'AndroidManifest.xml').read_text().count('org.godotengine.plugin.v2.TarvokaSafeInsets')==1,'Wrong plugin registration')
            require('android:enableOnBackInvokedCallback="true"' in (build/'AndroidManifest.xml').read_text(),'Missing Back flag')
            require(preset.read_bytes()==b'fixture preset unchanged\n','Tracked preset changed')
            rows[mode]={'status':'PASS','release_aar_sha256':prep.digest(aar),'adapter_sha256':ADAPTER,'template_sha256':prep.digest(template),'native_bytes_preserved':True,'preset_preserved':True}
    return {'status':'PASS','scope':'real pinned native and adapter bytes inside a synthetic minimal template; no Android build or runtime','native_archive_sha256':NATIVE_ARCHIVE,'native_pins':PINS,'cases':rows,'production_approved':False,'runtime_certified':False}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('native_archive',type=Path)
    p.add_argument('--adapter',type=Path,default=Path(__file__).resolve().parents[1]/'android/TarvokaSafeInsets.java')
    a=p.parse_args()
    print(json.dumps(audit(a.native_archive,a.adapter),indent=2))
