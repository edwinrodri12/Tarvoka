set -euo pipefail
root=/tmp/guard-chest-panel-tested
(cd "$root" && sha256sum -c SHA256SUMS)
mkdir -p "$GUARD_MODE_EVIDENCE"
python3 - <<'PY'
import os,hashlib,json
from pathlib import Path
root=Path('/tmp/guard-chest-panel-tested')
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((root/'studio-version.json').read_text())
assert m==json.loads(Path('/tmp/guard-public-evidence/studio-version.json').read_text())
assert m['source_commit']==os.environ['EXPECTED_SOURCE'] and m['bundle_sha256']==os.environ['EXPECTED_BUNDLE'] and m['guard_chest_panel_sha256']==os.environ['EXPECTED_CHEST'] and m['guard_visor_laminate_sha256']==os.environ['EXPECTED_VISOR'] and m['guard_helmet_panel_sha256']==os.environ['EXPECTED_HELMET'] and m['guard_ear_panel_sha256']==os.environ['EXPECTED_EAR']
for file,key in (('InfantryGuardChestPanelReview.gd','guard_chest_panel_sha256'),('InfantryGuardVisorLaminateReview.gd','guard_visor_laminate_sha256'),('InfantryGuardHelmetPanelReview.gd','guard_helmet_panel_sha256'),('InfantryGuardEarPanelReview.gd','guard_ear_panel_sha256'),('check_guard_lower_face_webgl.cjs','guard_pointer_replay_sha256'),('check_guard_chest_panel_webgl.cjs','guard_chest_panel_replay_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256'),('review_guard_chest_panel_webgl.py','guard_chest_panel_audit_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256')):
    assert digest(root/file)==m[key],file
assert digest(Path(os.environ['GUARD_MODE_PCK']))==m['bundle_sha256']
pre=json.loads((root/'independent-audit.json').read_text())
assert pre['bundle_checked'] is True and pre['frames']==10 and pre['source_commit']==m['source_commit'] and pre['bundle_sha256']==m['bundle_sha256'] and len(pre['packed_scripts']['resources'])==32
PY
cp "$GUARD_MODE_MANIFEST" "$GUARD_MODE_EVIDENCE/studio-version.json"
node "$root/check_guard_chest_panel_webgl.cjs" 2>&1 | tee "$GUARD_MODE_EVIDENCE/pointer.log"
grep -Fq 'PASS GUARD CHEST PANEL REAL WEBGL POINTER' "$GUARD_MODE_EVIDENCE/pointer.log"
/tmp/guard-public-venv/bin/python "$root/review_guard_chest_panel_webgl.py" "$GUARD_MODE_EVIDENCE" --commit "$EXPECTED_SOURCE" --bundle "$GUARD_MODE_PCK" --base-url "$GUARD_MODE_BASE" | tee "$GUARD_MODE_EVIDENCE/independent-audit.json"
python3 - <<'PY'
import json,os
from pathlib import Path
pre=json.loads(Path('/tmp/guard-chest-panel-tested/independent-audit.json').read_text())
post=json.loads(Path(os.environ['GUARD_MODE_EVIDENCE'],'independent-audit.json').read_text())
assert post['bundle_checked'] is True and post['frames']==10 and post['packed_scripts']==pre['packed_scripts']
PY
cp "$root/SHA256SUMS" "$GUARD_MODE_EVIDENCE/"
