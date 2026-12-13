"""Fail-closed fixtures for the actual integral export identity and shared menu."""
import hashlib
import html
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import textwrap
import unittest

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
PAIRS=[
('A08NoseSeamPrototype','a08_seam_source_sha256'),
('A08ConformalFinPanelsPrototype','a08_fin_source_sha256'),
('A08CombinedAirframeSculpt','a08_sculpt_source_sha256'),
('A08FinPanelFinishPrototype','a08_fin_finish_source_sha256'),
('A08MachinedAirframeReview','a08_machined_source_sha256'),
('A08CanopyOpticalFinishPrototype','a08_optical_source_sha256'),
('A08IntegralAirframeReview','a08_integral_source_sha256')]
DORSAL_PAIRS=[('A08DorsalSpineFinishPrototype','a08_spine_source_sha256'),('A08IntegralDorsalReview','a08_integral_dorsal_source_sha256')]
LATCH_PAIRS=[('A08WingLatchGeometryPrototype','a08_latch_source_sha256'),('A08IntegralLatchesReview','a08_integral_latches_source_sha256')]

def section(start,end):
    assert WORKFLOW.count(start)==WORKFLOW.count(end)==1
    return textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])

IDENTITY=section('          bomber_source = Path(','          landing_adapter = Path(')
INTEGRAL=section("                                  if b'_a08_integral_requested' in wing_adapter:",'          required_nine = Path(')
MENU=section('          a08_modes = [','          viewer.write_text(page.replace(')

