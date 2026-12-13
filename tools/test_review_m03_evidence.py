import copy
import json
import tempfile
import unittest
from pathlib import Path
from review_m03_evidence import budget, difference, source_receipt, sha, SOURCES, frame_inventory

def fixture():
    rows=[]
    for f in range(-1,8):
        for l in (6,8,13):
            for d in range(5):
                rows.append(dict(faction=f,lod=l,damage=d,allocated_meshes=40+l,
                    allocated_triangles=1000+l*50,visible_meshes=0 if d==4 else 25+d,
                    visible_triangles=0 if d==4 else 500+l*30+d*30))
    return dict(revision='1.0',states=rows,unique_resources=50,instances=9*sum(40+l for l in (6,8,13)))

class ProofTests(unittest.TestCase):
    def test_revision_inventory(self):
        self.assertEqual(len(frame_inventory('1.0')),22)
        self.assertEqual(frame_inventory('1.0'),frame_inventory('1.1'))
        self.assertEqual(frame_inventory('1.2')-frame_inventory('1.1'),{'inspection_front.png','inspection_aft.png'})
        self.assertEqual(frame_inventory('1.3'),frame_inventory('1.2'))
        self.assertEqual(frame_inventory('1.4'),frame_inventory('1.3'))
        self.assertEqual(frame_inventory('1.5'),frame_inventory('1.4'))
        self.assertEqual(frame_inventory('1.6'),frame_inventory('1.5'))
        self.assertEqual(frame_inventory('1.7'),frame_inventory('1.6'))
        self.assertEqual(frame_inventory('1.8'),frame_inventory('1.7'))
        self.assertEqual(frame_inventory('1.9'),frame_inventory('1.8'))
        self.assertEqual(frame_inventory('1.10'),frame_inventory('1.9'))
        self.assertEqual(frame_inventory('1.11'),frame_inventory('1.10'))
        self.assertEqual(frame_inventory('1.12'),frame_inventory('1.11'))
        self.assertEqual(frame_inventory('1.13'),frame_inventory('1.12'))
        self.assertEqual(frame_inventory('1.14'),frame_inventory('1.13'))
        self.assertEqual(frame_inventory('1.15'),frame_inventory('1.14'))
        self.assertEqual(frame_inventory('1.16'),frame_inventory('1.15'))
        self.assertEqual(frame_inventory('1.17'),frame_inventory('1.16'))
        self.assertEqual(frame_inventory('1.18'),frame_inventory('1.17'))
        self.assertEqual(frame_inventory('1.19'),frame_inventory('1.18'))
        self.assertEqual(frame_inventory('1.21'),frame_inventory('1.19'))
        self.assertEqual(frame_inventory('1.22'),frame_inventory('1.21'))
        self.assertEqual(frame_inventory('1.23'),frame_inventory('1.22'))
        self.assertEqual(frame_inventory('1.24'),frame_inventory('1.23'))
        self.assertEqual(frame_inventory('1.25'),frame_inventory('1.24'))
        self.assertEqual(frame_inventory('1.26'),frame_inventory('1.25'))
        self.assertEqual(frame_inventory('1.27'),frame_inventory('1.26'))
        self.assertEqual(frame_inventory('1.28'),frame_inventory('1.27'))
        self.assertEqual(frame_inventory('1.29'),frame_inventory('1.28'))
        self.assertEqual(frame_inventory('1.30'),frame_inventory('1.29'))
        self.assertEqual(frame_inventory('1.31'),frame_inventory('1.30'))
        self.assertEqual(frame_inventory('1.32'),frame_inventory('1.31'))
        self.assertEqual(frame_inventory('1.33'),frame_inventory('1.32'))
        self.assertEqual(frame_inventory('1.34'),frame_inventory('1.33'))
        self.assertEqual(frame_inventory('1.35'),frame_inventory('1.34'))
        self.assertEqual(frame_inventory('1.36'),frame_inventory('1.35'))
        self.assertEqual(frame_inventory('1.37'),frame_inventory('1.36'))
        self.assertEqual(frame_inventory('1.38'),frame_inventory('1.37'))
        self.assertEqual(frame_inventory('1.39'),frame_inventory('1.38'))
        with self.assertRaisesRegex(ValueError,'unsupported'):
            frame_inventory('999')
    def test_budget(self):
        self.assertEqual(len(budget(fixture(),'1.0')),3)
    def test_v133_to_v139_strict_inspection_and_tactical_budgets(self):
        for revision in ('1.33','1.34','1.35','1.36','1.37','1.38','1.39'):
            r=fixture()
            r['revision']=revision
            for row in r['states']:
                row['allocated_triangles']={6:1332,8:1532,13:6496}[row['lod']]
            self.assertEqual(budget(r,revision)['13']['allocated_triangles'],6496)
            for lod,invalid,message in ((13,6500,'geometry budget invalid'),(13,6501,'geometry budget invalid'),(6,1333,'tactical budget changed'),(8,1533,'tactical budget changed')):
                changed=copy.deepcopy(r)
                for row in changed['states']:
                    if row['lod']==lod:
                        row['allocated_triangles']=invalid
                with self.subTest(revision=revision,lod=lod,invalid=invalid), self.assertRaisesRegex(ValueError,message):
                    budget(changed,revision)
    def test_duplicate(self):
        r=fixture(); r['states'][-1]=copy.deepcopy(r['states'][0])
        with self.assertRaisesRegex(ValueError,'duplicate'):
            budget(r,'1.0')
    def test_faction_drift(self):
        r=fixture(); r['states'][-2]['visible_triangles']+=1
        with self.assertRaisesRegex(ValueError,'faction geometry drift'):
            budget(r,'1.0')
    def test_sunk_nonzero(self):
        r=fixture(); r['states'][-1]['visible_meshes']=1
        with self.assertRaisesRegex(ValueError,'live/sunk'):
            budget(r,'1.0')
    def test_bool(self):
        r=fixture(); r['states'][0]['faction']=True
        with self.assertRaisesRegex(ValueError,'invalid workload row'):
            budget(r,'1.0')
    def test_cache(self):
        r=fixture(); r['instances']-=1
        with self.assertRaisesRegex(ValueError,'mesh cache'):
            budget(r,'1.0')
    def test_damage_allocation(self):
        r=fixture()
        for row in r['states']:
            if row['lod']==6 and row['damage']==1:
                row['allocated_triangles']+=1
        with self.assertRaisesRegex(ValueError,'damage allocates'):
            budget(r,'1.0')
    def test_pixel_threshold(self):
        self.assertEqual(difference([(0,0,0),(0,0,0)],[(12,0,0),(13,0,0)]),1)
    def test_source_identity(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d); a=root/'art'; t=root/'test'
            a.write_bytes(b'art'); t.write_bytes(b'test')
            (root/'checkout.txt').write_text('a'*40+'\n')
            (root/'source-sha256.txt').write_text(''.join(f'{sha(p.read_bytes())}  {name}\n' for p,name in zip((a,t),SOURCES)))
            self.assertEqual(len(source_receipt(root,'a'*40,a,t)),2)
            t.write_bytes(b'mutated')
            with self.assertRaisesRegex(ValueError,'source hash mismatch'):
                source_receipt(root,'a'*40,a,t)
if __name__=='__main__':
    unittest.main()
