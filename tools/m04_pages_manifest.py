# Executed by the existing Studio manifest generator, in its original
# scope. This extension only adds verified M04 fields.
m04_receipt = Path('/tmp/tarvoka-m04-composed/m04-assembly-receipt.json')
m04 = json.loads(m04_receipt.read_text())
assert m04 == m08, 'M04/M08 receipt differs'
assert m04['source_commit'] == commit, 'M04 checkout differs'
assert m04['m04_revision'] == 'V1.3' and m04['m04_tactical_revision'] == 'V1.2'
assert m04['m04_entry'] == '?unidad=m04'
assert 'res://scripts/ui/M04StudioControlsV1.gd' in landing_adapter
m04_host = 'scripts/ui/CampUnifiedStudioAdapterV1.gd'
m04_frame = 'scripts/ui/M07StudioFrameV16.gd'
m04_inventory = {'scripts/ui/' + stem + '.gd' for stem in
                 ('M04FrigateV1','M04StudioControlsV1','M04StudioFrameV1',
                  'M07StudioFrameV16','CampUnifiedStudioAdapterV1')}
m04_hashes = m04['m04_sources_sha256']
assert isinstance(m04_hashes, dict) and set(m04_hashes) == m04_inventory, 'M04 source inventory differs'
for name, digest in m04_hashes.items():
    assert hashlib.sha256(Path(name).read_bytes()).hexdigest() == digest, 'M04 source changed: ' + name
for group in ('m07_inspection_sources_sha256','m08_sources_sha256'):
    for name in (m04_host,m04_frame):
        assert m04[group][name] == m04_hashes[name], 'M04 shared source differs: ' + name
m04_prior = json.loads(Path('/tmp/tarvoka-m04-composed/pre-m04-assembly-receipt.json').read_text())
assert m04_prior['source_commit'] == commit and 'm04_revision' not in m04_prior, 'M04 prior identity differs'
assert m04['pre_m04_host_sha256'] == m04_prior['m08_sources_sha256'][m04_host] == m04_prior['m07_inspection_sources_sha256'][m04_host] != m04_hashes[m04_host], 'M04 prior host differs'
for group in ('m07_inspection_sources_sha256','m08_sources_sha256'):
    assert {k:v for k,v in m04[group].items() if k != m04_host} == {k:v for k,v in m04_prior[group].items() if k != m04_host}, 'M04 changed prior dependencies'
for key in ('m04_revision','m04_tactical_revision','m04_entry','m04_sources_sha256','pre_m04_host_sha256'):
    info[key] = m04[key]
info['m04_status'] = 'ARTE APROBADO'
