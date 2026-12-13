#!/usr/bin/env bash
# Exact Guard legacy replay gates, extracted from the Pages workflow.
set -euo pipefail
case "${1:?missing gate}" in
prepare)
rm -rf /tmp/tarvoka-guard-mask-modes
if grep -Fq 'InfantryGuardMaskStudioModes.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-mask-modes
  for file in check_guard_lower_face_webgl.cjs check_guard_mask_studio_modes_webgl.cjs review_guard_mask_studio_modes.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-mask-modes/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-mask-modes/$file"
  done
  node --check /tmp/tarvoka-guard-mask-modes/check_guard_mask_studio_modes_webgl.cjs
  (cd /tmp/tarvoka-guard-mask-modes && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-panel-modes
if grep -Fq 'InfantryGuardEarPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-panel-modes
  for file in check_guard_lower_face_webgl.cjs check_guard_ear_panel_webgl.cjs review_guard_mask_studio_modes.py review_guard_ear_panel_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-panel-modes/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-panel-modes/$file"
  done
  node --check /tmp/tarvoka-guard-panel-modes/check_guard_ear_panel_webgl.cjs
  (cd /tmp/tarvoka-guard-panel-modes && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-visor-replay
if grep -Fq 'InfantryGuardVisorLaminateReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-visor-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_visor_laminate_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-visor-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-visor-replay/$file"
  done
  node --check /tmp/tarvoka-guard-visor-replay/check_guard_visor_laminate_webgl.cjs
  (cd /tmp/tarvoka-guard-visor-replay && sha256sum *.cjs *.py > SHA256SUMS)
fi
rm -rf /tmp/tarvoka-guard-chest-replay
if grep -Fq 'InfantryGuardChestPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
  mkdir -p /tmp/tarvoka-guard-chest-replay
  for file in check_guard_lower_face_webgl.cjs check_guard_chest_panel_webgl.cjs review_guard_mask_studio_modes.py review_guard_visor_laminate_webgl.py review_guard_chest_panel_webgl.py; do
    test -s "hq-android-v15/tools/$file"
    cp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-chest-replay/$file"
    cmp "hq-android-v15/tools/$file" "/tmp/tarvoka-guard-chest-replay/$file"
  done
  node --check /tmp/tarvoka-guard-chest-replay/check_guard_chest_panel_webgl.cjs
  (cd /tmp/tarvoka-guard-chest-replay && sha256sum *.cjs *.py > SHA256SUMS)
fi
;;
build-mask)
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
cp /tmp/tarvoka-guard-legacy-replay.sh "$replay/guard_pages_legacy_replay.sh"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json *.sh > SHA256SUMS)
;;
build-ear)
set -euo pipefail
if ! grep -Fq '"guard_ear_panel_sha256"' build/web/studio-version.json; then
  if grep -Fq 'InfantryGuardEarPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
    echo 'Missing ear panel export provenance' >&2
    exit 1
  fi
  exit 0
