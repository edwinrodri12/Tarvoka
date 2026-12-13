set -euo pipefail
if ! grep -Fq 'func _guard_web_controls_snapshot' scripts/ui/BastionStudioAdapter.gd; then
  echo 'Historical Studio has no experimental control evidence'
  exit 0
fi
test -s /tmp/tarvoka-guard-lower-face-webgl.cjs
sha256sum -c /tmp/tarvoka-guard-lower-face-webgl.sha256
mkdir -p build/qa/guard-lower-face-webgl
cp /tmp/tarvoka-guard-lower-face-webgl.cjs /tmp/tarvoka-guard-lower-face-webgl.sha256 build/web/studio-version.json build/qa/guard-lower-face-webgl/
python3 -m http.server 8139 --directory build/web > /tmp/guard-lower-face-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for attempt in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null; then break; fi
  sleep 1
done
curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null
node /tmp/tarvoka-guard-lower-face-webgl.cjs 2>&1 | tee build/qa/guard-lower-face-webgl/pointer.log
grep -Fq 'PASS GUARD LOWER FACE REAL WEBGL POINTER' build/qa/guard-lower-face-webgl/pointer.log
if test -s /tmp/tarvoka-guard-pointer-audit.py; then
  test -x /tmp/tarvoka-guard-audit-venv/bin/python
  /tmp/tarvoka-guard-audit-venv/bin/python /tmp/tarvoka-guard-pointer-audit.py build/qa/guard-lower-face-webgl --commit "$(cat /tmp/tarvoka-studio-source-sha)" --bundle build/web/index.pck > /tmp/guard-pointer-independent.json
  python3 - <<'PY'
import json
from pathlib import Path
receipt = json.loads(Path('/tmp/guard-pointer-independent.json').read_text())
assert receipt['strict'] is True and receipt['bundle_checked'] is True
print('PASS independent Guard pointer raster and activation proof')
PY
  cp /tmp/guard-pointer-independent.json /tmp/tarvoka-guard-pointer-audit.py build/qa/guard-lower-face-webgl/
elif grep -Fq '"guard_pointer_audit_sha256"' build/web/studio-version.json; then
  echo 'Missing required independent Guard pointer audit' >&2
  exit 1
fi
