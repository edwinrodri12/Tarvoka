set -euo pipefail
if ! grep -Fq '"guard_mask_studio_modes_sha256"' build/web/studio-version.json; then
  if grep -Fq 'InfantryGuardMaskStudioModes.gd' scripts/ui/BastionStudioAdapter.gd; then
    echo 'Missing four-mode mask export provenance' >&2
    exit 1
  fi
  exit 0
fi
mode_dir=/tmp/tarvoka-guard-mask-modes
out=build/qa/guard-mask-studio-webgl
mkdir -p "$out"
(cd "$mode_dir" && sha256sum -c SHA256SUMS)
cmp "$mode_dir/check_guard_lower_face_webgl.cjs" /tmp/tarvoka-guard-lower-face-webgl.cjs
python3 - <<'PY'
import hashlib, json
from pathlib import Path
m=json.loads(Path('build/web/studio-version.json').read_text())
root=Path('/tmp/tarvoka-guard-mask-modes')
for n,k in (('check_guard_mask_studio_modes_webgl.cjs','guard_mask_mode_replay_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256')):
    assert hashlib.sha256((root/n).read_bytes()).hexdigest()==m[k]
PY
python3 -m http.server 8139 --bind 127.0.0.1 --directory build/web > /tmp/guard-mask-mode-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for attempt in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null; then break; fi
  sleep 1
done
curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null
node "$mode_dir/check_guard_mask_studio_modes_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD FOUR NATIVE MASK STUDIO MODES REAL WEBGL POINTER' "$out/pointer.log"
test -x /tmp/tarvoka-guard-audit-venv/bin/python
cp build/web/studio-version.json "$out/"
/tmp/tarvoka-guard-audit-venv/bin/python "$mode_dir/review_guard_mask_studio_modes.py" "$out" --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck | tee "$out/independent-audit.json"
python3 -c 'import json; r=json.load(open("build/qa/guard-mask-studio-webgl/independent-audit.json")); assert r["bundle_checked"] is True and r["frames"] == 18 and len(r["packed_scripts"]["resources"]) == 24'
cp "$mode_dir"/*.cjs "$mode_dir"/*.py "$mode_dir/SHA256SUMS" "$out/"
replay=build/qa/guard-mask-mode-replay
mkdir -p "$replay"
cp "$mode_dir"/*.cjs "$mode_dir"/*.py build/web/studio-version.json scripts/ui/InfantryGuardMaskStudioModes.gd "$out/independent-audit.json" "$replay/"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json > SHA256SUMS)