fi
panel=/tmp/tarvoka-guard-panel-modes
out=build/qa/guard-ear-panel-webgl
mkdir -p "$out"
(cd "$panel" && sha256sum -c SHA256SUMS)
cmp "$panel/check_guard_lower_face_webgl.cjs" /tmp/tarvoka-guard-lower-face-webgl.cjs
cmp "$panel/review_guard_mask_studio_modes.py" /tmp/tarvoka-guard-mask-modes/review_guard_mask_studio_modes.py
python3 - <<'PY'
import hashlib,json
from pathlib import Path
m=json.loads(Path('build/web/studio-version.json').read_text())
root=Path('/tmp/tarvoka-guard-panel-modes')
for file,key in (('check_guard_ear_panel_webgl.cjs','guard_ear_panel_replay_sha256'),('review_guard_ear_panel_webgl.py','guard_ear_panel_audit_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256')):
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
node "$panel/check_guard_ear_panel_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD EAR PANEL REAL WEBGL POINTER' "$out/pointer.log"
cp build/web/studio-version.json "$out/"
/tmp/tarvoka-guard-audit-venv/bin/python "$panel/review_guard_ear_panel_webgl.py" "$out" --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck | tee "$out/independent-audit.json"
python3 -c 'import json; r=json.load(open("build/qa/guard-ear-panel-webgl/independent-audit.json")); assert r["bundle_checked"] is True and r["frames"]==10 and len(r["packed_scripts"]["resources"])==28'
replay=build/qa/guard-ear-panel-replay
mkdir -p "$replay"
cp "$panel"/*.cjs "$panel"/*.py build/web/studio-version.json scripts/ui/InfantryGuardEarPanelReview.gd scripts/ui/InfantryGuardHelmetPanelReview.gd "$out/independent-audit.json" "$replay/"
cp /tmp/tarvoka-guard-legacy-replay.sh "$replay/guard_pages_legacy_replay.sh"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json *.sh > SHA256SUMS)
;;
build-visor)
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
cp /tmp/tarvoka-guard-legacy-replay.sh "$replay/guard_pages_legacy_replay.sh"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json *.sh > SHA256SUMS)
;;
build-chest)
set -euo pipefail
if ! grep -Fq '"guard_chest_panel_sha256"' build/web/studio-version.json; then
  if grep -Fq 'InfantryGuardChestPanelReview.gd' scripts/ui/BastionStudioAdapter.gd; then
    echo 'Missing chest panel export provenance' >&2
    exit 1
  fi
  exit 0
fi
panel=/tmp/tarvoka-guard-chest-replay
out=build/qa/guard-chest-panel-webgl
mkdir -p "$out"
(cd "$panel" && sha256sum -c SHA256SUMS)
cmp "$panel/check_guard_lower_face_webgl.cjs" /tmp/tarvoka-guard-lower-face-webgl.cjs
cmp "$panel/review_guard_mask_studio_modes.py" /tmp/tarvoka-guard-mask-modes/review_guard_mask_studio_modes.py
cmp "$panel/review_guard_visor_laminate_webgl.py" /tmp/tarvoka-guard-visor-replay/review_guard_visor_laminate_webgl.py
python3 - <<'PY'
import hashlib,json
from pathlib import Path
m=json.loads(Path('build/web/studio-version.json').read_text())
root=Path('/tmp/tarvoka-guard-chest-replay')
for file,key in (('check_guard_chest_panel_webgl.cjs','guard_chest_panel_replay_sha256'),('review_guard_chest_panel_webgl.py','guard_chest_panel_audit_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256')):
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
node "$panel/check_guard_chest_panel_webgl.cjs" 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD CHEST PANEL REAL WEBGL POINTER' "$out/pointer.log"
cp build/web/studio-version.json "$out/"
/tmp/tarvoka-guard-audit-venv/bin/python "$panel/review_guard_chest_panel_webgl.py" "$out" --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck | tee "$out/independent-audit.json"
python3 -c 'import json; r=json.load(open("build/qa/guard-chest-panel-webgl/independent-audit.json")); assert r["bundle_checked"] is True and r["frames"]==10 and len(r["packed_scripts"]["resources"])==32'
replay=build/qa/guard-chest-panel-replay
mkdir -p "$replay"
cp "$panel"/*.cjs "$panel"/*.py build/web/studio-version.json scripts/ui/InfantryGuardChestPanelReview.gd scripts/ui/InfantryGuardVisorLaminateReview.gd scripts/ui/InfantryGuardHelmetPanelReview.gd scripts/ui/InfantryGuardEarPanelReview.gd "$out/independent-audit.json" "$replay/"
cp /tmp/tarvoka-guard-legacy-replay.sh "$replay/guard_pages_legacy_replay.sh"
(cd "$replay" && sha256sum *.cjs *.py *.gd *.json *.sh > SHA256SUMS)
;;
public-mask)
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
;;
public-ear)
set -euo pipefail
root=/tmp/guard-ear-panel-tested
(cd "$root" && sha256sum -c SHA256SUMS)
mkdir -p "$GUARD_MODE_EVIDENCE"
python3 - <<'PY'
import os,hashlib,json
from pathlib import Path
root=Path('/tmp/guard-ear-panel-tested')
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((root/'studio-version.json').read_text())
assert m==json.loads(Path('/tmp/guard-public-evidence/studio-version.json').read_text())
assert m['source_commit']==os.environ['EXPECTED_SOURCE'] and m['bundle_sha256']==os.environ['EXPECTED_BUNDLE'] and m['guard_ear_panel_sha256']==os.environ['EXPECTED_EAR'] and m['guard_helmet_panel_sha256']==os.environ['EXPECTED_HELMET']
for file,key in (('InfantryGuardEarPanelReview.gd','guard_ear_panel_sha256'),('InfantryGuardHelmetPanelReview.gd','guard_helmet_panel_sha256'),('check_guard_lower_face_webgl.cjs','guard_pointer_replay_sha256'),('check_guard_ear_panel_webgl.cjs','guard_ear_panel_replay_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256'),('review_guard_ear_panel_webgl.py','guard_ear_panel_audit_sha256')):
    assert digest(root/file)==m[key],file
assert digest(Path(os.environ['GUARD_MODE_PCK']))==m['bundle_sha256']
pre=json.loads((root/'independent-audit.json').read_text())
assert pre['bundle_checked'] is True and pre['frames']==10 and pre['source_commit']==m['source_commit'] and pre['bundle_sha256']==m['bundle_sha256'] and len(pre['packed_scripts']['resources'])==28
PY
cp "$GUARD_MODE_MANIFEST" "$GUARD_MODE_EVIDENCE/studio-version.json"
node "$root/check_guard_ear_panel_webgl.cjs" 2>&1 | tee "$GUARD_MODE_EVIDENCE/pointer.log"
grep -Fq 'PASS GUARD EAR PANEL REAL WEBGL POINTER' "$GUARD_MODE_EVIDENCE/pointer.log"
/tmp/guard-public-venv/bin/python "$root/review_guard_ear_panel_webgl.py" "$GUARD_MODE_EVIDENCE" --commit "$EXPECTED_SOURCE" --bundle "$GUARD_MODE_PCK" --base-url "$GUARD_MODE_BASE" | tee "$GUARD_MODE_EVIDENCE/independent-audit.json"
python3 - <<'PY'
import json,os
from pathlib import Path
pre=json.loads(Path('/tmp/guard-ear-panel-tested/independent-audit.json').read_text())
post=json.loads(Path(os.environ['GUARD_MODE_EVIDENCE'],'independent-audit.json').read_text())
assert post['bundle_checked'] is True and post['frames']==10 and post['packed_scripts']==pre['packed_scripts']
PY
cp "$root/SHA256SUMS" "$GUARD_MODE_EVIDENCE/"
;;
public-visor)
set -euo pipefail
root=/tmp/guard-visor-laminate-tested
(cd "$root" && sha256sum -c SHA256SUMS)
mkdir -p "$GUARD_MODE_EVIDENCE"
python3 - <<'PY'
import os,hashlib,json
from pathlib import Path
root=Path('/tmp/guard-visor-laminate-tested')
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
m=json.loads((root/'studio-version.json').read_text())
assert m==json.loads(Path('/tmp/guard-public-evidence/studio-version.json').read_text())
assert m['source_commit']==os.environ['EXPECTED_SOURCE'] and m['bundle_sha256']==os.environ['EXPECTED_BUNDLE'] and m['guard_visor_laminate_sha256']==os.environ['EXPECTED_VISOR'] and m['guard_helmet_panel_sha256']==os.environ['EXPECTED_HELMET'] and m['guard_ear_panel_sha256']==os.environ['EXPECTED_EAR']
for file,key in (('InfantryGuardVisorLaminateReview.gd','guard_visor_laminate_sha256'),('InfantryGuardHelmetPanelReview.gd','guard_helmet_panel_sha256'),('InfantryGuardEarPanelReview.gd','guard_ear_panel_sha256'),('check_guard_lower_face_webgl.cjs','guard_pointer_replay_sha256'),('check_guard_visor_laminate_webgl.cjs','guard_visor_laminate_replay_sha256'),('review_guard_mask_studio_modes.py','guard_mask_mode_audit_sha256'),('review_guard_visor_laminate_webgl.py','guard_visor_laminate_audit_sha256')):
    assert digest(root/file)==m[key],file
assert digest(Path(os.environ['GUARD_MODE_PCK']))==m['bundle_sha256']
pre=json.loads((root/'independent-audit.json').read_text())
assert pre['bundle_checked'] is True and pre['frames']==10 and pre['source_commit']==m['source_commit'] and pre['bundle_sha256']==m['bundle_sha256'] and len(pre['packed_scripts']['resources'])==30
PY
cp "$GUARD_MODE_MANIFEST" "$GUARD_MODE_EVIDENCE/studio-version.json"
node "$root/check_guard_visor_laminate_webgl.cjs" 2>&1 | tee "$GUARD_MODE_EVIDENCE/pointer.log"
grep -Fq 'PASS GUARD OPTICAL VISOR REAL WEBGL POINTER' "$GUARD_MODE_EVIDENCE/pointer.log"
/tmp/guard-public-venv/bin/python "$root/review_guard_visor_laminate_webgl.py" "$GUARD_MODE_EVIDENCE" --commit "$EXPECTED_SOURCE" --bundle "$GUARD_MODE_PCK" --base-url "$GUARD_MODE_BASE" | tee "$GUARD_MODE_EVIDENCE/independent-audit.json"
python3 - <<'PY'
import json,os
from pathlib import Path
pre=json.loads(Path('/tmp/guard-visor-laminate-tested/independent-audit.json').read_text())
post=json.loads(Path(os.environ['GUARD_MODE_EVIDENCE'],'independent-audit.json').read_text())
assert post['bundle_checked'] is True and post['frames']==10 and post['packed_scripts']==pre['packed_scripts']
PY
cp "$root/SHA256SUMS" "$GUARD_MODE_EVIDENCE/"
;;
public-chest)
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
;;
*) echo 'Unknown Guard replay gate' >&2; exit 2 ;;
esac
