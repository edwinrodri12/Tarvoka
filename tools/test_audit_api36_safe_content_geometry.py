"""Host-only geometry replay fixtures; synthetic receipts never leave temp directory."""
import hashlib
import io
import json
import sys
import tempfile
import zipfile
from pathlib import Path

from PIL import Image
import audit_api36_safe_content_geometry as audit
from audit_api36_home_faction_row import archived_frame, ORIGINAL_SHA, ORIGINAL_FRAME


def zipped(path,files):
    with zipfile.ZipFile(path,'w',zipfile.ZIP_DEFLATED) as z:
        for name,raw in files.items():z.writestr(name,raw)
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fixtures(original):
    # Use real original reference, but all generated screenshots, log lines,
    # and APK metadata in this fixture are explicitly synthetic.
    ref=archived_frame(original,ORIGINAL_SHA,ORIGINAL_FRAME)
    from PIL import ImageDraw
    im=Image.fromarray(ref);tile=im.crop((0,960,2280,1080))
    ImageDraw.Draw(im).rectangle((0,850,2279,1079),fill=(0,0,0));im.paste(tile,(0,894))
    buf=io.BytesIO();im.save(buf,format='PNG');good=buf.getvalue()
    im=Image.fromarray(ref);ImageDraw.Draw(im).rectangle((0,1014,2279,1079),fill=(0,0,0))
    buf=io.BytesIO();im.save(buf,format='PNG');clipped=buf.getvalue()
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp);apkzip=root/'fixture-apk.zip';runtime=root/'fixture-runtime.zip'
        b=io.BytesIO()
        with zipfile.ZipFile(b,'w') as z:z.writestr('fixture.txt','NOT AN APK; host test only')
        fakeapk=b.getvalue();refbytes=b'{"fixture":true}'
        build={'source_commit.txt':(audit.HEAD+'\n').encode(),'main-source.sha256':b'host-only synthetic manifest\n',
               'apk.sha256':(audit.sha(fakeapk)+'  '+audit.APK+'\n').encode(),
               'pending-reference.sha256':(audit.sha(refbytes)+'  pending-reference.json\n').encode(),
               'pending-reference.json':refbytes,audit.APK:fakeapk}
        apksha=zipped(apkzip,build)
        pid='111'
        windows=('mCurrentFocus=Window{aabbcc u0 '+audit.COMPONENT+'}\n'
                 'mRotation=1 mDeferredRotationPauseCount=0\n'
                 'InsetsSource type=statusBars frame=[0,0][2280,66] visible=false sideHint=TOP\n'
                 'InsetsSource type=navigationBars frame=[0,1014][2280,1080] visible=true sideHint=BOTTOM\n')
        focus={'pid':pid,'activities':'mResumedActivity: '+audit.COMPONENT,'windows':windows}
        log='I/TARVOKA_SAFE_CONTENT_LAB( 111): root=0,0,2280,1080 insets=0,0,0,66 padding=0,0,0,66 children=1\n'
        bars=audit.foreground(json.dumps(focus).encode(),pid)[1]
        geometry=audit.geometry(log,pid)
        def run(fault=None):
            files={n:build[n] for n in ('source_commit.txt','main-source.sha256','apk.sha256','pending-reference.sha256')}
            if fault=='foreign_build':files['source_commit.txt']=b'foreign\n'
            r={'schema':1,'scope':'native_root_geometry_smoke_only','apk_sha256':audit.sha(fakeapk),'game_taps':0,'gesture_sent':False,
               'visual_safe_area_certified':False,'battle_certified':False,'production_approved':False,'hardware_certified':False}
            files['android/install.txt']=b'Success\n'
            files['android/background-activities.txt']=b'mResumedActivity: launcher/.Home\n'
            files['android/final-logcat.txt']=log.encode()
            for phase in ('initial','resume'):
                raw=clipped if fault=='clipped' and phase=='resume' else good
                f=dict(focus)
                if phase=='resume' and fault=='hidden_bar':f['windows']=windows.replace('visible=true','visible=false')
                if phase=='resume' and fault=='foreign_pid':f['pid']='222'
                p='android/'+phase
                files[p+'-focus.json']=json.dumps(f).encode();files[p+'-focus-after.json']=json.dumps(f).encode()
                files[p+'-launch.txt']=b'Status: ok\n'
                files[p+'-process-log.txt']=(log.replace('padding=0,0,0,66','padding=0,0,0,0') if phase=='resume' and fault=='unreserved' else log).encode()
                files[p+'.png']=raw
                r[phase]={'pid':pid,'geometry':geometry,'bars':bars,'png_sha256':audit.sha(raw) if fault!='frame_digest' or phase!='resume' else '0'*64}
            files['android/geometry-receipt.json']=json.dumps(r).encode()
            return audit.audit(runtime,apkzip,original,zipped(runtime,files),apksha)
        result=run();assert result['geometry_pass'] and result['home_faction_row_pass'] and result['same_process_resume']
        assert all(result[k] is False for k in ('battle_certified','gesture_certified','full_ui_certified','production_approved'))
        result=run('clipped');assert result['geometry_pass'] and not result['home_faction_row_pass']
        for fault,message in (('foreign_build','provenance mismatch'),('foreign_pid','Focus process mismatch'),('hidden_bar','navigationBars geometry'),('unreserved','Measured geometry mismatch'),('frame_digest','Screenshot digest mismatch')):
            try:run(fault)
            except ValueError as e:assert message in str(e),(fault,str(e))
            else:raise AssertionError('Accepted '+fault)
    return {'scope':'synthetic_host_only','tests':7,'runtime_certified':False,'production_approved':False}


if __name__=='__main__':
    print(json.dumps(fixtures(Path(sys.argv[1])),indent=2))
