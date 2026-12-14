#!/usr/bin/env python3
"""Synthetic host fixtures only; never certify actual Android interaction."""
import json
import os
from pathlib import Path
import tempfile
import unittest
from PIL import Image, ImageDraw
import audit_unified_audio_touch as audit
from android_unified_audio_touch import DEFAULTS, FIELDS, STEPS, PHYSICAL, PROTECTED, point


class UnifiedTouchReplay(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.root=Path(cls.tmp.name)
        cls.apk=cls.root/'apk'
        cls.reference=cls.root/'reference'
        cls.trial=cls.root/'trial'
        cls.images=cls.root/'images'
        for d in (cls.apk,cls.reference,cls.trial,cls.images):
            d.mkdir()
        cls.rects={'settings':[.08,.65,.32,.74],'sound':[.80,.10,.99,.18],
                   'back':[.90,.015,.99,.095],'apply':[.02,.63,.48,.70]}
        for i,key in enumerate(FIELDS):
            y=.25+i*.09
            cls.rects[key+'_slider']=[.10,y,.39,y+.065]
            cls.rects[key+'_label']=[.40,y,.46,y+.065]
        def put(name,data):
            (cls.trial/name).write_text(json.dumps(data))
        def focus(name,pid):
            put('focus-'+name+'.json',{'pid':pid,'activities':'mResumedActivity: ActivityRecord{qa '+audit.PKG+'/.Main}',
                'windows':'mCurrentFocus=Window{qa '+audit.PKG+'/.Main}'})
        def image(values):
            p=cls.images/('-'.join(map(str,values))+'.png')
            if not p.exists():
                im=Image.new('RGB',PHYSICAL,(8,12,16))
                draw=ImageDraw.Draw(im)
                for key,value in zip(FIELDS,values):
                    box=tuple(round(n*PHYSICAL[i%2]) for i,n in enumerate(cls.rects[key+'_label']))
                    draw.rectangle((box[0]+3,box[1]+3,box[2]-3,box[3]-3),fill=(value*2+10,210-value*2,60))
                im.save(p)
            return p
        def frame(name,values,pid):
            os.link(image(values),cls.trial/(name+'.png'))
            for edge in ('before','after'):
                focus(name+'-'+edge,pid)
        def config(values):
            return ('[audio]\nversion=2\n'+''.join(k+'='+str(v)+'\n' for k,v in zip(FIELDS,values))).encode()
        for folder in (cls.apk,cls.reference):
            (folder/'source-commit.txt').write_text(audit.SOURCE+'\n')
        apk=cls.apk/'TARVOKA-unified-audio-emulator.apk'
        apk.write_bytes(b'SYNTHETIC HOST FIXTURE ONLY')
        (cls.apk/'apk.sha256').write_text(audit.sha(apk)+'  '+apk.name+'\n')
        ref=cls.reference/'reference.json'
        ref.write_text(json.dumps({'schema':2,'canvas':[1520,720],'physical':list(PHYSICAL),'rects':cls.rects}))
        (cls.reference/'reference.sha256').write_text(audit.sha(ref)+'  reference.json\n')
        put('device.json',{'qemu':['1',''],'abis':'x86_64','sdk':'33','initial_packages':''})
        (cls.trial/'install.txt').write_text('Success\n')
        (cls.trial/'launcher.txt').write_text(audit.PKG+'/.Main')
        sample={'boot_completed':'1','bootanim':'stopped','game_pid':'','windows':'mCurrentFocus=Window{home}'}
        put('startup-preflight.json',{'broadcast_idle':'All broadcast queues are idle!','samples':[sample]*3})
        put('sound-startup-wait.json',[{'requested_seconds':60,'actual_seconds':120,'status':'returned','stdout':'All broadcast queues are idle!'}])
        for stage,pid in [('initial','100'),('cold','200')]:
            (cls.trial/(stage+'-pid.txt')).write_text(pid)
            (cls.trial/(stage+'-launch.txt')).write_text('Status: ok\n')
            (cls.trial/f'logcat-{pid}.txt').write_text('synthetic fixture\n')
        (cls.trial/'events.txt').write_text('synthetic fixture\n')
        previous=DEFAULTS
        values_by_stage={}
        for name,values in STEPS:
            values_by_stage[name+'-draft']=(previous,values)
            values_by_stage[name+'-apply']=(values,values)
            previous=values
        for stage,control in audit.EXPECTED_TAPS:
            pid='200' if stage.startswith('persisted-after-cold') else '100'
            put(stage+'-tap.json',{'control':control,'physical':list(point(cls.rects,control)),'pid':pid})
            before,after=values_by_stage.get(stage,(DEFAULTS,DEFAULTS) if stage.startswith('initial') else (STEPS[-1][1],)*2)
            frame(stage+'-pre',before,pid)
            frame(stage+'-post',after,pid)
        baseline={k:None for k in PROTECTED}
        baseline['tarvoka_autosave_v1.json']='a'*64
        for stage in ['baseline','open',*[s for k,_ in STEPS for s in (k+'-draft',k)],'cold']:
            put(stage+'-protected.json',baseline)
        config_hashes={}
        draft_hashes={}
        last=None
        for name,values in STEPS:
            old=last.read_bytes() if last else None
            draft_hashes[name]=audit.sha(last) if last else None
            put(name+'-draft-profile.json',{'present':last is not None,'sha256':draft_hashes[name]})
            if old is not None:
                (cls.trial/(name+'-draft.cfg')).write_bytes(old)
            focus(name+'-draft-config','100')
            last=cls.trial/(name+'.cfg')
            last.write_bytes(config(values))
            config_hashes[name]=audit.sha(last)
            focus(name+'-config','100')
        for stage,pid in [('persisted-before-cold','100'),('persisted-after-cold','200')]:
            (cls.trial/(stage+'.cfg')).write_bytes(last.read_bytes())
            focus(stage+'-config',pid)
        for stage,values,pid in [('initial',DEFAULTS,'100'),('persisted-before-cold',STEPS[-1][1],'100'),('persisted-after-cold',STEPS[-1][1],'200')]:
            for i in (1,2):
                frame(stage+'-sound-panel-'+str(i).zfill(2),values,pid)
        cls.receipt={'status':'PASS','apk_sha256':audit.sha(apk),'reference_sha256':audit.sha(ref),
                     'startup_sha256':audit.sha(cls.trial/'startup-preflight.json'),'original_pid':'100','cold_pid':'200',
                     'config_sha256':config_hashes,'draft_previous_sha256':draft_hashes,'persisted_levels':list(STEPS[-1][1]),
                     'cold_visual_delta':{k:0.0 for k in cls.rects if k.endswith(('_slider','_label'))},'protected':baseline,
                     'physical_device':False,'audio_output_tested':False}
        put('receipt.json',cls.receipt)

    def run_replay(self,receipt=None):
        return audit.replay(self.apk,self.reference,self.trial,receipt)

    def replace_and_reject(self,name,data,message):
        path=self.trial/name
        original=path.read_bytes()
        try:
            # Unlink hard-linked synthetic screenshots before replacing.
            path.unlink()
            path.write_bytes(data)
            with self.assertRaisesRegex(ValueError,message):
                self.run_replay()
        finally:
            path.unlink()
            path.write_bytes(original)

    def test_full_synthetic_contract(self):
        result=self.run_replay()
        self.assertEqual(result['status'],'PASS_IMMUTABLE_ANDROID_TOUCH_ONLY')
        self.assertEqual((result['taps'],result['validated_focus_samples'],result['persisted_steps'],result['draft_proofs'],result['protected_paths']),(23,122,8,8,15))
        self.assertFalse(result['physical_device'])
        self.assertFalse(result['audio_output_tested'])

    def test_alternate_exact_candidate_and_package_name(self):
        original=self.apk/audit.APK_NAME
        combined=self.apk/audit.COMBINED_APK_NAME
        sources=[self.apk/'source-commit.txt',self.reference/'source-commit.txt']
        digest=self.apk/'apk.sha256'
        saved=[p.read_bytes() for p in sources+[digest]]
        source='c'*40
        try:
            combined.write_bytes(original.read_bytes())
            for p in sources:
                p.write_text(source+'\n')
            digest.write_text(audit.sha(combined)+'  '+combined.name+'\n')
            result=audit.replay(self.apk,self.reference,self.trial,source=source,apk_name=combined.name)
            self.assertEqual(result['source_commit'],source)
            with self.assertRaisesRegex(ValueError,'wrong source'):
                audit.replay(self.apk,self.reference,self.trial,source='d'*40,apk_name=combined.name)
            with self.assertRaisesRegex(ValueError,'invalid APK name'):
                audit.replay(self.apk,self.reference,self.trial,source=source,apk_name='../other.apk')
            with self.assertRaisesRegex(ValueError,'APK receipt mismatch'):
                audit.replay(self.apk,self.reference,self.trial,source=source,apk_name=original.name)
        finally:
            for p,data in zip(sources+[digest],saved):
                p.write_bytes(data)
            combined.unlink(missing_ok=True)

    def test_draft_bytes_must_match_previous_commit(self):
        self.replace_and_reject('music_high-draft.cfg',b'altered bytes','draft changed previous committed bytes')

    def test_first_draft_must_not_create_profile(self):
        path=self.trial/'master_low-draft.cfg'
        try:
            path.write_bytes(b'unexpected profile')
            with self.assertRaisesRegex(ValueError,'draft presence mismatch'):
                self.run_replay()
        finally:
            path.unlink()

    def test_draft_must_visibly_change_selected_label(self):
        self.replace_and_reject('master_low-draft-post.png',(self.trial/'master_low-draft-pre.png').read_bytes(),'draft label never changed')

    def test_receipt_cannot_claim_physical_audio(self):
        changed=dict(self.receipt,physical_device=True)
        with self.assertRaisesRegex(ValueError,'incorrect scope'):
            self.run_replay(changed)

    def test_tap_inventory_must_match(self):
        path=self.trial/'unexpected-tap.json'
        try:
            path.write_text('{}')
            with self.assertRaisesRegex(ValueError,'tap inventory mismatch'):
                self.run_replay()
        finally:
            path.unlink()


if __name__=='__main__':
    unittest.main()
