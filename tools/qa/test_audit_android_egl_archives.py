"""Synthetic matched EGL archives; no emulator or rendering claims."""
import io
import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from audit_android_egl_archives import audit, sha, DEX, SIGNATURES, FRAMES, NETWORK_ORDER, CHECKPOINTS


def dump(value):
    return json.dumps(value).encode()


def pack(files):
    buffer = io.BytesIO()
    with ZipFile(buffer,'w') as z:
        for name,data in files.items():
            z.writestr(name,data)
    return buffer.getvalue()


class ArchiveTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def fixture(self):
        a = {n:b'fixture' for n in SIGNATURES | {DEX,'classes.dex','classes3.dex','classes4.dex',
             'AndroidManifest.xml','lib/x86_64/libgodot_android.so','assets/project.binary'}}
        b = dict(a, **{DEX:b'changed'})
        return self.build_runtime(a,b)

    def build_runtime(self,a,b):
        apks = {'control':pack(a),'patched':pack(b)}
        hashes = {k:sha(v) for k,v in apks.items()}
        ref = {k:{'turn':i} for i,k in enumerate(('after_first','after_second','after_third'),1)}
        build = {k+'.apk':v for k,v in apks.items()}
        build.update({'apks.sha256':('\n'.join(hashes[k]+'  '+k+'.apk' for k in ('control','patched'))+'\n').encode(),
            'battle-reference.json':dump(ref),'variant-comparison.json':dump(dict(status='PASS',target_dex=DEX,unchanged_other_dex=3,**{k+'_sha256':v for k,v in hashes.items()})),
            'class-splice.json':dump(dict(status='PASS',target_dex=DEX,unchanged_other_dex=3,control_target_sha256=sha(a[DEX]),patched_target_sha256=sha(b[DEX])))})
        build['battle-reference.sha256'] = (sha(build['battle-reference.json'])+'  battle-reference.json\n').encode()
        run = {n:v for n,v in build.items() if not n.endswith('.apk')}
        run.update({'variant.txt':b'patched\n','exit-code.txt':b'0\n','android/network-mode.txt':b'offline\n',
            'android/device-sdk.txt':b'33\n','android/device-qemu.txt':b'1\n','android/device-abis.txt':b'x86_64,x86\n',
            'android/final-logcat.txt':b'W/GLThread( 100): eglSwapBuffers failed: EGL_BAD_SURFACE\nI/TARVOKA_EGL_QA( 100): renew surface generation 2\n'})
        saves = {}
        for key,name,state in (('first','first-auto','after_first'),('manual','first-manual','after_first'),('second','second-auto','after_second'),('third','third-auto','after_third')):
            raw=dump(ref[state]);run['android/'+name+'.json']=raw;saves[key]=sha(raw)
        checkpoints = {}
        for key,source in CHECKPOINTS.items():
            raw = next(v for n,v in run.items() if n.endswith('.json') and sha(v)==saves[source])
            run['android/'+key+'.json']=raw;checkpoints[key]=sha(raw)
        snapshots = {}
        for name in NETWORK_ORDER:
            raw=dump(dict(airplane='enabled',wifi='0',connectivity='Active default network: none\n'))
            run['android/network-'+name+'.json']=raw;snapshots[name]=sha(raw)
        for stage in FRAMES:
            rows=[]
            for i in (1,2):
                name=f'{stage}-attempt-{i:02d}.png';raw=(stage+str(i)).encode()
                run['android/'+name]=raw
                rows.append(dict(file=name,pid='200' if stage in FRAMES[-3:] else '100',status='READY',evidence=dict(sha256=sha(raw),width=2280,height=1080)))
            run['android/'+stage+'.png']=raw;run['android/'+stage+'-trace.json']=dump(rows)
        run['android/active-battle-receipt.json']=dump(dict(schema=3,status='PASS',physical_phone=False,apk_sha256=hashes['patched'],original_pid='100',cold_pid='200',saves=saves,checkpoints=checkpoints,network=dict(mode='offline',snapshots=snapshots)))
        return build,run

    def verify(self,build,run,digests=None,variant='patched',**kwargs):
        a,b=pack(build),pack(run);p,q=self.root/'build.zip',self.root/'run.zip';p.write_bytes(a);q.write_bytes(b)
        return audit(p,q,*(digests or (sha(a),sha(b))),variant,**kwargs)

    def test_valid(self):
        result=self.verify(*self.fixture())
        self.assertEqual((result['offline_snapshots'],result['frame_attempts'],result['save_receipts']),(47,20,10))
        self.assertTrue(result['renewal_after_warning'])

    def test_digest_variant_exit_and_receipts(self):
        build,run=self.fixture()
        with self.assertRaises(ValueError):self.verify(build,run,('0'*64,'0'*64))
        with self.assertRaises(ValueError):self.verify(build,run,variant='control')
        for name,value in (('exit-code.txt',b'1'),('class-splice.json',b'{}'),('apks.sha256',b'fake')):
            with self.subTest(name=name),self.assertRaises(ValueError):self.verify(build,dict(run,**{name:value}))

    def test_unexpected_apk_difference(self):
        a={n:b'fixture' for n in SIGNATURES|{DEX,'classes.dex','classes3.dex','classes4.dex','AndroidManifest.xml','lib/x86_64/libgodot_android.so','assets/project.binary'}}
        b=dict(a,**{DEX:b'changed','assets/project.binary':b'other'})
        with self.assertRaisesRegex(ValueError,'Unexpected matched APK differences'):self.verify(*self.build_runtime(a,b))

    def test_save_corruption(self):
        for name in ('first-auto','cold-auto','third-manual'):
            build,run=self.fixture();run['android/'+name+'.json']=b'{}'
            with self.subTest(name=name),self.assertRaises(ValueError):self.verify(build,run)

    def test_network_missing_and_connected(self):
        build,run=self.fixture();key='android/network-final.json';del run[key]
        with self.assertRaisesRegex(ValueError,'Network inventory'):self.verify(build,run)
        build,run=self.fixture();raw=dump(dict(airplane='enabled',wifi='0',connectivity='Active default network: 1\n'));run[key]=raw
        receipt=json.loads(run['android/active-battle-receipt.json']);receipt['network']['snapshots']['final']=sha(raw);run['android/active-battle-receipt.json']=dump(receipt)
        with self.assertRaisesRegex(ValueError,'Invalid offline receipt'):self.verify(build,run)

    def preflight(self, connected=True):
        return dump(dict(airplane='enabled',wifi='0',connectivity='Active default network: '+('100' if connected else 'none')+'\n'))

    def test_preflight_rejections_kept_separate(self):
        build,run=self.fixture()
        self.assertEqual(self.verify(build,run)['offline_preflight_rejections'],0)
        for i in range(1,30):
            run[f'android/network-preflight-reject-{i:02d}.json']=self.preflight()
        result=self.verify(build,run)
        self.assertEqual(result['offline_preflight_rejections'],29)
        self.assertEqual(result['offline_snapshots'],47)

    def test_preflight_inventory_gap_limit_and_unknown(self):
        for names in (['android/network-preflight-reject-02.json'],
                      ['android/network-preflight-reject-1.json'],
                      ['android/network-unexpected.json'],
                      [f'android/network-preflight-reject-{i:02d}.json' for i in range(1,31)]):
            build,run=self.fixture();run.update({n:self.preflight() for n in names})
            with self.subTest(names=names),self.assertRaisesRegex(ValueError,'Network inventory'):
                self.verify(build,run)

    def test_preflight_false_rejection_and_malformed(self):
        for raw in (self.preflight(False),b'{}',b'[]',b'{"airplane":"enabled","wifi":0,"connectivity":"Active default network: 100"}'):
            build,run=self.fixture();run['android/network-preflight-reject-01.json']=raw
            with self.subTest(raw=raw),self.assertRaises(ValueError):self.verify(build,run)

    def test_preflight_cannot_replace_positive_boundary(self):
        build,run=self.fixture();run['android/network-preflight-reject-01.json']=self.preflight()
        del run['android/network-before-launch.json']
        with self.assertRaisesRegex(ValueError,'Network inventory'):self.verify(build,run)

    def test_network_order_and_fields(self):
        build,run=self.fixture();key='android/active-battle-receipt.json';r=json.loads(run[key])
        r['network']['snapshots']=dict(reversed(list(r['network']['snapshots'].items())));run[key]=dump(r)
        with self.assertRaisesRegex(ValueError,'Network inventory/order'):self.verify(build,run)
        build,run=self.fixture();raw=dump(dict(airplane='enabled',wifi='0',connectivity='Active default network: none\n',extra='unexpected'))
        run['android/network-final.json']=raw;r=json.loads(run[key]);r['network']['snapshots']['final']=sha(raw);run[key]=dump(r)
        with self.assertRaisesRegex(ValueError,'Invalid network evidence'):self.verify(build,run)

    def normal_fixture(self):
        build,run=self.fixture();key='android/active-battle-receipt.json';r=json.loads(run[key])
        r['network']={'mode':'normal','snapshots':{}};run[key]=dump(r);run['android/network-mode.txt']=b'normal\n'
        for name in list(run):
            if name.startswith('android/network-') and name.endswith('.json'):
                del run[name]
        return build,run

    def test_normal_mode_explicit_no_offline_claim(self):
        build,run=self.normal_fixture()
        with self.assertRaisesRegex(ValueError,'Wrong network mode'):self.verify(build,run)
        result=self.verify(build,run,network_mode='normal')
        self.assertEqual(result['network_mode'],'normal')
        self.assertEqual(result['network_scope'],'Normal mode; connectivity not measured')
        self.assertEqual((result['offline_snapshots'],result['offline_preflight_rejections']),(0,0))
        self.assertEqual(result['save_receipts'],10)

    def test_normal_rejects_preflight_and_offline_files(self):
        for name in ('android/network-preflight-reject-01.json','android/network-before-launch.json','android/network-extra.json'):
            build,run=self.normal_fixture();run[name]=self.preflight()
            with self.subTest(name=name),self.assertRaisesRegex(ValueError,'Unexpected normal-mode'):
                self.verify(build,run,network_mode='normal')

    def test_normal_rejects_inconsistent_network_receipt(self):
        for network in ({'mode':'offline','snapshots':{}},{'mode':'normal','snapshots':{'final':'a'*64}},
                        {'mode':'normal','snapshots':{},'extra':True}):
            build,run=self.normal_fixture();key='android/active-battle-receipt.json';r=json.loads(run[key]);r['network']=network;run[key]=dump(r)
            with self.subTest(network=network),self.assertRaises(ValueError):self.verify(build,run,network_mode='normal')

    def test_frame_hash_pid_and_final(self):
        for name,value in (('android/battle-resumed-attempt-01.png',b'changed'),('android/battle-resumed.png',b'changed')):
            build,run=self.fixture();run[name]=value
            with self.subTest(name=name),self.assertRaises(ValueError):self.verify(build,run)
        build,run=self.fixture();key='android/battle-resumed-trace.json';rows=json.loads(run[key]);rows[0]['pid']='999';run[key]=dump(rows)
        with self.assertRaisesRegex(ValueError,'Frame identity'):self.verify(build,run)

    def test_renewal_not_attributed_to_wrong_pid_or_order(self):
        for log in (b'I/TARVOKA_EGL_QA( 999): renew surface generation 2\nW/GLThread( 100): EGL_BAD_SURFACE\n', b'I/TARVOKA_EGL_QA( 100): renew surface generation 2\nW/GLThread( 100): EGL_BAD_SURFACE\n'):
            build,run=self.fixture();run['android/final-logcat.txt']=log
            self.assertFalse(self.verify(build,run)['renewal_after_warning'])


if __name__ == '__main__':
    unittest.main()
