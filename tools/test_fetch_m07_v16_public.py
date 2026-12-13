import io
import json
from pathlib import Path
import tempfile
import unittest
from urllib.parse import urlsplit
from zipfile import ZipFile

from fetch_m07_v16_public import retrieve
from test_review_m07_v16_release_link import ReleaseLink as Fixture


class Response(io.BytesIO):
    status = 200
    def __init__(self, data, url):
        super().__init__(data)
        self.url = url
    def geturl(self):
        return self.url


class PublicFetch(unittest.TestCase):
    def exercise(self, root, defect=None):
        commit, inputs = Fixture().fixture(root)
        with ZipFile(inputs['preview'][0]) as z:
            manifest, pack = z.read('studio-version.json'), z.read('index.pck')
        data = {'studio-version.json': manifest, 'index.pck': pack,
                'index.html': f'<a href="?unidad=m07">M07 Desembarco V1.6</a>{commit[:12]}'.encode()}
        count = 0
        def opener(request, timeout):
            nonlocal count
            url = request.full_url
            name = urlsplit(url).path.rsplit('/',1)[-1]
            raw = data[name]
            count += 1
            if defect=='stale' and name=='studio-version.json':
                m=json.loads(raw); m['source_commit']='b'*40; raw=json.dumps(m).encode()
            if defect=='race' and count==4:
                m=json.loads(raw); m['source_commit']='b'*40; raw=json.dumps(m).encode()
            if defect=='pack' and name=='index.pck': raw += b'x'
            if defect=='menu' and name=='index.html': raw=raw.replace(b'V1.6',b'V1.5')
            if defect=='redirect': url=url.replace('edwinrodri12.github.io','example.org')
            if defect=='oversize' and name=='studio-version.json': raw=b'x'*65537
            return Response(raw,url)
        return retrieve(inputs['browser'],commit,root/'served',opener)

    def test_valid(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            result=self.exercise(root)
            self.assertEqual(result['compiled_resources'],16)
            self.assertEqual({p.name for p in (root/'served').iterdir()}, {'receipt.json','index.pck','index.html','studio-version.json'})

    def test_fail_closed(self):
        for defect, error in [('stale','stale or different'),('race','changed during fetch'),('pack','PCK SHA mismatch'),
                              ('menu','navigation or revision'),('redirect','response URL'),('oversize','response size')]:
            with self.subTest(defect=defect), tempfile.TemporaryDirectory() as d:
                root=Path(d)
                with self.assertRaisesRegex(ValueError,error): self.exercise(root,defect)
                self.assertFalse((root/'served').exists())


if __name__=='__main__': unittest.main()
