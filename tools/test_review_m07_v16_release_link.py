import io
import json
from pathlib import Path
import tempfile
import tarfile
import unittest
from zipfile import ZipFile

from PIL import Image
from review_m07_v16_release_link import ART, CASES, PROFILE, SOURCES, audit, sha
from review_m07_v16_package import BASE, FINISH
from test_prepare_m07_v16_web_lab import fixture_pack


class ReleaseLink(unittest.TestCase):
    def fixture(self, root, defect=None):
        commit = 'a'*40
        sources = {p: p.encode() for p in SOURCES}
        digests = {p: sha(v) for p, v in sources.items()}
        pack = fixture_pack(BASE + FINISH)
        profile = {'m07_inspection_revision':'V1.6', 'm07_inspection_status':'EN REVISION', 'm07_inspection_profile':PROFILE, 'm07_inspection_sources_sha256':digests}
        manifest = dict(profile, source_commit=commit, bundle_sha256=sha(pack), m07='V1.5', m07_entry='?unidad=m07', m07_status='EN REVISION', m07_source_sha256=digests[SOURCES[0]], m07_controls_sha256=digests[SOURCES[1]])
        write_json = lambda v: json.dumps(v).encode()
        m = write_json(manifest)
        comp = {'failures':0, 'models':{f'candidate_D{d}':{'triangles':6000+d, 'visible_meshes':230+d, 'visible_sprite_quads':4 if d else 0} for d in (0,3)}}
        artifacts = {}
        for kind, file, report in [('native','receipt.json',{'failures':0,'states':[{}]*27}),('comparison','comparison.json',comp),('frame','report.json',{'failures':0,'cases':[{}]*36})]:
            h = {p:digests[p] for p in ART | ({SOURCES[-1]} if kind=='frame' else set())}
            if defect=='art' and kind=='comparison': h[SOURCES[0]]='b'*64
            if defect=='frame' and kind=='frame': h[SOURCES[-1]]='b'*64
            artifacts[kind] = {file:write_json(report),'checkout.txt':commit.encode(),'source-sha256.txt':''.join(f'{v}  {p}\n' for p,v in sorted(h.items())).encode()}
        web = dict(sources, **{'studio-version.json':m})
        rows = []
        for w,h,d in sorted(CASES):
            im=Image.new('RGB',(w,h),'navy'); im.putpixel((0,0),(d,2,3)); buf=io.BytesIO(); im.save(buf,format='PNG'); data=buf.getvalue()
            info=dict(comp['models'][f'candidate_D{d}'], inspection_finish='1.6',material_polish=PROFILE,stage=d,lod=13,polished_glass=7,polished_scars=2,polished_ladder=6,intentional_visible_smoke_quads=4 if d else 0)
            if defect=='counts': info['triangles']+=1
            rows.append(dict(width=w,height=h,stage=d,source_commit=commit,bundle_sha256=sha(pack),inspection=profile,art_sha256=digests[SOURCES[0]],controls_sha256=digests[SOURCES[1]],errors=[],url=f'http://localhost/?unidad={"m07" if w==1280 else "landing_ship"}&rev={commit}&dano={d}',info=info,direct_info=info,manual_selection={'passed':True} if not d else None,png_sha256=sha(data),rgb_sha256='0'*64 if defect=='rgb' else sha(im.tobytes())))
            web[f'm07-{w}-D{d}.png']=data
        web['report.json']=write_json(rows)
        artifacts['browser']=web
        artifacts['preview']={'studio-version.json':m,'index.pck':pack if defect!='pck' else pack+b'x'}
        inputs={}
        for k, entries in artifacts.items():
            path=root/(k+'.zip')
            with ZipFile(path,'w') as z:
                for name,data in entries.items(): z.writestr(name,data)
            inputs[k]=(path,sha(path.read_bytes()))
        return commit, inputs

    def test_valid(self):
        with tempfile.TemporaryDirectory() as root:
            result=audit(*self.fixture(Path(root)))
            self.assertEqual((result['matched_art_sources'],result['compiled_resources'],result['browser_cases']),(5,16,4))

    def test_merged_pages_with_explicit_native_checkout(self):
        with tempfile.TemporaryDirectory() as root:
            commit, inputs = self.fixture(Path(root))
            native_commit = 'c'*40
            for kind in ('native', 'comparison', 'frame'):
                path, _ = inputs[kind]
                with ZipFile(path) as z:
                    entries = {name: z.read(name) for name in z.namelist()}
                entries['checkout.txt'] = native_commit.encode()
                with ZipFile(path, 'w') as z:
                    for name, data in entries.items(): z.writestr(name, data)
                inputs[kind] = (path, sha(path.read_bytes()))
            path, _ = inputs['preview']
            with ZipFile(path) as z:
                entries = {name: z.read(name) for name in z.namelist()}
            payload = io.BytesIO()
            with tarfile.open(fileobj=payload, mode='w') as tar:
                for name, data in entries.items():
                    item = tarfile.TarInfo('./' + name)
                    item.size = len(data)
                    tar.addfile(item, io.BytesIO(data))
            with ZipFile(path, 'w') as z:
                z.writestr('artifact.tar', payload.getvalue())
            inputs['preview'] = (path, sha(path.read_bytes()))
            with self.assertRaisesRegex(ValueError, 'native checkout mismatch'):
                audit(commit, inputs)
            result = audit(commit, inputs, native_commit)
            self.assertEqual((result['source_commit'], result['native_commit'], result['package_format']),
                             (commit, native_commit, 'pages-tar'))
            with ZipFile(path, 'a') as z:
                z.writestr('index.pck', entries['index.pck'])
            inputs['preview'] = (path, sha(path.read_bytes()))
            with self.assertRaisesRegex(ValueError, 'ambiguous package format'):
                audit(commit, inputs, native_commit)

    def test_mixed_evidence(self):
        for defect, error in [('art','art source mismatch'),('frame','frame helper source mismatch'),('counts','visible geometry mismatch'),('rgb','RGB digest mismatch'),('pck','PCK SHA mismatch')]:
            with self.subTest(defect=defect), tempfile.TemporaryDirectory() as root, self.assertRaisesRegex(ValueError,error):
                audit(*self.fixture(Path(root),defect))

if __name__=='__main__': unittest.main()
