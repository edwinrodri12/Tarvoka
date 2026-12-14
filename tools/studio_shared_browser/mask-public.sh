set -euo pipefail
root=/tmp/guard-mask-mode-tested
(cd "$root" && sha256sum -c SHA256SUMS)
mkdir -p "$GUARD_MODE_EVIDENCE"
python3 - <<'PY'
import os,hashlib,json
from pathlib import Path
root=Path('/tmp/guard-mask-mode-tested')
def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((root/'studio-version.json').read_text())
assert m==json.loads(Path('/tmp/guard-public-evidence/studio-version.json').read_text())
assert m['source_commit']==os.environ['EXPECTED_SOURCE'] and m['bundle_sha256']==os.environ['EXPECTED_BUNDLE'] and m['guard_mask_studio_modes_sha256']==os.environ['EXPECTED_MASK']
for file,key in (('InfantryGuardMaskStudioModes.gd','guard_mask_studio_modes_sha256'),('check_guard_lower_face_webgl.cjs','guard_pointer_replay_sha256'),('check_guard_mask_studio_modes_webgl.cjs','guard_mask_mode_replay_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256')):
    assert digest(root/file)==m[key], file
assert digest(Path(os.environ['GUARD_MODE_PCK']))==m['bundle_sha256']
pre=json.loads((root/'independent-audit.json').read_text())
assert pre['bundle_checked'] is True and pre['frames']==18 and pre['source_commit']==m['source_commit'] and pre['bundle_sha256']==m['bundle_sha256'] and len(pre['packed_scripts']['resources'])==24
PY
cp "$GUARD_MODE_MANIFEST" "$GUARD_MODE_EVIDENCE/studio-version.json"
node "$root/check_guard_mask_studio_modes_webgl.cjs" 2>&1 | tee "$GUARD_MODE_EVIDENCE/pointer.log"
grep -Fq 'PASS GUARD FOUR NATIVE MASK STUDIO MODES REAL WEBGL POINTER' "$GUARD_MODE_EVIDENCE/pointer.log"
/tmp/guard-public-venv/bin/python "$root/review_guard_mask_studio_modes.py" "$GUARD_MODE_EVIDENCE" --commit "$EXPECTED_SOURCE" --bundle "$GUARD_MODE_PCK" --base-url "$GUARD_MODE_BASE" | tee "$GUARD_MODE_EVIDENCE/independent-audit.json"
python3 - <<'PY'
import json,os
from pathlib import Path
pre=json.loads(Path('/tmp/guard-mask-mode-tested/independent-audit.json').read_text())
post=json.loads(Path(os.environ['GUARD_MODE_EVIDENCE'],'independent-audit.json').read_text())
assert post['bundle_checked'] is True and post['frames']==18
assert post['packed_scripts']==pre['packed_scripts']
PY
cp "$root/SHA256SUMS" "$GUARD_MODE_EVIDENCE/"
