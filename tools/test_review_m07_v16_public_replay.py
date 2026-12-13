import json
from pathlib import Path
import tempfile
import unittest
from zipfile import ZipFile

from review_m07_v16_package import sha
from review_m07_v16_public_replay import audit_public
from test_review_m07_v16_release_link import ReleaseLink


class PublicReplay(unittest.TestCase):
    def fixture(self, root, defect=None):
        commit, inputs = ReleaseLink().fixture(root)
        with ZipFile(inputs['preview'][0]) as z:
            manifest, pack = z.read('studio-version.json'), z.read('index.pck')
        with ZipFile(inputs['browser'][0]) as z:
            files = {n:z.read(n) for n in z.namelist()}
        rows = json.loads(files['report.json'])
        for row in rows:
            for key in ('info','direct_info'):
                row[key].update(role='m07_landing', revision='1.5', same_selector=True, same_viewport=True,
                    factions=9, damage_states=5, lod_states=3, unexpected_alpha=0)
        files['report.json']=json.dumps(rows).encode()
        pre=root/'pre.zip'
        with ZipFile(pre,'w') as z:
            for n,v in files.items(): z.writestr(n,v)
        for row in rows:
            row['url']=row['url'].replace('http://localhost/','https://edwinrodri12.github.io/Tarvoka/')
        if defect=='url': rows[0]['url']=rows[0]['url'].replace('edwinrodri12.github.io','example.com')
        if defect=='geometry': rows[0]['info']['triangles']+=1
        if defect=='profile': rows[0]['inspection']['m07_inspection_profile']='old'
        if defect=='pixels': rows[0]['rgb_sha256']='0'*64
        public=root/'public.zip'
        with ZipFile(public,'w') as z:
            z.writestr('report.json',json.dumps(rows))
            for n,v in files.items():
                if n.endswith('.png'): z.writestr(n,v)
            if defect=='extra': z.writestr('extra.txt','unexpected')
        if defect=='manifest':
            m=json.loads(manifest); m['source_commit']='b'*40; manifest=json.dumps(m).encode()
        mp,pp=root/'served.json',root/'served.pck'
        mp.write_bytes(manifest); pp.write_bytes(pack+(b'x' if defect=='pack' else b''))
        return (pre,sha(pre.read_bytes())), (public,sha(public.read_bytes())),mp,pp,commit

    def test_valid(self):
        with tempfile.TemporaryDirectory() as root:
            result=audit_public(*self.fixture(Path(root)))
            self.assertEqual((result['public_cases'],result['compiled_resources']),(4,16))

    def test_reject_invalid_delivery(self):
        for defect,error in [('url','official public Studio URL'),('geometry','public model differs'),
            ('profile','browser revision/bundle/profile mismatch'),('pixels','browser RGB digest mismatch'),
            ('manifest','served manifest differs'),('pack','PCK SHA mismatch'),('extra','public evidence inventory')]:
            with self.subTest(defect=defect), tempfile.TemporaryDirectory() as root, self.assertRaisesRegex(ValueError,error):
                audit_public(*self.fixture(Path(root),defect))


if __name__=='__main__': unittest.main()
