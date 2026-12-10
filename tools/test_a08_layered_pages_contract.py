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
    def test_eleven_compatible(self):
        self.sign(legacy+layer[:-2])
        self.env['EXPECTED_A08_SATIN_REVIEW']=''
        self.assertEqual(self.gate().returncode,0)
    def test_legacy(self):
        self.sign(legacy)
        for k in ('RELIEF','AFT','SKIN','DORSAL','SATIN'):self.env['EXPECTED_A08_'+k+'_REVIEW']=''
        self.assertEqual(self.gate().returncode,0)
if __name__=='__main__':unittest.main()
