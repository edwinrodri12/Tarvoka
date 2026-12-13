"""Static checks of the combined body gate and its pre/post source binding."""
import ast,copy,re,subprocess,unittest
from pathlib import Path
import yaml
ROOT=Path(__file__).resolve().parents[1]
FILE=ROOT/'.github/workflows/tarvoka-3d-pages.yml'
def require(ok,msg):
    if not ok:raise ValueError(msg)
def verify(workflow,shared,public,gate):
    for event in ('push','pull_request'):
        paths=workflow['on'][event]['paths']
        require(all(x in paths for x in ('scripts/ui/InfantryGuardSoleSurfaceReview.gd','scripts/ui/InfantryGuardEquipmentShellReview.gd','tools/run_guard_combined_body_gate.sh','tools/check_guard_combined_body_finishes_webgl.cjs','tools/review_guard_combined_body_finishes_webgl.py')),'body triggers')
    build=workflow['jobs']['build']['steps']
    source=next(x['run'] for x in build if 'copy_infantry_dependency BastionStudioAdapter.gd InfantryGuardShoulderPanelReview.gd' in x.get('run',''))
    require(all('copy_infantry_dependency BastionStudioAdapter.gd InfantryGuard'+name+'Review.gd' in source for name in ('SoleSurface','EquipmentShell')),'body overlay')
    require('guard_body_gate_sha256' in ''.join(x.get('run','') for x in build),'body gate manifest')
    require("github.event_name != 'pull_request'" in workflow['jobs']['deploy']['if'],'preview deploy')
    for script,mode in ((shared,'shared'),(public,'public')):
        require('guard_(sole_surface|equipment_shell)_sha256' in script and 'guard_body_gate_sha256' in script and 'run_guard_combined_body_gate.sh" '+mode in script,'body gate dispatch')
        require(script.index('guard_body_gate_sha256')<script.index('run_guard_combined_body_gate.sh" '+mode),'body gate execution before binding')
    require('body-independent-audit.json' in gate and 'pre[\'packed_scripts\']==r[\'packed_scripts\']' in gate,'public proof equality')
    require('guard_studio_sha256' in gate and 'guard_equipment_shell_sha256' in gate and 'guard_sole_surface_sha256' in gate,'trusted sources')
    require('PASS GUARD COMBINED BODY FINISHES REAL WEBGL POINTER' in gate and "--source-root" in gate and "r['frames']==18" in gate and "==40" in gate,'actual browser proof')
    require('cp "$out/independent-audit.json" "$replay/body-independent-audit.json"' in gate,'archived proof')
    for script in (shared,public,gate):
        require(subprocess.run(['bash','-n'],input=script,text=True,capture_output=True).returncode==0,'shell syntax')
        for code in re.findall(r"<<'PY'\n(.*?)\nPY",script,re.S):ast.parse(code)
    return True
class CombinedBodySharedContract(unittest.TestCase):
    def setUp(self):
        self.doc=yaml.load(FILE.read_text(),Loader=yaml.BaseLoader)
        self.s=(ROOT/'tools/run_guard_shoulder_shared.sh').read_text()
        self.p=(ROOT/'tools/run_guard_shoulder_public.sh').read_text()
        self.g=(ROOT/'tools/run_guard_combined_body_gate.sh').read_text()
    def test_valid(self):self.assertTrue(verify(self.doc,self.s,self.p,self.g))
    def test_no_dispatch(self):
        with self.assertRaisesRegex(ValueError,'dispatch'):verify(self.doc,self.s.replace('guard_body_gate_sha256','unbound'),self.p,self.g)
    def test_no_public_proof(self):
        with self.assertRaisesRegex(ValueError,'public proof equality'):verify(self.doc,self.s,self.p,self.g.replace("pre['packed_scripts']==r['packed_scripts']",'True'))
    def test_no_source_binding(self):
        with self.assertRaisesRegex(ValueError,'trusted sources'):verify(self.doc,self.s,self.p,self.g.replace('guard_studio_sha256','unbound'))
    def test_incomplete_pck(self):
        with self.assertRaisesRegex(ValueError,'actual browser proof'):verify(self.doc,self.s,self.p,self.g.replace('==40','==36'))
if __name__=='__main__':unittest.main()
