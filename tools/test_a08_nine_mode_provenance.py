"""Fail-closed fixtures for the exact embedded nine-mode menu and manifest."""
import hashlib
import html
from pathlib import Path
import re
import textwrap
import unittest

ROOT=Path(__file__).resolve().parents[1]
WORKFLOW=(ROOT/'.github/workflows/tarvoka-3d-pages.yml').read_text()
def section(start,end):
    assert WORKFLOW.count(start)==WORKFLOW.count(end)==1
    return textwrap.dedent(WORKFLOW[WORKFLOW.index(start):WORKFLOW.index(end)])

MENU=section('          a08_modes = [','          viewer.write_text(page.replace(')
IDENTITY=section('          bomber_source = Path(','          landing_adapter = Path(')

class NineMenuTests(unittest.TestCase):
    def setUp(self):
        self.info={}
        exec(IDENTITY,dict(Path=Path,hashlib=hashlib,re=re,info=self.info))
    def links(self,info):
        ctx=dict(info=info,html=html,re=re)
        exec(MENU,ctx)
        return re.findall(r'data-a08-mode="([^"]*)"',ctx['a08_menu'])
    def test_exact_candidate(self):
        self.assertEqual(self.info['a08_relief_review'],'relief-v1')
        self.assertEqual(self.info['a08_aft_review'],'aft-v1')
        for name,key in [('A08VentralServiceReview','a08_ventral_source_sha256'),
            ('A08VentralDetailStack','a08_ventral_stack_source_sha256'),
            ('A08VentralReliefReview','a08_relief_source_sha256'),
            ('A08AftVentralRailsReview','a08_aft_source_sha256')]:
            self.assertEqual(self.info[key],hashlib.sha256((ROOT/'scripts/ui'/f'{name}.gd').read_bytes()).hexdigest())
        links=self.links(self.info)
        self.assertEqual(len(links),12)
        self.assertEqual(links[-5:],['revision-rejillas','revision-refuerzos','revision-piel','revision-dorsal','revision-satinado'])
        self.assertEqual(self.info['a08_skin_source_sha256'],hashlib.sha256((ROOT/'scripts/ui/A08VentralSkinDetailReview.gd').read_bytes()).hexdigest())
        for key in ('a08_skin_source_sha256','a08_aft_source_sha256','a08_skin_review','a08_aft_review'):
            altered=dict(self.info);altered.pop(key)
            self.assertNotIn('revision-piel',self.links(altered))
    def test_dorsal_dependency(self):
        self.assertEqual(self.info['a08_dorsal_review'],'dorsal-v1')
        self.assertEqual(self.info['a08_dorsal_source_sha256'],hashlib.sha256((ROOT/'scripts/ui/A08DorsalControlFairingsReview.gd').read_bytes()).hexdigest())
        for key in ('a08_dorsal_review','a08_dorsal_source_sha256','a08_skin_review','a08_skin_source_sha256','a08_aft_review','a08_aft_source_sha256'):
            info=dict(self.info);info.pop(key)
            self.assertNotIn('revision-dorsal',self.links(info))
        for bad in ('','bad'):
            info=dict(self.info);info['a08_dorsal_source_sha256']=bad
            self.assertNotIn('revision-dorsal',self.links(info))
            self.assertIn('revision-piel',self.links(info))
    def test_satin_dependency(self):
        self.assertEqual(self.info['a08_satin_review'],'satin-v1')
        self.assertEqual(self.info['a08_satin_source_sha256'],hashlib.sha256((ROOT/'scripts/ui/A08ControlSurfaceSatinReview.gd').read_bytes()).hexdigest())
        for key in ('a08_satin_review','a08_satin_source_sha256','a08_dorsal_review','a08_dorsal_source_sha256','a08_skin_review','a08_skin_source_sha256'):
            info=dict(self.info);info.pop(key)
            self.assertNotIn('revision-satinado',self.links(info))
        for bad in ('','bad'):
            info=dict(self.info);info['a08_satin_source_sha256']=bad
            self.assertNotIn('revision-satinado',self.links(info))
            self.assertIn('revision-dorsal',self.links(info))
    def test_missing_or_invalid_hash(self):
        for key in ('a08_ventral_source_sha256','a08_ventral_stack_source_sha256','a08_relief_source_sha256','a08_aft_source_sha256'):
            for value in (None,'bad',''):
                info=dict(self.info)
                if value is None:info.pop(key)
                else:info[key]=value
                links=self.links(info)
                self.assertNotIn('revision-refuerzos',links)
                if key!='a08_aft_source_sha256':self.assertNotIn('revision-rejillas',links)
                else:self.assertIn('revision-rejillas',links)
    def test_predecessor_capabilities(self):
        for key in ('a08_wing_review','a08_ventral_review','a08_relief_review'):
            info=dict(self.info);info.pop(key)
            self.assertNotIn('revision-rejillas',self.links(info))
            self.assertNotIn('revision-refuerzos',self.links(info))
        info=dict(self.info);info.pop('a08_aft_review')
        self.assertIn('revision-rejillas',self.links(info))
        self.assertNotIn('revision-refuerzos',self.links(info))

if __name__=='__main__':unittest.main(verbosity=2)
