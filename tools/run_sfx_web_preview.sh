#!/usr/bin/env bash
# Exact branch-only shared Web preview; never deploys or replaces art checks.
set -euo pipefail
d=/tmp/tarvoka-m02-browser
p=build/qa/sfx-web-candidate
mkdir -p "$p"/{site,tools,evidence}
find build/web -maxdepth 1 -type f ! -name '.*' -exec cp -p {} "$p/site/" \;
for f in index.html index.js index.wasm index.pck studio-version.json; do
  test -s "$p/site/$f"
  cmp "build/web/$f" "$p/site/$f"
done
sha256sum -c "$d/tools.sha256" -c "$d/source.sha256"
cp "$d"/*.cjs "$d/run_sfx_web_preview.sh" "$p/tools/"
cp /tmp/tarvoka-sfx-evidence/source-commit.txt build/qa/sfx-web-pack.json "$p/"
(cd "$p" && find site tools -type f -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS && sha256sum -c SHA256SUMS)
test -s "$p/tools/studio_sfx_web_probe.cjs"
export M02_MANIFEST="$PWD/$p/site/studio-version.json"
export EXPECTED_M02_REVISION="$(python3 -c 'import json,os; print(json.load(open(os.environ["M02_MANIFEST"]))["m02_revision"])')"
export EXPECTED_M02_SOURCE="$(sha256sum scripts/ui/M02MissileBoatV1.gd | cut -d' ' -f1)"
export M02_STUDIO_BASE=http://127.0.0.1:8142/
export M02_EVIDENCE_DIR="$p/evidence"
npm install --no-save playwright-core pngjs
node "$p/tools/check_m02_studio.cjs" --self-test
TARVOKA_TEST_WORKLET_BROWSER=1 node --test "$p/tools/test_studio_sfx_web_probe.cjs" "$p/tools/test_studio_sfx_web_browser.cjs" "$p/tools/test_studio_sfx_web_worklet.cjs" 2>&1 | tee "$M02_EVIDENCE_DIR/probe-regressions.log"
python3 -m http.server 8142 --bind 127.0.0.1 --directory "$p/site" >/tmp/sfx-web-http.log 2>&1 &
server=$!
trap 'kill "$server" 2>/dev/null || true' EXIT
for attempt in $(seq 1 20); do
  curl -fsS http://127.0.0.1:8142/studio-version.json >/dev/null && break
  sleep 1
done
curl -fsS http://127.0.0.1:8142/studio-version.json >/dev/null
node "$p/tools/check_m02_studio.cjs" --audio-only 2>&1 | tee "$M02_EVIDENCE_DIR/browser.log"
grep -F 'PASS M02 WEB AUDIO:' "$M02_EVIDENCE_DIR/browser.log"
test -s "$M02_EVIDENCE_DIR/receipt.json"
node "$p/tools/audit_sfx_web_evidence.cjs" --self-test
node "$p/tools/audit_sfx_web_evidence.cjs" "$M02_EVIDENCE_DIR" "$M02_MANIFEST" > "$M02_EVIDENCE_DIR/independent-audio-replay.json"
(cd "$M02_EVIDENCE_DIR" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS && sha256sum -c SHA256SUMS)
# Complete the whole M02 damage/LOD/wreck contract against the same served
# exact package before unrelated art gates. Preserve the focused receipt.
export M02_EVIDENCE_DIR="$p/full-evidence"
mkdir -p "$M02_EVIDENCE_DIR"
node "$p/tools/check_m02_studio.cjs" 2>&1 | tee "$M02_EVIDENCE_DIR/browser.log"
grep -F 'PASS M02 REAL SHARED WEBGL:' "$M02_EVIDENCE_DIR/browser.log"
test -s "$M02_EVIDENCE_DIR/receipt.json"
node "$p/tools/audit_sfx_web_evidence.cjs" "$M02_EVIDENCE_DIR" "$M02_MANIFEST" --full > "$M02_EVIDENCE_DIR/independent-full-replay.json"
(cd "$M02_EVIDENCE_DIR" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS && sha256sum -c SHA256SUMS)
(cd "$p" && sha256sum -c SHA256SUMS)
