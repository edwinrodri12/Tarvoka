#!/usr/bin/env bash
# M06-only extracted gates; exact tested script is hashed and archived.
set -euo pipefail
case "${1:-}" in
  prepare)
    test -s hq-android-v15/scripts/ui/M06SubmarineV1.gd
    cp hq-android-v15/scripts/ui/M06SubmarineV1.gd scripts/ui/
    cmp -s hq-android-v15/scripts/ui/M06SubmarineV1.gd scripts/ui/M06SubmarineV1.gd
    mkdir -p tests /tmp/tarvoka-m06-browser
    cp hq-android-v15/tests/test_m06_shared_studio.gd tests/
    cp hq-android-v15/tools/check_m06_studio.cjs hq-android-v15/tools/check_a08_shared_webgl.cjs /tmp/tarvoka-m06-browser/
    if grep -Fq "require('./naval_pause_audio.cjs')" /tmp/tarvoka-m06-browser/check_m06_studio.cjs; then
      for helper in naval_pause_audio.cjs studio_sfx_web_probe.cjs studio_sfx_web_worklet.cjs; do
        test -s "hq-android-v15/tools/$helper"
        cp "hq-android-v15/tools/$helper" /tmp/tarvoka-m06-browser/
        cmp "hq-android-v15/tools/$helper" "/tmp/tarvoka-m06-browser/$helper"
      done
    fi
    sha256sum tests/test_m06_shared_studio.gd > /tmp/tarvoka-m06-browser/native-test.sha256
    cp hq-android-v15/tools/m06_webgl_gate.sh /tmp/tarvoka-m06-browser/
    cmp -s hq-android-v15/tools/m06_webgl_gate.sh /tmp/tarvoka-m06-browser/m06_webgl_gate.sh
    sha256sum /tmp/tarvoka-m06-browser/*.cjs /tmp/tarvoka-m06-browser/m06_webgl_gate.sh > /tmp/tarvoka-m06-browser/tools.sha256
    if grep -Fq 'res://scripts/ui/M06BattleActionsV1.gd' scripts/ui/BattleTerrain3D.gd; then
      test -s hq-android-v15/scripts/ui/M06BattleActionsV1.gd
      cp hq-android-v15/scripts/ui/M06BattleActionsV1.gd scripts/ui/
      cmp -s hq-android-v15/scripts/ui/M06BattleActionsV1.gd scripts/ui/M06BattleActionsV1.gd
      sha256sum scripts/ui/M06SubmarineV1.gd scripts/ui/M06BattleActionsV1.gd > /tmp/tarvoka-m06-browser/source.sha256
    else
      sha256sum scripts/ui/M06SubmarineV1.gd > /tmp/tarvoka-m06-browser/source.sha256
    fi
    ;;
  pre)
    set -euo pipefail
    if ! grep -Fq '"m06_revision"' build/web/studio-version.json; then
      if grep -Fq 'res://scripts/ui/M06SubmarineV1.gd' scripts/ui/UnitModels3D.gd; then exit 1; fi
      exit 0
    fi
    sha256sum -c /tmp/tarvoka-m06-browser/tools.sha256
    sha256sum -c /tmp/tarvoka-m06-browser/source.sha256
    node --check /tmp/tarvoka-m06-browser/check_m06_studio.cjs
    node /tmp/tarvoka-m06-browser/check_m06_studio.cjs --self-test
    if test -s /tmp/tarvoka-m06-browser/naval_pause_audio.cjs; then
      node /tmp/tarvoka-m06-browser/naval_pause_audio.cjs --self-test
    fi
    export M06_MANIFEST="$PWD/build/web/studio-version.json"
    export EXPECTED_M06_REVISION="$(python3 -c 'import json,os; print(json.load(open(os.environ["M06_MANIFEST"]))["m06_revision"])')"
    export EXPECTED_M06_SOURCE="$(sha256sum scripts/ui/M06SubmarineV1.gd | cut -d' ' -f1)"
    if test -s scripts/ui/M06BattleActionsV1.gd; then export EXPECTED_M06_COMBAT_SOURCE="$(sha256sum scripts/ui/M06BattleActionsV1.gd | cut -d' ' -f1)"; fi
    npm install --no-save playwright-core pngjs
    mkdir -p build/qa/m06-browser
    python3 -m http.server 8146 --bind 127.0.0.1 --directory build/web >/tmp/m06-http.log 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null || true' EXIT
    for attempt in $(seq 1 20); do curl -fsS http://127.0.0.1:8146/studio-version.json >/dev/null && break; sleep 1; done
    curl -fsS http://127.0.0.1:8146/studio-version.json >/dev/null
    node /tmp/tarvoka-m06-browser/check_m06_studio.cjs | tee build/qa/m06-browser/browser.log
    grep -F 'PASS M06 REAL SHARED WEBGL' build/qa/m06-browser/browser.log
    test -s build/qa/m06-browser/receipt.json
    if test -s /tmp/tarvoka-m06-browser/naval_pause_audio.cjs; then
      grep -F 'PASS M06 NAVAL PAUSE AUDIO:' build/qa/m06-browser/browser.log
      dispatch_args=()
      if grep -Fq 'pause_dispatch_schema:1' /tmp/tarvoka-m06-browser/check_m06_studio.cjs; then
        dispatch_args=(--require-dispatch)
      fi
      node /tmp/tarvoka-m06-browser/naval_pause_audio.cjs build/qa/m06-browser "$M06_MANIFEST" submarine "${dispatch_args[@]}" > build/qa/m06-browser/independent-pause-replay.json
    fi
    mkdir -p build/qa/m06-replay
    cp /tmp/tarvoka-m06-browser/*.cjs /tmp/tarvoka-m06-browser/m06_webgl_gate.sh build/qa/m06-replay/
    cp build/web/studio-version.json build/qa/m06-replay/
    cp build/qa/m06-browser/receipt.json build/qa/m06-replay/
    (cd build/qa/m06-replay && sha256sum *.cjs m06_webgl_gate.sh studio-version.json receipt.json > SHA256SUMS && sha256sum -c SHA256SUMS)
    echo "replay_sha256=$(sha256sum build/qa/m06-replay/SHA256SUMS | cut -d' ' -f1)" >> "$GITHUB_OUTPUT"
    ;;
  public)
    set -euo pipefail
    test "$(sha256sum /tmp/m06-tested/SHA256SUMS | cut -d' ' -f1)" = "$EXPECTED_REPLAY"
    (cd /tmp/m06-tested && sha256sum -c SHA256SUMS)
    export EXPECTED_M06_REVISION="$(python3 -c 'import json,os; print(json.load(open(os.environ["M06_MANIFEST"]))["m06_revision"])')"
    export EXPECTED_M06_SOURCE="$(python3 -c 'import json,os; print(json.load(open(os.environ["M06_MANIFEST"]))["m06_source_sha256"])')"
    export EXPECTED_M06_COMBAT_SOURCE="$(python3 -c 'import json,os; print(json.load(open(os.environ["M06_MANIFEST"])).get("m06_combat_source_sha256",""))')"
    npm install --no-save playwright-core pngjs
    mkdir -p "$M06_EVIDENCE_DIR"
    node /tmp/m06-tested/check_m06_studio.cjs | tee "$M06_EVIDENCE_DIR/browser.log"
    grep -F 'PASS M06 REAL SHARED WEBGL' "$M06_EVIDENCE_DIR/browser.log"
    test -s "$M06_EVIDENCE_DIR/receipt.json"
    if test -s /tmp/m06-tested/naval_pause_audio.cjs; then
      grep -F 'PASS M06 NAVAL PAUSE AUDIO:' "$M06_EVIDENCE_DIR/browser.log"
      node /tmp/m06-tested/naval_pause_audio.cjs "$M06_EVIDENCE_DIR" "$M06_MANIFEST" submarine > "$M06_EVIDENCE_DIR/independent-pause-replay.json"
    fi
    ;;
  *) echo 'Expected prepare, pre or public' >&2; exit 2 ;;
esac
