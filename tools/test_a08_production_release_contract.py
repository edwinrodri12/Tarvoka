"""Test the actual production identity and menu against omitted/tampered inputs."""
import hashlib,html,os,re,tempfile,textwrap,unittest
from pathlib import Path
from review_a08_pck import inspect_pack,MODEL,FINISH,SIX_MODE_EXTRA
from test_review_a08_pck import fixture
ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
def section(start,end):
    assert WORKFLOW.count(start)==WORKFLOW.count(end)==1
    return textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])
IDENTITY=section('          bomber_source = Path(','          landing_adapter = Path(')
PRODUCTION=section("                                                  if b'_a08_production_requested' in wing_adapter:",'          required_nine = Path(')
MENU=section('          a08_modes = [','          viewer.write_text(page.replace(')
PAIRS=[('A08ProductionArt','a08_production_source_sha256'),('UnitModels3D','a08_factory_source_sha256'),('BastionStudioAdapter','a08_adapter_source_sha256')]
class ReleaseContract(unittest.TestCase):
    def setUp(self):
        self.info={}
        exec(IDENTITY,dict(Path=Path,hashlib=hashlib,re=re,os=os,info=self.info))
    def menu(self,info):
        ctx=dict(info=info,html=html,re=re,hashlib=hashlib);exec(MENU,ctx)
        return ctx['a08_menu']
    def test_real_production_identity(self):
        values=[self.info['a08_integral_coated_identity_sha256']]
        for stem,key in PAIRS:
            digest=hashlib.sha256((ROOT/'scripts/ui'/f'{stem}.gd').read_bytes()).hexdigest()
            self.assertEqual(self.info[key],digest);values.append(digest)
        self.assertEqual(self.info['a08_release'],'1.11.0')
        self.assertEqual(self.info['a08_production_identity_sha256'],hashlib.sha256(''.join(values).encode('ascii')).hexdigest())
        self.assertIn('Modelo final V1.11.0',self.menu(self.info))
        self.assertIn('data-a08-mode="base"',self.menu(self.info))
    def test_release_menu_rejects_missing_and_tampered_chain(self):
        for key in ['a08_release','a08_production_identity_sha256','a08_integral_coated_identity_sha256','a08_wing_coating_source_sha256','a08_integral_latches_identity_sha256','a08_integral_dorsal_identity_sha256','a08_integral_identity_sha256']+[k for _,k in PAIRS]:
            for v in (None,'0'*64):
                bad=dict(self.info)
                if v is None:bad.pop(key)
                else:bad[key]=v
                self.assertNotIn('Modelo final V1.11.0',self.menu(bad),key)
                self.assertNotIn('data-a08-mode="base"',self.menu(bad),key)
    def test_factory_and_facade_wiring(self):
        adapter=(ROOT/'scripts/ui/BastionStudioAdapter.gd').read_bytes()
        original=Path.cwd()
        with tempfile.TemporaryDirectory() as tmp:
            directory=Path(tmp)/'scripts/ui';directory.mkdir(parents=True)
            paths=[directory/'A08ProductionArt.gd',directory/'UnitModels3D.gd']
            for p in paths:p.write_bytes((ROOT/'scripts/ui'/p.name).read_bytes())
            try:
                os.chdir(tmp)
                def run(a=adapter):
                    info={'a08_integral_coated_identity_sha256':self.info['a08_integral_coated_identity_sha256']}
                    exec(PRODUCTION,dict(Path=Path,hashlib=hashlib,re=re,info=info,wing_adapter=a))
                    return info
                self.assertEqual(run()['a08_production_identity_sha256'],self.info['a08_production_identity_sha256'])
                for p in paths:
                    original_bytes=p.read_bytes();p.unlink()
                    with self.assertRaises(AssertionError):run()
                    p.write_bytes(b'wrong module')
                    with self.assertRaises(AssertionError):run()
                    p.write_bytes(original_bytes)
                with self.assertRaisesRegex(AssertionError,'Incomplete A08 production wiring'):run(adapter.replace(b'A08Production.evidence',b'BAD'))
            finally:os.chdir(original)
    def test_exact_60_resources(self):
        extra=(*SIX_MODE_EXTRA,'A08VentralServiceReview','A08VentralDetailStack','A08VentralReliefReview','A08AftVentralRailsReview','A08VentralSkinDetailReview','A08DorsalControlFairingsReview','A08ControlSurfaceSatinReview','A08ForwardProfilePrototype','A08NoseSeamPrototype','A08ConformalFinPanelsPrototype','A08CombinedAirframeSculpt','A08FinPanelFinishPrototype','A08MachinedAirframeReview','A08CanopyOpticalFinishPrototype','A08IntegralAirframeReview','A08DorsalSpineFinishPrototype','A08IntegralDorsalReview','A08WingLatchGeometryPrototype','A08IntegralLatchesReview','A08WingPanelCoatingPrototype','A08CoatedAirframeReview','A08ProductionArt','UnitModels3D')
        stems=(MODEL,FINISH)+extra
        self.assertEqual(len(inspect_pack(fixture(stems),True,extra)['resources']),60)
        for missing in extra[-4:]:
            with self.subTest(missing=missing),self.assertRaisesRegex(ValueError,'Missing packaged resource'):
                inspect_pack(fixture(tuple(s for s in stems if s!=missing)),True,extra)
if __name__=='__main__':unittest.main(verbosity=2)
