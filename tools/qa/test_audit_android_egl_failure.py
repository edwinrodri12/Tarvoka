"""Synthetic evidence mutations, plus optional separate actual ZIP replay."""
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile
from PIL import Image

import audit_android_egl_failure as qa


def encode(value):
    return json.dumps(value).encode()


def pack(files):
    buffer=io.BytesIO()
    with ZipFile(buffer,'w') as z:
        for n,v in files.items(): z.writestr(n,v)
    return buffer.getvalue()


def png(color):
    buffer=io.BytesIO(); Image.new('RGB',(16,8),color).save(buffer,format='PNG')
    return buffer.getvalue()


def activity(component):
    return 'topResumedActivity=ActivityRecord{x u0 '+component+'} t9\n'


def window(value):
    return 'mCurrentFocus=Window{x u0 '+value+'}\n'


class FailureAuditTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        self.viewport=patch.object(qa,'VIEWPORT',(16,8));self.viewport.start();self.addCleanup(self.viewport.stop)

    def common(self):
        apk=b'fixture-apk';ref=encode({'after_first':{'turn':1}})
        return {'source_commit.txt':b'a'*40+b'\n','main-source.sha256':b'fixture-source\n',
                'apk.sha256':(qa.sha(apk)+'  '+qa.APK+'\n').encode(),'battle-reference.json':ref,
                'battle-reference.sha256':(qa.sha(ref)+'  battle-reference.json\n').encode()},apk

    def black(self):
        common,apk=self.common();build=dict(common,**{qa.APK:apk});run=dict(common)
        launcher=qa.LAUNCHER+'/.NexusLauncherActivity'
        sample=dict(pid='100',activities=activity(qa.COMPONENT),windows=window(qa.COMPONENT))
        start=dict(boot_completed='1',bootanim='stopped',game_pid='',windows=window(launcher))
        raw=encode({'turn':1});visible=png((12,34,56));black=png((0,0,0))
        run.update({'android/launcher.txt':qa.COMPONENT.encode(),'android/network-mode.txt':b'normal\n',
                    'android/background-activities.txt':activity(launcher).encode(),'android/first-auto.json':raw,'android/first-manual.json':raw,
                    'android/startup-preflight.json':encode(dict(broadcast_idle='All broadcast queues are idle!',samples=[start]*3)),
                    'android/battle-saved.png':visible,'android/focus-battle-saved-accepted.json':encode(sample),
                    'android/final-logcat.txt':b'W/GLThread( 100): eglSwapBuffers failed: EGL_BAD_SURFACE\n'})
        for name in ('initial','background','resume'):run['android/'+name+'-pid.txt']=b'100\n'
        for name,state in (('initial','COLD'),('resume','HOT')):
            run['android/'+name+'-launch.txt']=('Status: ok\nLaunchState: '+state+'\n').encode()
        rows=[]
        for i in (1,2):
            name=f'battle-saved-attempt-{i:02d}.png';run['android/'+name]=visible
            rows.append(dict(file=name,pid='100',status='READY',capture_sha256=qa.sha(visible),evidence={'sha256':qa.sha(visible)}))
        run['android/battle-saved-trace.json']=encode(rows);rows=[]
        for i in range(1,26):
            stem=f'battle-resumed-attempt-{i:02d}';name=stem+'.png';run['android/'+name]=black
            rows.append(dict(file=name,pid='100',status='REJECT',capture_sha256=qa.sha(black),reason='Blank'))
            for suffix in ('','-after'):run['android/focus-'+stem+suffix+'.json']=encode(sample)
        run['android/battle-resumed-trace.json']=encode(rows)
        return build,run

    def anr(self):
        common,_=self.common();build={n:common[n] for n in ('battle-reference.json','battle-reference.sha256')}
        control,patched=b'control',b'patched';build.update({'control.apk':control,'patched.apk':patched,
             'apks.sha256':(qa.sha(control)+'  control.apk\n'+qa.sha(patched)+'  patched.apk\n').encode(),
             'class-splice.json':encode({'status':'PASS'}),'variant-comparison.json':encode(dict(status='PASS',control_sha256=qa.sha(control),patched_sha256=qa.sha(patched)))})
        run={n:build[n] for n in qa.MATCHED+('battle-reference.json','battle-reference.sha256')}
        run.update({'variant.txt':b'control\n','exit-code.txt':b'1\n','final-activities.txt':activity(qa.COMPONENT).encode(),
                    'final-displays.txt':window('Application Not Responding: '+qa.LAUNCHER).encode(),
                    'final-events.txt':('I/am_anr  (  480): [0,1071,'+qa.LAUNCHER+',1,Input timeout]\n').encode()})
        return build,run

    def verify(self,files,kind='black-resume',digests=None):
        a,b=(pack(f) for f in files);p,q=self.root/'build.zip',self.root/'run.zip';p.write_bytes(a);q.write_bytes(b)
        return qa.audit(p,q,*(digests or (qa.sha(a),qa.sha(b))),kind,'a'*40)

    def test_black_classified_but_never_runtime_pass(self):
        r=self.verify(self.black());self.assertEqual(r['classification'],'SAME_PROCESS_BLACK_RESUME')
        self.assertEqual((r['runtime_status'],r['black_attempts'],r['unique_black_images'],r['focus_samples'],r['startup_samples']),('FAIL',25,1,50,3))
        self.assertTrue(r['classification_verified']);self.assertNotIn('status',r)

    def test_anr_classified_but_never_runtime_pass(self):
        r=self.verify(self.anr(),'launcher-anr');self.assertEqual((r['classification'],r['launcher_pid'],r['runtime_status']),('LAUNCHER_ANR_BEFORE_FIRST_FRAME','1071','FAIL'))

    def test_outer_digest_and_mixed_build_receipt_refused(self):
        with self.assertRaisesRegex(ValueError,'Archive SHA-256 mismatch'):self.verify(self.black(),digests=('0'*64,'0'*64))
        build,run=self.black();run['apk.sha256']=b'wrong'
        with self.assertRaisesRegex(ValueError,'Build/runtime receipt mismatch'):self.verify((build,run))

    def test_success_or_later_checkpoint_refused(self):
        for name in ('android/active-battle-receipt.json','android/battle-resumed.png','android/resume-auto.json'):
            build,run=self.black();run[name]=b'fixture'
            with self.subTest(name=name),self.assertRaises(ValueError):self.verify((build,run))

    def test_nonblack_rejected_frame_and_hash_mismatch(self):
        for change_hash in (False,True):
            build,run=self.black();raw=png((0,0,1));run['android/battle-resumed-attempt-01.png']=raw
            if change_hash:
                key='android/battle-resumed-trace.json';rows=json.loads(run[key]);rows[0]['capture_sha256']=qa.sha(raw);run[key]=encode(rows)
            with self.subTest(change_hash=change_hash),self.assertRaises(ValueError):self.verify((build,run))

    def test_missing_or_conflicting_focus(self):
        key='android/focus-battle-resumed-attempt-01-after.json'
        for change in ('missing','pid','foreign','blocked','ambiguous'):
            build,run=self.black();sample=json.loads(run[key])
            if change=='missing':del run[key]
            elif change=='pid':sample['pid']='101'
            elif change=='foreign':sample['activities']+=activity(qa.LAUNCHER+'/.Home')
            elif change=='blocked':sample['windows']=window('Application Not Responding: '+qa.PACKAGE)
            else:sample['windows']=window(qa.COMPONENT+' other.package/.Activity')
            if change!='missing':run[key]=encode(sample)
            with self.subTest(change=change),self.assertRaises((KeyError,ValueError)):self.verify((build,run))

    def test_pid_change_and_wrong_warning(self):
        for key,val in (('android/resume-pid.txt',b'101'),('android/final-logcat.txt',b'W/GLThread( 999): EGL_BAD_SURFACE')):
            build,run=self.black();run[key]=val
            with self.subTest(key=key),self.assertRaises(ValueError):self.verify((build,run))

    def test_trace_length_and_extra_capture_refused(self):
        build,run=self.black();key='android/battle-resumed-trace.json';run[key]=encode(json.loads(run[key])[:-1])
        with self.assertRaisesRegex(ValueError,'25 rejected'):self.verify((build,run))
        build,run=self.black();run['android/battle-resumed-attempt-26.png']=png((0,0,0))
        with self.assertRaisesRegex(ValueError,'Unexpected resume evidence'):self.verify((build,run))

    def test_saved_frame_and_initial_save_must_match(self):
        for key,val in (('android/battle-saved.png',png((0,0,0))),('android/first-manual.json',b'{"turn":2}')):
            build,run=self.black();run[key]=val
            with self.subTest(key=key),self.assertRaises(ValueError):self.verify((build,run))

    def test_startup_requires_stable_positive_receipts(self):
        for change in ('idle','focus','pid'):
            build,run=self.black();key='android/startup-preflight.json';v=json.loads(run[key])
            if change=='idle':v['broadcast_idle']='still waiting'
            elif change=='focus':v['samples'][1]['windows']=window(qa.LAUNCHER+'/.Other')
            else:v['samples'][1]['game_pid']='100'
            run[key]=encode(v)
            with self.subTest(change=change),self.assertRaises(ValueError):self.verify((build,run))

    def test_anr_requires_matching_foreground_and_event(self):
        for key,val in (('final-displays.txt',window(qa.COMPONENT).encode()),('final-events.txt',b'no event'),('final-activities.txt',activity(qa.LAUNCHER+'/.Home').encode())):
            build,run=self.anr();run[key]=val
            with self.subTest(key=key),self.assertRaises(ValueError):self.verify((build,run),'launcher-anr')

    def test_anr_cannot_hide_game_crash_or_frame(self):
        build,run=self.anr();run['final-events.txt']+=('I/am_anr ( 480): [0,100,'+qa.PACKAGE+',1,Input timeout]\n').encode()
        with self.assertRaisesRegex(ValueError,'Game crash/ANR'):self.verify((build,run),'launcher-anr')
        build,run=self.anr();run['android/launch-attempt-01.png']=png((0,0,0))
        with self.assertRaisesRegex(ValueError,'reached frame/input'):self.verify((build,run),'launcher-anr')


if __name__=='__main__':
    unittest.main()
