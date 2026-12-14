#!/usr/bin/env bash
set -euo pipefail
mode=$1
panel=$2
out=$3
replay=$4
case "$mode" in
  shared)
    manifest=build/web/studio-version.json
    bundle=build/web/index.pck
    source=$(cat /tmp/tarvoka-studio-source-sha)
    source_root=.
    base=http://127.0.0.1:8139/
    python=/tmp/tarvoka-guard-audit-venv/bin/python
    ;;
  public)
    manifest=$GUARD_MODE_MANIFEST
    bundle=$GUARD_MODE_PCK
    source=$EXPECTED_SOURCE
    source_root=$panel
    base=$GUARD_MODE_BASE
    python=/tmp/guard-public-venv/bin/python
    mkdir -p "$panel/scripts/ui"
    for file in InfantryGuardSoleSurfaceReview.gd InfantryGuardEquipmentShellReview.gd BastionStudioAdapter.gd; do
      cp "$panel/$file" "$panel/scripts/ui/$file"
    done
    ;;
  *) exit 2;;
esac
export GUARD_MODE_MANIFEST="$manifest" GUARD_MODE_PCK="$bundle" GUARD_MODE_BASE="$base" GUARD_MODE_EVIDENCE="$out" GUARD_BODY_SOURCE_ROOT="$source_root/scripts/ui"
mkdir -p "$out"
"$python" - "$panel" "$source_root" "$manifest" "$bundle" "$source" <<'PY'
import hashlib,json,sys
from pathlib import Path
panel,root,manifest,bundle=map(Path,sys.argv[1:5]);source=sys.argv[5]
m=json.loads(manifest.read_text())
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
assert m['source_commit']==source and digest(bundle)==m['bundle_sha256']
for file,key in (('check_guard_combined_body_finishes_webgl.cjs','guard_body_replay_sha256'),('review_guard_combined_body_finishes_webgl.py','guard_body_audit_sha256'),('run_guard_combined_body_gate.sh','guard_body_gate_sha256'),('check_guard_lower_face_webgl.cjs','guard_pointer_replay_sha256'),('review_guard_shoulder_panel_webgl.py','guard_shoulder_panel_audit_sha256'),('review_guard_pack_textile_webgl.py','guard_pack_textile_audit_sha256'),('review_guard_chest_panel_webgl.py','guard_chest_panel_audit_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256')):
    assert digest(panel/file)==m[key],file
for file,key in (('InfantryGuardSoleSurfaceReview.gd','guard_sole_surface_sha256'),('InfantryGuardEquipmentShellReview.gd','guard_equipment_shell_sha256'),('BastionStudioAdapter.gd','guard_studio_sha256')):
    assert digest(root/'scripts'/'ui'/file)==m[key],file
PY
cp "$manifest" "$out/studio-version.json"
node "$panel/check_guard_combined_body_finishes_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD COMBINED BODY FINISHES REAL WEBGL POINTER' "$out/pointer.log"
"$python" "$panel/review_guard_combined_body_finishes_webgl.py" "$out" --commit "$source" --bundle "$bundle" --base-url "$base" --source-root "$source_root" | tee "$out/independent-audit.json"
"$python" - "$mode" "$out" "$replay" <<'PY'
import json,sys
from pathlib import Path
mode=sys.argv[1];out,replay=map(Path,sys.argv[2:])
r=json.loads((out/'independent-audit.json').read_text())
assert r['bundle_checked'] is True and r['source_checked'] is True and r['frames']==18 and len(r['packed_scripts']['resources'])==40 and all(x['states']==4 and x['exact_returns']==5 for x in r['rows'])
if mode=='public':
    pre=json.loads((replay/'body-independent-audit.json').read_text())
    assert pre['bundle_checked'] is True and pre['source_checked'] is True and pre['frames']==18 and pre['source_commit']==r['source_commit'] and pre['bundle_sha256']==r['bundle_sha256'] and pre['packed_scripts']==r['packed_scripts']
PY
if [ "$mode" = shared ]; then
  cp scripts/ui/InfantryGuardSoleSurfaceReview.gd scripts/ui/InfantryGuardEquipmentShellReview.gd scripts/ui/BastionStudioAdapter.gd "$replay/"
  cp "$out/independent-audit.json" "$replay/body-independent-audit.json"
fi
