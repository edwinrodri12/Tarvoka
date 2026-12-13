#!/usr/bin/env bash
set -euo pipefail
if ! grep -Fq '"guard_shoulder_panel_sha256"' build/web/studio-version.json; then
  if grep -Fq 'InfantryGuardShoulderPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
    echo 'Missing shoulder panel export provenance' >&2
    exit 1
  fi
  exit 0
fi
panel=/tmp/tarvoka-guard-shoulder-panel-replay
out=build/qa/guard-shoulder-panel-webgl
mkdir -p "$out"
(cd "$panel" && sha256sum -c SHA256SUMS)
cmp "$panel/check_guard_lower_face_webgl.cjs" /tmp/tarvoka-guard-lower-face-webgl.cjs
cmp "$panel/review_guard_mask_studio_modes.py" /tmp/tarvoka-guard-mask-modes/review_guard_mask_studio_modes.py
cmp "$panel/review_guard_visor_laminate_webgl.py" /tmp/tarvoka-guard-visor-replay/review_guard_visor_laminate_webgl.py
cmp "$panel/review_guard_chest_panel_webgl.py" /tmp/tarvoka-guard-chest-replay/review_guard_chest_panel_webgl.py
cmp "$panel/review_guard_pack_textile_webgl.py" /tmp/tarvoka-guard-pack-textile-replay/review_guard_pack_textile_webgl.py
python3 - <<'PY'
import hashlib,json
from pathlib import Path
m=json.loads(Path('build/web/studio-version.json').read_text())
root=Path('/tmp/tarvoka-guard-shoulder-panel-replay')
for file,key in (('check_guard_shoulder_panel_webgl.cjs','guard_shoulder_panel_replay_sha256'),('review_guard_shoulder_panel_webgl.py','guard_shoulder_panel_audit_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256'),('review_guard_chest_panel_webgl.py','guard_chest_panel_audit_sha256'),('review_guard_pack_textile_webgl.py','guard_pack_textile_audit_sha256'),('run_guard_shoulder_shared.sh','guard_shoulder_shared_gate_sha256'),('run_guard_shoulder_public.sh','guard_shoulder_public_gate_sha256')):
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
node "$panel/check_guard_shoulder_panel_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD SHOULDER PANEL REAL WEBGL POINTER' "$out/pointer.log"
cp build/web/studio-version.json "$out/"
/tmp/tarvoka-guard-audit-venv/bin/python "$panel/review_guard_shoulder_panel_webgl.py" "$out" --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck --source-root . | tee "$out/independent-audit.json"
python3 -c 'import json; r=json.load(open("build/qa/guard-shoulder-panel-webgl/independent-audit.json")); assert r["bundle_checked"] is True and r["source_checked"] is True and r["frames"]==10 and len(r["packed_scripts"]["resources"])==36'
replay=build/qa/guard-shoulder-panel-replay
mkdir -p "$replay"
cp "$panel"/*.cjs "$panel"/*.py "$panel"/*.sh build/web/studio-version.json scripts/ui/InfantryGuardShoulderPanelReview.gd scripts/ui/InfantryGuardPackTextileReview.gd scripts/ui/InfantryGuardChestPanelReview.gd scripts/ui/InfantryGuardVisorLaminateReview.gd scripts/ui/InfantryGuardHelmetPanelReview.gd scripts/ui/InfantryGuardEarPanelReview.gd "$out/independent-audit.json" "$replay/"
if grep -Eq '"guard_(sole_surface|equipment_shell)_sha256"' build/web/studio-version.json; then
  python3 -c 'import hashlib,json,sys; from pathlib import Path; p,m=sys.argv[1:]; assert hashlib.sha256(Path(p).read_bytes()).hexdigest()==json.loads(Path(m).read_text())["guard_body_gate_sha256"]' "$panel/run_guard_combined_body_gate.sh" build/web/studio-version.json
  bash "$panel/run_guard_combined_body_gate.sh" shared "$panel" "$out/body" "$replay"
fi
(cd "$replay" && sha256sum *.cjs *.py *.sh *.gd *.json > SHA256SUMS)
