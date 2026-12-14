# Executed by the existing Studio manifest generator, in its original
# scope. This extension only adds verified M04 fields.
m04_receipt = Path('/tmp/tarvoka-m04-composed/m04-assembly-receipt.json')
m04 = json.loads(m04_receipt.read_text())
assert m04 == m08, 'M04/M08 receipt differs'
assert m04['m04_revision'] == 'V1.3' and m04['m04_tactical_revision'] == 'V1.2'
assert m04['m04_entry'] == '?unidad=m04'
assert 'res://scripts/ui/M04StudioControlsV1.gd' in landing_adapter
for name, digest in m04['m04_sources_sha256'].items():
    assert hashlib.sha256(Path(name).read_bytes()).hexdigest() == digest, 'M04 source changed: ' + name
for key in ('m04_revision','m04_tactical_revision','m04_entry','m04_sources_sha256','pre_m04_host_sha256'):
    info[key] = m04[key]
info['m04_status'] = 'EN REVISION'
