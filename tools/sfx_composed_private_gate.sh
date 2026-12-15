#!/usr/bin/env bash
# Isolated orchestration for the exact historical/shared Studio assembly.
# No Pages upload, deployment, gameplay changes or alternative viewer.
set -euo pipefail
d=/tmp/tarvoka-sfx-composed-private
case "${1:-}" in
  prepare)
    src="${2:?selected source checkout}"
    test "$(git -C "$src" rev-parse HEAD)" = "${SFX_QA_SOURCE:?source pin}"
    test ! -e "$d"
    mkdir -p "$d" scripts/audio /tmp/tarvoka-sfx-evidence /tmp/tarvoka-sfx-bake
    for stem in SfxBankV1 SfxProfilesV1 SfxPlayerV1 SfxMixerV1 SfxRigClockV1 SfxNativeLeaseV1; do
      cp "$src/scripts/audio/$stem.gd" scripts/audio/
      cmp "$src/scripts/audio/$stem.gd" "scripts/audio/$stem.gd"
    done
    (cd "$src" && sha256sum scripts/audio/Sfx{Bank,Profiles,Player,Mixer,RigClock,NativeLease}V1.gd scripts/ui/M08StudioControlsV1.gd tests/test_m08_shared_studio_v15.gd) > /tmp/tarvoka-sfx-evidence/source-sha256.txt
    sha256sum -c /tmp/tarvoka-sfx-evidence/source-sha256.txt
    cp "$src/tests/test_sfx_m08_preview.gd" "$d/"
    cmp "$src/tests/test_sfx_m08_preview.gd" "$d/test_sfx_m08_preview.gd"
    printf "%s\n" "$SFX_QA_SOURCE" > /tmp/tarvoka-sfx-evidence/source-commit.txt
    for f in test_sfx_shared_naval_studio.gd test_sfx_service_studio.gd test_sfx_naval_studio_pause.gd; do
      cp "$src/tests/$f" "/tmp/$f"
      cmp "$src/tests/$f" "/tmp/$f"
    done
    sha256sum /tmp/test_sfx_naval_studio_pause.gd /tmp/test_sfx_shared_naval_studio.gd > /tmp/tarvoka-sfx-evidence/naval-pause-test.sha256
    cp "$src/tests/test_sfx_m02_studio.gd" /tmp/tarvoka-sfx-m02-studio.gd
    sha256sum /tmp/tarvoka-sfx-m02-studio.gd > /tmp/tarvoka-sfx-evidence/m02-test-sha256.txt
    for p in tools/bake_sfx_bank.gd tools/audit_sfx_pack.py tools/test_audit_sfx_pack.py tests/test_sfx_baked_bank.gd docs/sfx_pcm_v32_reference.json; do
      cp "$src/$p" "/tmp/tarvoka-sfx-bake/$(basename "$p")"
      cmp "$src/$p" "/tmp/tarvoka-sfx-bake/$(basename "$p")"
    done
    cp "$src/scripts/ui/UnitArtStudioWeb.gd" "$d/source-inspector.gd"
    cp "$src/tools/patch_studio_sfx_overlay.py" "$d/"
    for f in archive_sfx_web_candidate.py test_archive_sfx_web_candidate.py test_patch_studio_sfx_overlay.py; do
      cp "$src/tools/$f" "$d/"
      cmp "$src/tools/$f" "$d/$f"
    done
    (cd "$d" && python3 -B -m unittest -v test_archive_sfx_web_candidate test_patch_studio_sfx_overlay)
    for f in shared_audio_pages_gate.sh sfx_a06_m04_pages_gate.sh sfx_composed_private_gate.sh check_a04_reconciled_audio_web.cjs studio_sfx_web_worklet.cjs studio_sfx_web_probe.cjs check_a08_shared_webgl.cjs; do
      cp "$src/tools/$f" "$d/"
      cmp "$src/tools/$f" "$d/$f"
    done
    test -s /tmp/tarvoka-m02-browser/check_m02_studio.cjs
    for f in studio_sfx_web_probe.cjs studio_sfx_web_worklet.cjs audit_sfx_web_evidence.cjs check_m02_studio_pause.cjs naval_pause_audio.cjs; do
      cp "$src/tools/$f" /tmp/tarvoka-m02-browser/
      cmp "$src/tools/$f" "/tmp/tarvoka-m02-browser/$f"
    done
    sha256sum /tmp/tarvoka-m02-browser/*.cjs > /tmp/tarvoka-m02-browser/tools.sha256
    test -s /tmp/tarvoka-m06-browser/check_m06_studio.cjs
    for f in check_m06_studio.cjs check_a08_shared_webgl.cjs naval_pause_audio.cjs studio_sfx_web_probe.cjs studio_sfx_web_worklet.cjs m06_webgl_gate.sh; do
      cmp "$src/tools/$f" "/tmp/tarvoka-m06-browser/$f"
    done
    grep -Fq "pause_dispatch_schema:1" /tmp/tarvoka-m06-browser/check_m06_studio.cjs
    node /tmp/tarvoka-m06-browser/check_m06_studio.cjs --self-test
    node /tmp/tarvoka-m06-browser/naval_pause_audio.cjs --self-test
    sha256sum -c /tmp/tarvoka-m06-browser/tools.sha256
    (cd "$d" && sha256sum *.cjs *.sh *.py *.gd > SHA256SUMS)
    EXPECTED_SOURCE="$SFX_QA_SOURCE" bash "$d/sfx_a06_m04_pages_gate.sh" prepare "$src"
    node "$d/check_a04_reconciled_audio_web.cjs" --self-test
    ;;
  overlay)
    (cd "$d" && sha256sum -c SHA256SUMS)
    python3 "$d/patch_studio_sfx_overlay.py" --base scripts/ui/UnitArtStudioWeb.gd --source "$d/source-inspector.gd"
    grep -Fq "func _sfx_preview_pause()" scripts/ui/UnitArtStudioWeb.gd
    test "$(grep -Fc 'visibility_changed.connect(_sfx_preview_visibility_changed)' scripts/ui/UnitArtStudioWeb.gd)" = 1
    test "$(grep -Fc 'func _sfx_preview_visibility_changed() -> void:' scripts/ui/UnitArtStudioWeb.gd)" = 1
    grep -Fq "_sfx_preview_tick(ratio)" scripts/ui/UnitArtStudioWeb.gd
    ;;
  native)
    (cd "$d" && sha256sum -c SHA256SUMS)
    sha256sum -c /tmp/tarvoka-sfx-evidence/naval-pause-test.sha256
    bash "$d/shared_audio_pages_gate.sh" native
    sha256sum -c /tmp/tarvoka-sfx-evidence/naval-pause-test.sha256
    cmp /tmp/test_sfx_shared_naval_studio.gd tests/test_sfx_shared_naval_studio.gd
    grep -Fx 'Shared Studio unavailable preview: 9 checks, zero failures' /tmp/studio-pages-sfx-shared_naval.log
    grep -Fx 'Shared Studio hidden preview: 9 checks, zero failures' /tmp/studio-pages-sfx-shared_naval.log
    # Require the actual assembled host test with audio, not only visual proof.
    sha256sum -c /tmp/tarvoka-sfx-evidence/source-sha256.txt
    grep -Fx 'PASS M08 SHARED AUDIO: exact motor continuity, native tabs and role retirement, desktop/mobile, owner cleanup' build/qa/m08-shared/native.log
    if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use' build/qa/m08-shared/native.log; then exit 1; fi
    cp "$d/test_sfx_m08_preview.gd" tests/
    cmp "$d/test_sfx_m08_preview.gd" tests/test_sfx_m08_preview.gd
    export XDG_DATA_HOME="${RUNNER_TEMP:?private runner temp}/m08-composed-audio"
    mkdir -p "$XDG_DATA_HOME"
    timeout 240s xvfb-run -a -s '-screen 0 1280x720x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_sfx_m08_preview.gd 2>&1 | tee /tmp/studio-pages-sfx-m08-preview.log
    grep -Fx 'M08 preview SFX: checks=53 failures=0' /tmp/studio-pages-sfx-m08-preview.log
    grep -Fx 'M08 unavailable preview: 9 checks, zero failures' /tmp/studio-pages-sfx-m08-preview.log
    if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use' /tmp/studio-pages-sfx-m08-preview.log; then exit 1; fi
    cp build/qa/m08-shared/native.log /tmp/tarvoka-sfx-evidence/m08-shared-native.log
    EXPECTED_SOURCE="$SFX_QA_SOURCE" bash "$d/sfx_a06_m04_pages_gate.sh" native
    ;;
  pack)
    (cd "$d" && sha256sum -c SHA256SUMS)
    bash "$d/shared_audio_pages_gate.sh" pack
    test -s build/qa/sfx-web-pack.json
    ;;
  archive)
    (cd "$d" && sha256sum -c SHA256SUMS)
    test "$EXPECTED_SOURCE" = "$SFX_QA_SOURCE"
    sha256sum -c /tmp/tarvoka-m06-browser/tools.sha256
    sha256sum -c /tmp/tarvoka-m06-browser/source.sha256
    python3 "$d/archive_sfx_web_candidate.py" capture build/web /tmp/tarvoka-m06-browser build/qa/sfx-private-diagnostic --source "$EXPECTED_SOURCE" --bundle "$EXPECTED_BUNDLE"
    python3 "$d/archive_sfx_web_candidate.py" verify build/qa/sfx-private-diagnostic --source "$EXPECTED_SOURCE" --bundle "$EXPECTED_BUNDLE"
    ;;
  a06-m04)
    (cd "$d" && sha256sum -c SHA256SUMS)
    test "$EXPECTED_SOURCE" = "$SFX_QA_SOURCE"
    test "$(sha256sum build/web/index.pck | cut -d" " -f1)" = "$EXPECTED_BUNDLE"
    npm install --no-save playwright-core@1.51.0 pngjs@7.0.0
    bash "$d/sfx_a06_m04_pages_gate.sh" browser
    ;;
  a04)
    (cd "$d" && sha256sum -c SHA256SUMS)
    test "$EXPECTED_SOURCE" = "$SFX_QA_SOURCE"
    test "$(sha256sum build/web/index.pck | cut -d" " -f1)" = "$EXPECTED_BUNDLE"
    npm install --no-save playwright-core@1.51.0 pngjs@7.0.0
    # A04 uses the same root PCK, not a second export. This identity is
    # private QA metadata only, generated after the exact publisher manifest.
    python3 - <<'PY'
import hashlib, json, os
from pathlib import Path
root=Path('build/web')
files={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(root.iterdir()) if p.is_file()}
assert files['index.pck']==os.environ['EXPECTED_BUNDLE']
manifest=json.loads((root/'studio-version.json').read_text())
assert manifest['source_commit']==os.environ['EXPECTED_SOURCE']
assert manifest['bundle_sha256']==os.environ['EXPECTED_BUNDLE']
target=root/'a04-qa-identity.json'
with target.open('x') as f:
    json.dump({'source_commit':manifest['source_commit'],'bundle_sha256':manifest['bundle_sha256'],'files':files,'published':False},f,indent=2)
PY
    export A04_EXPECTED_SOURCE="$EXPECTED_SOURCE" A04_EXPECTED_BUNDLE="$EXPECTED_BUNDLE"
    export A04_STUDIO_URL=http://127.0.0.1:8151/index.html TARVOKA_A04_HELPERS="$d"
    export TARVOKA_A04_AUDIO_OUT="$PWD/build/qa/a04-composed-audio"
    mkdir -p "$TARVOKA_A04_AUDIO_OUT"
    python3 -m http.server 8151 --bind 127.0.0.1 --directory build/web > "$TARVOKA_A04_AUDIO_OUT/http.log" 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null || true' EXIT
    for attempt in $(seq 1 30); do
      kill -0 "$server"
      if curl -fsS "$A04_STUDIO_URL" >/dev/null; then break; fi
      sleep 1
    done
    kill -0 "$server"
    curl -fsS "$A04_STUDIO_URL" >/dev/null
    timeout 500s node "$d/check_a04_reconciled_audio_web.cjs" | tee "$TARVOKA_A04_AUDIO_OUT/browser.log"
    grep -F "PASS A04 actual Web Audio destination: 34 active/quiet windows" "$TARVOKA_A04_AUDIO_OUT/browser.log"
    test -s "$TARVOKA_A04_AUDIO_OUT/receipt.json"
    cp build/web/a04-qa-identity.json "$TARVOKA_A04_AUDIO_OUT/"
    export A04_EXPECTED_PCK_BYTES="$(stat -c %s build/web/index.pck)"
    node "$d/check_a04_reconciled_audio_web.cjs" --replay | tee "$TARVOKA_A04_AUDIO_OUT/replay.log"
    grep -F "PASS independent A04 Web destination replay: 34 raw windows" "$TARVOKA_A04_AUDIO_OUT/replay.log"
    mkdir "$TARVOKA_A04_AUDIO_OUT/checker"
    cp "$d"/*.cjs "$TARVOKA_A04_AUDIO_OUT/checker/"
    (cd "$TARVOKA_A04_AUDIO_OUT" && sha256sum *.json checker/*.cjs > SHA256SUMS && sha256sum -c SHA256SUMS)
    ;;
  m02)
    (cd "$d" && sha256sum -c SHA256SUMS)
    bash "$d/shared_audio_pages_gate.sh" m02-pre
    ;;
  *) echo "invalid private composed QA phase" >&2; exit 2;;
esac
