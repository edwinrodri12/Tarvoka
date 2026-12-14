set -euo pipefail
if ! grep -Fq 'res://scripts/ui/InfantryGuardBodyPreset.gd' scripts/ui/BastionStudioAdapter.gd; then
  if grep -Fq '"guard_preset_sha256"' build/web/studio-version.json; then
    echo '::error::Guard preset manifest without runtime dependency' >&2
    exit 1
  fi
  exit 0
fi
test -s /tmp/tarvoka-guard-preset-tools.sha256
sha256sum -c /tmp/tarvoka-guard-preset-tools.sha256
out=build/qa/guard-body-preset-webgl
mkdir -p "$out"
cp build/web/studio-version.json build/web/index.pck "$out/"
test -x /tmp/tarvoka-guard-audit-venv/bin/python
/tmp/tarvoka-guard-audit-venv/bin/python -m unittest discover -s tools -p test_review_guard_body_preset_webgl.py -v 2>&1 | tee "$out/auditor-contract.log"
python3 -m http.server 8139 --bind 127.0.0.1 --directory build/web > /tmp/guard-body-preset-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for attempt in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null; then break; fi
  sleep 1
done
curl -fsS http://127.0.0.1:8139/studio-version.json -o /dev/null
GUARD_MODE_BASE=http://127.0.0.1:8139/ GUARD_MODE_MANIFEST=build/web/studio-version.json GUARD_MODE_PCK=build/web/index.pck node tools/check_guard_body_preset_webgl.cjs 2>&1 | tee "$out/pointer.log"
grep -Fq 'PASS GUARD BODY PRESET REAL WEBGL POINTER' "$out/pointer.log"
GITHUB_SHA="$(cat /tmp/tarvoka-studio-source-sha)" /tmp/tarvoka-guard-audit-venv/bin/python tools/review_guard_body_preset_webgl.py 2>&1 | tee "$out/independent-audit.log"
grep -Fq 'PASS independent Guard preset raster and pointer audit' "$out/independent-audit.log"
sha256sum -c /tmp/tarvoka-guard-preset-tools.sha256
cmp "$out/index.pck" build/web/index.pck
cmp "$out/studio-version.json" build/web/studio-version.json
cp /tmp/tarvoka-guard-preset-tools.sha256 "$out/"
mkdir -p build/qa/guard-preset-entry
node tools/check_guard_preset_entry_webgl.cjs 2>&1 | tee build/qa/guard-preset-entry/browser.log
grep -Fq 'PASS GUARD FULL BODY DIRECT MENU ENTRY' build/qa/guard-preset-entry/browser.log
mkdir -p build/qa/guard-preset-entry-replay
cp tools/check_guard_preset_entry_webgl.cjs build/web/studio-version.json build/qa/guard-preset-entry-replay/
(cd build/qa/guard-preset-entry-replay && sha256sum check_guard_preset_entry_webgl.cjs studio-version.json > SHA256SUMS)