class IntegralPages(unittest.TestCase):
    def setUp(self):
        self.info={}
        exec(IDENTITY,dict(Path=Path,hashlib=hashlib,re=re,os=os,info=self.info))

    def test_real_source_identity(self):
        self.assertEqual(self.info['a08_integral_airframe'],'integral-v1')
        self.assertEqual(self.info['a08_combined_sculpt'],'sculpt-v1')
        self.assertEqual(self.info['a08_seam_cache'],'exact-v1')
        values=[]
        for stem,key in PAIRS:
            value=hashlib.sha256((ROOT/'scripts/ui'/f'{stem}.gd').read_bytes()).hexdigest()
            self.assertEqual(self.info[key],value)
            values.append(value)
        self.assertEqual(self.info['a08_integral_identity_sha256'],hashlib.sha256(''.join(values).encode('ascii')).hexdigest())

    def test_actual_missing_component_and_marker_rejected(self):
        original=Path.cwd()
        adapter=(ROOT/'scripts/ui/BastionStudioAdapter.gd').read_bytes().replace(b'_a08_coated_requested',b'not_coated').replace(b'_a08_production_requested',b'not_production')
        with tempfile.TemporaryDirectory() as temp:
            folder=Path(temp)/'scripts/ui';folder.mkdir(parents=True)
            paths=[]
            for stem,_ in PAIRS+DORSAL_PAIRS+LATCH_PAIRS:
                p=folder/f'{stem}.gd'
                p.write_bytes((ROOT/'scripts/ui'/p.name).read_bytes())
                paths.append(p)
            try:
                os.chdir(temp)
                def run(a=adapter):
                    info={};exec(INTEGRAL,dict(Path=Path,hashlib=hashlib,re=re,info=info,wing_adapter=a))
                    return info
                self.assertEqual(run()['a08_integral_identity_sha256'],self.info['a08_integral_identity_sha256'])
                for p in paths[:len(PAIRS)]:
                    data=p.read_bytes();p.unlink()
                    with self.assertRaisesRegex(AssertionError,'Missing A08 integral dependency'):run()
                    p.write_bytes(b'wrong module')
                    with self.assertRaisesRegex(AssertionError,'Missing A08 integral dependency'):run()
                    p.write_bytes(data)
                for p in paths[len(PAIRS):]:
                    data=p.read_bytes();p.unlink()
                    with self.assertRaisesRegex(AssertionError,'Missing A08 (dorsal|latch) dependency'):run()
                    p.write_bytes(b'wrong module')
                    with self.assertRaisesRegex(AssertionError,'Missing A08 (dorsal|latch) dependency'):run()
                    p.write_bytes(data)
                for marker in (b'A08IntegralDorsal.apply',b'A08IntegralLatches.apply'):
                    with self.assertRaisesRegex(AssertionError,'Incomplete A08 integral (dorsal|latch) integration'):run(adapter.replace(marker,b'BAD'))
                seam=paths[0];data=seam.read_bytes()
                seam.write_bytes(data.replace(b'MAX_GEOMETRY_CACHE',b'INVALID_CACHE_FLAG'))
                with self.assertRaisesRegex(AssertionError,'Missing validated bounded seam cache'):run()
                seam.write_bytes(data)
                with self.assertRaisesRegex(AssertionError,'Incomplete A08 integral integration'):run(adapter.replace(b'A08IntegralAirframe.apply',b'BAD'))
                self.assertEqual(run(adapter.replace(b'_a08_integral_requested',b'not_integral')), {})
            finally:
                os.chdir(original)

    def menu(self,info):
        ctx=dict(info=info,html=html,re=re);exec(MENU,ctx)
        return ctx['a08_menu']

    def test_real_menu_fails_closed(self):
        def present(info):
            result=self.menu(info)
            return ('data-a08-sculpt="escultura"' in result,'data-a08-integral="integral"' in result)
        self.assertEqual(present(self.info),(True,True))
        keys=[key for _,key in PAIRS]+['a08_integral_identity_sha256','a08_integral_airframe','a08_combined_sculpt','a08_seam_cache','a08_satin_review','a08_satin_source_sha256']
        for key in keys:
            bad=dict(self.info);bad.pop(key)
            self.assertEqual(present(bad),(False,False),key)
        for _,key in PAIRS:
            bad=dict(self.info);bad[key]='0'*64 if self.info[key]!='0'*64 else '1'*64
            self.assertEqual(present(bad),(False,False),key)

    def test_seven_layer_chain(self):
        previous=self.info['a08_integral_identity_sha256']
        for pairs,capability,revision,identity in [(DORSAL_PAIRS,'a08_integral_dorsal','dorsal-integral-v1','a08_integral_dorsal_identity_sha256'),(LATCH_PAIRS,'a08_integral_latches','latches-integral-v1','a08_integral_latches_identity_sha256')]:
            values=[previous]
            for stem,key in pairs:
                value=hashlib.sha256((ROOT/'scripts/ui'/f'{stem}.gd').read_bytes()).hexdigest()
                self.assertEqual(self.info[key],value)
                values.append(value)
            previous=hashlib.sha256(''.join(values).encode('ascii')).hexdigest()
            self.assertEqual(self.info[identity],previous)
            self.assertEqual(self.info[capability],revision)
        dorsal='data-a08-integral-dorsal="integral-dorsal"'
        latch='data-a08-integral-latches="integral-latches"'
        self.assertIn(dorsal,self.menu(self.info))
        self.assertIn(latch,self.menu(self.info))
        for key in [k for _,k in DORSAL_PAIRS]+['a08_integral_dorsal','a08_integral_dorsal_identity_sha256']:
            for value in (None,'0'*64):
                bad=dict(self.info)
                if value is None:bad.pop(key)
                else:bad[key]=value
                self.assertNotIn(dorsal,self.menu(bad),key)
                self.assertNotIn(latch,self.menu(bad),key)
        for key in [k for _,k in LATCH_PAIRS]+['a08_integral_latches','a08_integral_latches_identity_sha256']:
            for value in (None,'0'*64):
                bad=dict(self.info)
                if value is None:bad.pop(key)
                else:bad[key]=value
                self.assertIn(dorsal,self.menu(bad))
                self.assertNotIn(latch,self.menu(bad),key)

    def test_real_browser_aggregate(self):
        for name in ('check_a08_combined_sculpt_webgl.cjs','check_a08_integral_webgl.cjs'):
            script=(ROOT/'tools'/name).read_text()
            start='  const keys=[';end='  const served=await (await fetch'
            self.assertEqual(script.count(start),1);self.assertEqual(script.count(end),1)
            check=script[script.index(start):script.index(end)]
            env=dict(os.environ,EXPECTED_A08_INTEGRAL_IDENTITY=self.info['a08_integral_identity_sha256'])
            def run(info):
                js="const assert=require('node:assert/strict');const {createHash}=require('node:crypto');const sha=b=>createHash('sha256').update(b).digest('hex');const manifest="+json.dumps(info)+";\n"+check
                return subprocess.run(['node','-e',js],env=env,capture_output=True,text=True)
            result=run(self.info);self.assertEqual(result.returncode,0,result.stderr)
            for _,key in PAIRS:
                bad=dict(self.info);bad.pop(key)
                self.assertNotEqual(run(bad).returncode,0,key)
                bad=dict(self.info);bad[key]='0'*64
                self.assertNotEqual(run(bad).returncode,0,key)

if __name__=='__main__':unittest.main(verbosity=2)
