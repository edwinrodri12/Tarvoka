"""Independent audit for the isolated dorsal control fairing review."""
import hashlib
import json
import math
import os
from pathlib import Path
from PIL import Image
from review_a08_ventral_service import compare_view, self_test


def audit(folder):
    source = os.environ['TARVOKA_QA_SOURCE']
    receipt = json.loads((folder / 'receipt.json').read_text())
    assert len(source) == 40 and all(c in '0123456789abcdef' for c in source)
    assert receipt['source_commit'] == source
    expected = dict(poses=918, cycles=9, new_meshes=4, new_triangles=192,
                    new_materials=0, new_textures=0, failures=0)
    assert all(type(receipt[k]) is int and receipt[k] == v for k, v in expected.items())
    assert type(receipt['cache_entries']) is int and 0 < receipt['cache_entries'] <= 8
    assert math.isfinite(receipt['max_fit']) and 0 <= receipt['max_fit'] < 0.00015
    assert math.isfinite(receipt['min_clearance']) and receipt['min_clearance'] >= 0.008
    modes = ('before', 'repeat', 'after', 'mask', 'restored')
    names = {f'{mode}_{i}.png' for mode in modes for i in range(5)}
    assert {p.name for p in folder.glob('*.png')} == names
    images, hashes = {}, {}
    for name in sorted(names):
        path = folder / name
        with Image.open(path) as im:
            assert im.format == 'PNG' and im.size == (900, 650) and im.mode in ('RGB', 'RGBA')
            if im.mode == 'RGBA':
                assert im.getchannel('A').getextrema() == (255, 255)
            images[name] = im.convert('RGB')
        hashes[name] = hashlib.sha256(path.read_bytes()).hexdigest()
    raster = {str(i): compare_view(*(images[f'{mode}_{i}.png'] for mode in modes), i)
              for i in range(5)}
    # The macro view must expose substantially more hardware detail than
    # the whole-aircraft top view, without a changed background.
    assert raster['4']['changed'] > raster['0']['changed'] * 4
    (folder / 'raster.json').write_text(json.dumps(dict(source_commit=source,
        sha256=hashes, raster=raster), indent=2) + '\n')
    print('PASS A08 DORSAL FAIRING LOCALITY', json.dumps(raster))


if __name__ == '__main__':
    self_test()
    audit(Path('build/qa/a08-dorsal-control-fairings'))
