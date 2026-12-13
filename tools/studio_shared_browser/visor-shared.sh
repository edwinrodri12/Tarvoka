set -euo pipefail
if ! grep -Fq '"guard_visor_laminate_sha256"' build/web/studio-version.json; then
  if grep -Fq 'InfantryGuardVisorLaminateReview.gd' scripts/ui/BastionStudioAdapter.gd; then
    echo 'Missing optical visor export provenance' >&2
    exit 1
  fi
  exit 0
fi
panel=/tmp/tarvoka-guard-visor-replay
out=build/qa/guard-visor-laminate-webgl
mkdir -p "$out"
(cd "$panel" && sha256sum -c SHA256SUMS)
cmp "$panel/check_guard_lower_face_webgl.cjs" /tmp/tarvoka-guard-lower-face-webgl.cjs
cmp "$panel/review_guard_mask_studio_modes.py" /tmp/tarvoka-guard-mask-modes/review_guard_mask_studio_modes.py
python3 - <<'PY'
import hashlib,json
from pathlib import Path
m=json.loads(Path('build/web/studio-version.json').read_text())
root=Path('/tmp/tarvoka-guard-visor-replay')
for file,key in (('check_guard_visor_laminate_webgl.cjs','guard_visor_laminate_replay_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256')):
    assert hashlib.sha256((root/file).read_bytes()).hexdigest()==m[key]
PY
python3 -m http.server 8139 --bind 127.0.0.1 --directory build/web >/tmp/guard-panel-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for attempt in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null; then break; fi
  sleep 1
done
curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null
node "$panel/check_guard_visor_laminate_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD OPTICAL VISOR REAL WEBGL POINTER' "$out/pointer.log"
cp build/web/studio-version.json "$out/"
/tmp/tarvoka-guard-audit-venv/bin/python "$panel/review_guard_visor_laminate_webgl.py" "$out" --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck | tee "$out/independent-audit.json"
python3 -c 'import json; r=json.load(open("build/qa/guard-visor-laminate-webgl/independent-audit.json")); assert r["bundle_checked"] is True and r["frames"]==10 and len(r["packed_scripts"]["resources"])==30'
replay=build/qa/guard-visor-laminate-replay
mkdir -p "$replay"
cp "$panel"/*.cjs "$panel"/*.py build/web/studio-version.json scripts/ui/InfantryGuardVisorLaminateReview.gd scripts/ui/InfantryGuardHelmetPanelReview.gd scripts/ui/InfantryGuardEarPanelReview.gd "$out/independent-audit.json" "$replay/"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json > SHA256SUMS)
