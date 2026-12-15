"""Execute the actual publication extension with real staged source bytes."""
import copy
import hashlib
import json
import pathlib
import sys
import tempfile

stage, final = map(pathlib.Path, sys.argv[1:3])
script = pathlib.Path(__file__).with_name('m04_pages_manifest.py')
code = compile(script.read_text(), str(script), 'exec')
receipt = json.loads((final / 'm04-assembly-receipt.json').read_text())
prior = json.loads((final / 'pre-m04-assembly-receipt.json').read_text())
host = 'scripts/ui/CampUnifiedStudioAdapterV1.gd'
frame = 'scripts/ui/M07StudioFrameV16.gd'
model = 'scripts/ui/M04FrigateV1.gd'
group = 'm08_sources_sha256'
commit = receipt['source_commit']

with tempfile.TemporaryDirectory(prefix='m04-manifest-') as directory:
    scratch = pathlib.Path(directory)
    def execute(current, previous, *, m08=None, source_commit=commit,
                adapter=None, corrupt_source=False, expected=None):
        (scratch / 'm04-assembly-receipt.json').write_text(json.dumps(current))
        (scratch / 'pre-m04-assembly-receipt.json').write_text(json.dumps(previous))
        def mapped_path(name):
            name = str(name)
            if name.startswith('/tmp/tarvoka-m04-composed/'):
                return scratch / pathlib.Path(name).name
            if corrupt_source and name == model:
                damaged = scratch / 'changed.gd'
                damaged.write_bytes((final / name).read_bytes() + b'\n# changed')
                return damaged
            return final / name if (final / name).exists() else stage / name
        info = {'untouched': 'other unit'}
        env = dict(Path=mapped_path, hashlib=hashlib, json=json,
                   m08=current if m08 is None else m08, commit=source_commit,
                   landing_adapter=(final / host).read_text() if adapter is None else adapter,
                   info=info)
        try:
            exec(code, env)
        except (AssertionError, KeyError, TypeError, OSError) as error:
            if expected is None or expected not in str(error):
                raise
            assert info == {'untouched': 'other unit'}, 'partially published on failure'
            return
        assert expected is None, 'accepted invalid receipt: ' + str(expected)
        assert info == {'untouched': 'other unit', 'm04_revision': 'V1.3',
                        'm04_tactical_revision': 'V1.2', 'm04_entry': '?unidad=m04',
                        'm04_sources_sha256': receipt['m04_sources_sha256'],
                        'pre_m04_host_sha256': receipt['pre_m04_host_sha256'],
                        'm04_status': 'ARTE APROBADO'}

    execute(receipt, prior)
    execute(receipt, prior, m08=prior, expected='M04/M08 receipt differs')
    execute(receipt, prior, source_commit='0'*40, expected='M04 checkout differs')
    execute(receipt, prior, adapter='', expected='')
    execute(receipt, prior, corrupt_source=True, expected='M04 source changed')
    bad = copy.deepcopy(receipt)
    bad['m04_sources_sha256'].pop(model)
    execute(bad, prior, expected='M04 source inventory differs')
    bad = copy.deepcopy(receipt)
    bad['m04_sources_sha256']['unexpected'] = '0'*64
    execute(bad, prior, expected='M04 source inventory differs')
    bad = copy.deepcopy(receipt)
    bad[group][frame] = '0'*64
    execute(bad, prior, expected='M04 shared source differs')
    bad = copy.deepcopy(receipt)
    bad['pre_m04_host_sha256'] = receipt['m04_sources_sha256'][host]
    execute(bad, prior, expected='M04 prior host differs')
    bad_prior = copy.deepcopy(prior)
    bad_prior['source_commit'] = '0'*40
    execute(receipt, bad_prior, expected='M04 prior identity differs')
    bad_prior = copy.deepcopy(prior)
    dependency = next(p for p in bad_prior[group] if p not in (host, frame))
    bad_prior[group][dependency] = '0'*64
    execute(receipt, bad_prior, expected='M04 changed prior dependencies')
print('PASS M04 publication manifest: real staged bytes, 10 rejected inputs, no partial publication')
