"""Exercise the real layered replay shell and fail-closed archive inventory."""
import hashlib,os,subprocess,tempfile,textwrap,unittest
from pathlib import Path
w=(Path(__file__).resolve().parents[1]/'.github/workflows/tarvoka-3d-pages.yml').read_text()
start='          (\n            cd /tmp/a08-tested\n'
end='          node /tmp/a08-tested/check-a08.cjs'
assert w.count(start)==w.count(end)==1
shell=textwrap.dedent(w[w.index(start):w.index(end)])
legacy=['check-a08.cjs','studio-version.json','check-ventral.cjs','ventral/receipt.json']
layer=['check_a08_shared_webgl.cjs','check_a08_ventral_webgl.cjs','layered-pck.json',
       'check_a08_nine_mode_webgl.cjs','nine/receipt.json','check_a08_ten_mode_webgl.cjs',
       'ten/receipt.json','check_a08_eleven_mode_webgl.cjs','eleven/receipt.json',
       'check_a08_twelve_mode_webgl.cjs','twelve/receipt.json']
profile=['check_a08_rounded_profile_webgl.cjs','profile/receipt.json']
integral=['check_a08_combined_sculpt_webgl.cjs','sculpt/receipt.json','check_a08_integral_webgl.cjs','integral/receipt.json']
class Replay(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory();self.root=Path(self.temp.name)
        self.env=dict(os.environ,EXPECTED_A08_VENTRAL_REVIEW='ventral-v1',
            EXPECTED_A08_RELIEF_REVIEW='relief-v1',EXPECTED_A08_AFT_REVIEW='aft-v1',
            EXPECTED_A08_SKIN_REVIEW='skin-v1',EXPECTED_A08_DORSAL_REVIEW='dorsal-v1',EXPECTED_A08_SATIN_REVIEW='satin-v1')
        for n in legacy+layer:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(n)
        self.sign(legacy+layer)
    def tearDown(self):self.temp.cleanup()
    def sign(self,names):
        p=self.root/'SHA256SUMS'
        p.write_text(''.join(hashlib.sha256((self.root/n).read_bytes()).hexdigest()+'  '+n+'\n' for n in names))
        self.env['EXPECTED_A08_REPLAY']=hashlib.sha256(p.read_bytes()).hexdigest()
    def gate(self):
        return subprocess.run(['bash','-euo','pipefail','-c',shell.replace('/tmp/a08-tested',str(self.root))],env=self.env,capture_output=True,text=True)
    def test_complete(self):
        r=self.gate();self.assertEqual(r.returncode,0,r.stderr)
    def test_each_tampered(self):
        for n in layer:
            p=self.root/n;old=p.read_bytes();p.write_bytes(old+b'x')
            self.assertNotEqual(self.gate().returncode,0,n);p.write_bytes(old)
    def test_each_omitted_from_signed_inventory(self):
        for n in layer:
            self.sign([x for x in legacy+layer if x!=n])
            self.assertNotEqual(self.gate().returncode,0,n)
    def test_no_upper_without_predecessor(self):
        for key in ('VENTRAL','RELIEF','AFT','SKIN','DORSAL'):
            k='EXPECTED_A08_'+key+'_REVIEW'
            old=self.env[k];self.env[k]=''
            self.assertNotEqual(self.gate().returncode,0,key)
            self.env[k]=old
    def test_exact_public_satin_receipt(self):
        # Execute the actual public tail with a stub for the external browser.
        # If the preceding receipt exists but the satin receipt does not, fail.
        start='          if [[ "${EXPECTED_A08_SATIN_REVIEW:-}" == satin-v1 ]]; then\n            node /tmp/a08-tested/check_a08_twelve_mode_webgl.cjs'
        end='\n      - name: Archive actual PUBLIC A08 desktop and mobile evidence'
        self.assertEqual(w.count(start),1)
        code=textwrap.dedent(w[w.index(start):w.index(end,w.index(start))])
        env=dict(self.env,A08_ELEVEN_EVIDENCE_DIR=str(self.root/'eleven'),
                 A08_TWELVE_EVIDENCE_DIR=str(self.root/'twelve'))
        def run():
            return subprocess.run(['bash','-euo','pipefail','-c','node(){ :; }\n'+code],env=env,capture_output=True,text=True)
        self.assertEqual(run().returncode,0)
        (self.root/'twelve/receipt.json').unlink()
        self.assertNotEqual(run().returncode,0)
    def profile_fixture(self):
        self.env['EXPECTED_A08_PROFILE_REVIEW']='rounded-v1'
        for n in profile:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(n)
        self.sign(legacy+layer+profile)
    def test_profile_signed_inventory(self):
        self.profile_fixture()
        self.assertEqual(self.gate().returncode,0)
        for n in profile:
            p=self.root/n;old=p.read_bytes();p.write_bytes(old+b'x')
            self.assertNotEqual(self.gate().returncode,0,n);p.write_bytes(old)
            self.sign([x for x in legacy+layer+profile if x!=n])
            self.assertNotEqual(self.gate().returncode,0,n)
            self.sign(legacy+layer+profile)
    def test_profile_requires_satin(self):
        self.profile_fixture()
        self.env['EXPECTED_A08_SATIN_REVIEW']=''
        self.assertNotEqual(self.gate().returncode,0)
    def test_exact_public_profile_receipt(self):
        self.profile_fixture()
        start='          if [[ "${EXPECTED_A08_PROFILE_REVIEW:-}" == rounded-v1 ]]; then\n            node /tmp/a08-tested/check_a08_rounded_profile_webgl.cjs'
        end='\n      - name: Archive actual PUBLIC A08 desktop and mobile evidence'
        self.assertEqual(w.count(start),1)
        code=textwrap.dedent(w[w.index(start):w.index(end,w.index(start))])
        env=dict(self.env,A08_PROFILE_EVIDENCE_DIR=str(self.root/'profile'))
        def run():
            return subprocess.run(['bash','-euo','pipefail','-c','node(){ :; }\n'+code],env=env,capture_output=True,text=True)
        self.assertEqual(run().returncode,0)
        (self.root/'profile/receipt.json').unlink()
        self.assertNotEqual(run().returncode,0)
    def integral_fixture(self):
        self.profile_fixture()
        self.env['EXPECTED_A08_INTEGRAL_REVIEW']='integral-v1'
        self.env['EXPECTED_A08_INTEGRAL_IDENTITY']='a'*64
        for n in integral:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(n)
        self.sign(legacy+layer+profile+integral)
    def test_integral_signed_inventory(self):
        self.integral_fixture()
        self.assertEqual(self.gate().returncode,0)
        for n in integral:
            p=self.root/n;old=p.read_bytes();p.write_bytes(old+b'x')
            self.assertNotEqual(self.gate().returncode,0,n);p.write_bytes(old)
            self.sign([x for x in legacy+layer+profile+integral if x!=n])
            self.assertNotEqual(self.gate().returncode,0,n)
            self.sign(legacy+layer+profile+integral)
    def test_integral_requires_profile_and_valid_identity(self):
        self.integral_fixture()
        for key in ('EXPECTED_A08_PROFILE_REVIEW','EXPECTED_A08_INTEGRAL_IDENTITY','EXPECTED_A08_SATIN_REVIEW'):
            original=self.env[key]
            self.env[key]=''
            self.assertNotEqual(self.gate().returncode,0,key)
            self.env[key]=original
        self.env['EXPECTED_A08_INTEGRAL_IDENTITY']='bad'
        self.assertNotEqual(self.gate().returncode,0)
    def test_exact_public_integral_receipts(self):
        self.integral_fixture()
        start='          if [[ "${EXPECTED_A08_INTEGRAL_REVIEW:-}" == integral-v1 ]]; then\n            node /tmp/a08-tested/check_a08_combined_sculpt_webgl.cjs'
        end='\n      - name: Archive actual PUBLIC A08 desktop and mobile evidence'
        self.assertEqual(w.count(start),1)
        code=textwrap.dedent(w[w.index(start):w.index(end,w.index(start))])
        env=dict(self.env,A08_SCULPT_EVIDENCE_DIR=str(self.root/'sculpt'),A08_INTEGRAL_EVIDENCE_DIR=str(self.root/'integral'))
        def run():
            return subprocess.run(['bash','-euo','pipefail','-c','node(){ :; }\n'+code],env=env,capture_output=True,text=True)
        self.assertEqual(run().returncode,0)
        for n in ('sculpt/receipt.json','integral/receipt.json'):
            p=self.root/n;old=p.read_bytes();p.unlink()
            self.assertNotEqual(run().returncode,0,n)
            p.write_bytes(old)
    def seven_fixture(self):
        self.integral_fixture()
        self.env.update(EXPECTED_A08_INTEGRAL_DORSAL_REVIEW='dorsal-integral-v1',EXPECTED_A08_DORSAL_INTEGRAL_IDENTITY='b'*64,EXPECTED_A08_INTEGRAL_LATCHES_REVIEW='latches-integral-v1',EXPECTED_A08_LATCHES_IDENTITY='c'*64)
        extra=['check_a08_integral_dorsal_webgl.cjs','integral-dorsal/receipt.json','check_a08_integral_latches_webgl.cjs','integral-latches/receipt.json']
        for n in extra:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(n)
        self.sign(legacy+layer+profile+integral+extra)
        return extra
    def test_seven_layer_signed_inventory(self):
        extra=self.seven_fixture()
        all_files=legacy+layer+profile+integral+extra
        self.assertEqual(self.gate().returncode,0)
        for n in extra:
            p=self.root/n;old=p.read_bytes();p.write_bytes(old+b'x')
            self.assertNotEqual(self.gate().returncode,0,n);p.write_bytes(old)
            self.sign([x for x in all_files if x!=n])
            self.assertNotEqual(self.gate().returncode,0,n)
            self.sign(all_files)
    def test_seven_layer_predecessors(self):
        self.seven_fixture()
        for key in ('EXPECTED_A08_INTEGRAL_REVIEW','EXPECTED_A08_INTEGRAL_DORSAL_REVIEW','EXPECTED_A08_DORSAL_INTEGRAL_IDENTITY','EXPECTED_A08_LATCHES_IDENTITY'):
            old=self.env[key];self.env[key]=''
            self.assertNotEqual(self.gate().returncode,0,key)
            self.env[key]=old
    def test_seven_layer_public_receipts(self):
        self.seven_fixture()
        start='          if [[ "${EXPECTED_A08_INTEGRAL_DORSAL_REVIEW:-}" == dorsal-integral-v1 ]]; then\n            node /tmp/a08-tested/check_a08_integral_dorsal_webgl.cjs'
        end='\n      - name: Archive actual PUBLIC A08 desktop and mobile evidence'
        self.assertEqual(w.count(start),1)
        code=textwrap.dedent(w[w.index(start):w.index(end,w.index(start))])
        env=dict(self.env,A08_DORSAL_INTEGRAL_EVIDENCE_DIR=str(self.root/'integral-dorsal'),A08_LATCHES_INTEGRAL_EVIDENCE_DIR=str(self.root/'integral-latches'))
        def run():
            return subprocess.run(['bash','-euo','pipefail','-c','node(){ :; }\n'+code],env=env,capture_output=True,text=True)
        self.assertEqual(run().returncode,0)
        for n in ('integral-dorsal/receipt.json','integral-latches/receipt.json'):
            p=self.root/n;old=p.read_bytes();p.unlink()
            self.assertNotEqual(run().returncode,0,n);p.write_bytes(old)
    def test_eleven_compatible(self):
        self.sign(legacy+layer[:-2])
        self.env['EXPECTED_A08_SATIN_REVIEW']=''
        self.assertEqual(self.gate().returncode,0)
    def test_legacy(self):
        self.sign(legacy)
        for k in ('RELIEF','AFT','SKIN','DORSAL','SATIN'):self.env['EXPECTED_A08_'+k+'_REVIEW']=''
        self.assertEqual(self.gate().returncode,0)
    def production_fixture(self):
        previous=self.seven_fixture()
        self.env.update(EXPECTED_A08_RELEASE='1.11.0',EXPECTED_A08_INTEGRAL_COATED_REVIEW='coated-integral-v1',EXPECTED_A08_COATED_IDENTITY='d'*64,EXPECTED_A08_PRODUCTION_IDENTITY='e'*64)
        extra=['check_a08_production_webgl.cjs','production/receipt.json']
        for n in extra:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(n)
        names=legacy+layer+profile+integral+previous+extra
        self.sign(names)
        return names,extra
    def test_production_signed_inventory_and_identity(self):
        names,extra=self.production_fixture()
        self.assertEqual(self.gate().returncode,0,self.gate().stderr)
        for n in extra:
            p=self.root/n;old=p.read_bytes();p.write_bytes(old+b'x')
            self.assertNotEqual(self.gate().returncode,0,n);p.write_bytes(old)
            self.sign([x for x in names if x!=n])
            self.assertNotEqual(self.gate().returncode,0,n)
            self.sign(names)
        for key in ('EXPECTED_A08_INTEGRAL_COATED_REVIEW','EXPECTED_A08_COATED_IDENTITY','EXPECTED_A08_PRODUCTION_IDENTITY','EXPECTED_A08_INTEGRAL_LATCHES_REVIEW'):
            old=self.env[key];self.env[key]=''
            self.assertNotEqual(self.gate().returncode,0,key);self.env[key]=old
    def test_production_public_receipt_required(self):
        self.production_fixture()
        start='          if [[ "${EXPECTED_A08_RELEASE:-}" == 1.11.0 ]]; then\n            node /tmp/a08-tested/check_a08_production_webgl.cjs'
        end='\n      - name: Archive actual PUBLIC A08 desktop and mobile evidence'
        self.assertEqual(w.count(start),1)
        code=textwrap.dedent(w[w.index(start):w.index(end,w.index(start))])
        env=dict(self.env,A08_PRODUCTION_EVIDENCE_DIR=str(self.root/'production'))
        def run():return subprocess.run(['bash','-euo','pipefail','-c','node(){ :; }\n'+code],env=env,capture_output=True,text=True)
        self.assertEqual(run().returncode,0)
        (self.root/'production/receipt.json').unlink()
        self.assertNotEqual(run().returncode,0)

if __name__=='__main__':unittest.main()
