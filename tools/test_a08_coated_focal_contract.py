"""Fail-closed actual embedded coated review manifest/menu and PCK fixtures."""
import hashlib
import html
import os
from pathlib import Path
import re
import tempfile
import textwrap
import unittest
from unittest.mock import patch
from review_a08_pck import inspect_pack, MODEL, FINISH, SIX_MODE_EXTRA
from test_review_a08_pck import fixture

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
def section(start,end):
    assert WORKFLOW.count(start)==WORKFLOW.count(end)==1
    return textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])
IDENTITY=section('          bomber_source = Path(','          landing_adapter = Path(')
COAT=section("                                              if b'_a08_coated_requested' in wing_adapter:",'          required_nine = Path(')
MENU=section('          a08_modes = [','          viewer.write_text(page.replace(')
PAIRS=[('A08WingPanelCoatingPrototype','a08_wing_coating_source_sha256'),('A08CoatedAirframeReview','a08_coated_airframe_source_sha256')]
COATED='data-a08-integral-coated="integral-coated"'
LATCHES='data-a08-integral-latches="integral-latches"'

class CoatedContract(unittest.TestCase):
    def setUp(self):
        self.info={}
        with patch.dict(os.environ,{'TARVOKA_A08_COATED_FOCAL_REVIEW':'1'}):
            exec(IDENTITY,dict(Path=Path,hashlib=hashlib,re=re,os=os,info=self.info))
    def menu(self,info):
        ctx=dict(info=info,html=html,re=re)
        exec(MENU,ctx)
        return ctx['a08_menu']
    def test_exact_source_chain_and_menu(self):
        values=[self.info['a08_integral_latches_identity_sha256']]
        for stem,key in PAIRS:
            digest=hashlib.sha256((ROOT/'scripts/ui'/f'{stem}.gd').read_bytes()).hexdigest()
            self.assertEqual(self.info[key],digest)
            values.append(digest)
        self.assertEqual(self.info['a08_integral_coated_identity_sha256'],hashlib.sha256(''.join(values).encode('ascii')).hexdigest())
        self.assertIn(COATED,self.menu(self.info))
        self.assertIn(LATCHES,self.menu(self.info))
    def test_legacy_seven_mode_and_invalid_chain(self):
        for key in [k for _,k in PAIRS]+['a08_integral_coated','a08_integral_coated_identity_sha256']:
            for value in (None,'0'*64):
                bad=dict(self.info)
                if value is None:bad.pop(key)
                else:bad[key]=value
                self.assertNotIn(COATED,self.menu(bad),key)
                self.assertIn(LATCHES,self.menu(bad),key)
        for key in ('a08_integral_latches_identity_sha256','a08_integral_dorsal_identity_sha256','a08_integral_identity_sha256'):
            bad=dict(self.info);bad[key]='0'*64
            self.assertNotIn(COATED,self.menu(bad),key)
    def test_missing_component_marker_and_no_public_gate(self):
        adapter=(ROOT/'scripts/ui/BastionStudioAdapter.gd').read_bytes().replace(b'_a08_production_requested',b'not_production')
        original=Path.cwd()
        with tempfile.TemporaryDirectory() as temp:
            folder=Path(temp)/'scripts/ui';folder.mkdir(parents=True)
            paths=[]
            for stem,_ in PAIRS:
                path=folder/f'{stem}.gd';path.write_bytes((ROOT/'scripts/ui'/path.name).read_bytes());paths.append(path)
            try:
                os.chdir(temp)
                def run(a=adapter,permit=True):
                    info={'a08_integral_latches_identity_sha256':self.info['a08_integral_latches_identity_sha256']}
                    with patch.dict(os.environ,{'TARVOKA_A08_COATED_FOCAL_REVIEW':'1' if permit else '0'}):
                        exec(COAT,dict(Path=Path,hashlib=hashlib,re=re,os=os,info=info,wing_adapter=a))
                    return info
                self.assertEqual(run()['a08_integral_coated_identity_sha256'],self.info['a08_integral_coated_identity_sha256'])
                with self.assertRaisesRegex(AssertionError,'remains isolated'):run(permit=False)
                for path in paths:
                    original_bytes=path.read_bytes();path.unlink()
                    with self.assertRaisesRegex(AssertionError,'Missing A08 coating dependency'):run()
                    path.write_bytes(b'wrong module')
                    with self.assertRaisesRegex(AssertionError,'Missing A08 coating dependency'):run()
                    path.write_bytes(original_bytes)
                with self.assertRaisesRegex(AssertionError,'Incomplete A08 coated integration'):run(adapter.replace(b'A08CoatedAirframe.apply',b'BAD'))
                legacy=run(adapter.replace(b'_a08_coated_requested',b'not_coated'),permit=False)
                self.assertNotIn('a08_integral_coated',legacy)
            finally:os.chdir(original)
    def test_all_56_compiled_resources(self):
        extra=(*SIX_MODE_EXTRA,'A08VentralServiceReview','A08VentralDetailStack','A08VentralReliefReview','A08AftVentralRailsReview','A08VentralSkinDetailReview','A08DorsalControlFairingsReview','A08ControlSurfaceSatinReview','A08ForwardProfilePrototype','A08NoseSeamPrototype','A08ConformalFinPanelsPrototype','A08CombinedAirframeSculpt','A08FinPanelFinishPrototype','A08MachinedAirframeReview','A08CanopyOpticalFinishPrototype','A08IntegralAirframeReview','A08DorsalSpineFinishPrototype','A08IntegralDorsalReview','A08WingLatchGeometryPrototype','A08IntegralLatchesReview','A08WingPanelCoatingPrototype','A08CoatedAirframeReview')
        stems=(MODEL,FINISH)+extra
        self.assertEqual(len(inspect_pack(fixture(stems),True,extra)['resources']),56)
        for missing in extra[-2:]:
            with self.subTest(missing=missing),self.assertRaisesRegex(ValueError,'Missing packaged resource'):
                inspect_pack(fixture(tuple(s for s in stems if s!=missing)),True,extra)
        for corruption in ('header','md5','remap','bounds','encrypted','duplicate'):
            with self.subTest(corruption=corruption),self.assertRaises(ValueError):
                inspect_pack(fixture(stems,bad=corruption),True,extra)

if __name__=='__main__':unittest.main(verbosity=2)
