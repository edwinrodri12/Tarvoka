#!/usr/bin/env bash
# Private gate for the existing assembled shared Studio; never publishes Pages.
set -euo pipefail
d=/tmp/tarvoka-a06-m04-audio
case "${1:-}" in
  prepare)
    src="${2:?exact source checkout required}"
    test "$(git -C "$src" rev-parse HEAD)" = "${EXPECTED_SOURCE:?exact source SHA required}"
    test ! -e "$d"
    mkdir -p "$d"
    for f in check_a06_m04_audio_web.cjs studio_sfx_web_probe.cjs studio_sfx_web_worklet.cjs check_a08_shared_webgl.cjs; do
      cp "$src/tools/$f" "$d/$f"
      cmp "$src/tools/$f" "$d/$f"
    done
    cp "$src/tests/test_sfx_a06_m04_preview.gd" "$d/"
    cmp "$src/tests/test_sfx_a06_m04_preview.gd" "$d/test_sfx_a06_m04_preview.gd"
    printf "%s\n" "$EXPECTED_SOURCE" > "$d/source.txt"
    (cd "$d" && sha256sum *.cjs *.gd source.txt > SHA256SUMS)
    node --check "$d/check_a06_m04_audio_web.cjs"
    node "$d/check_a06_m04_audio_web.cjs" --self-test
    ;;
  native)
    (cd "$d" && sha256sum -c SHA256SUMS)
    test "$(cat "$d/source.txt")" = "${EXPECTED_SOURCE:?exact source SHA required}"
    test -s scripts/ui/M04StudioControlsV1.gd
    grep -Fq "func _sfx_preview_pause()" scripts/ui/UnitArtStudioWeb.gd
    mkdir -p tests build/qa/a06-m04-audio-native
    cp "$d/test_sfx_a06_m04_preview.gd" tests/
    cmp "$d/test_sfx_a06_m04_preview.gd" tests/test_sfx_a06_m04_preview.gd
    timeout 240s xvfb-run -a -s "-screen 0 1280x720x24" env LIBGL_ALWAYS_SOFTWARE=1 "${GODOT_BIN:-/tmp/Godot_v4.3-stable_linux.x86_64}" --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_sfx_a06_m04_preview.gd -- --require-composed 2>&1 | tee build/qa/a06-m04-audio-native/native.log
    grep -E "^A06/M04 preview audio: checks=[1-9][0-9]* failures=0$" build/qa/a06-m04-audio-native/native.log
    if grep -E "SCRIPT ERROR:|ERROR:|Parse Error:|ObjectDB instances leaked" build/qa/a06-m04-audio-native/native.log; then exit 1; fi
    ;;
  browser)
    (cd "$d" && sha256sum -c SHA256SUMS)
    test "$(cat "$d/source.txt")" = "${EXPECTED_SOURCE:?exact source SHA required}"
    test "$(sha256sum build/web/index.pck | cut -d" " -f1)" = "${EXPECTED_BUNDLE:?exact bundle SHA required}"
    test -s build/web/studio-version.json
    export EXPECTED_A06_ADAPTER="$(sha256sum scripts/ui/BastionStudioAdapter.gd | cut -d" " -f1)"
    export EXPECTED_M04_CONTROLS="$(sha256sum scripts/ui/M04StudioControlsV1.gd | cut -d" " -f1)"
    export A06_M04_MANIFEST="$PWD/build/web/studio-version.json"
    export A06_M04_AUDIO_OUT="$PWD/build/qa/a06-m04-audio"
    export A06_M04_STUDIO_BASE=http://127.0.0.1:8129/
    test ! -e "$A06_M04_AUDIO_OUT"
    mkdir -p "$A06_M04_AUDIO_OUT"
    test -d node_modules/playwright-core
    test -d node_modules/pngjs
    python3 -m http.server 8129 --bind 127.0.0.1 --directory build/web > "$A06_M04_AUDIO_OUT/http.log" 2>&1 &
    server=$!
    trap 'kill "$server" 2>/dev/null || true' EXIT
    for attempt in $(seq 1 30); do
      kill -0 "$server"
      if curl -fsS "$A06_M04_STUDIO_BASE/studio-version.json" >/dev/null; then break; fi
      sleep 1
    done
    kill -0 "$server"
    curl -fsS "$A06_M04_STUDIO_BASE/studio-version.json" >/dev/null
    timeout 900s node "$d/check_a06_m04_audio_web.cjs" | tee "$A06_M04_AUDIO_OUT/browser.log"
    grep -F "PASS A06/M04 real Web Audio destination: 56 raw windows" "$A06_M04_AUDIO_OUT/browser.log"
    node "$d/check_a06_m04_audio_web.cjs" --replay | tee "$A06_M04_AUDIO_OUT/replay.log"
    grep -F "PASS independent A06/M04 Web destination replay: 56 raw windows" "$A06_M04_AUDIO_OUT/replay.log"
    cp "$A06_M04_MANIFEST" "$A06_M04_AUDIO_OUT/studio-version.json"
    mkdir "$A06_M04_AUDIO_OUT/checker"
    cp "$d"/*.cjs "$d"/*.gd "$d/source.txt" "$d/SHA256SUMS" "$A06_M04_AUDIO_OUT/checker/"
    (cd "$A06_M04_AUDIO_OUT/checker" && sha256sum -c SHA256SUMS)
    printf "source=%s\nbundle=%s\na06=%s\nm04=%s\n" "$EXPECTED_SOURCE" "$EXPECTED_BUNDLE" "$EXPECTED_A06_ADAPTER" "$EXPECTED_M04_CONTROLS" > "$A06_M04_AUDIO_OUT/expected.txt"
    (cd "$A06_M04_AUDIO_OUT" && sha256sum *.json *.log expected.txt checker/* > EVIDENCE-SHA256SUMS && sha256sum -c EVIDENCE-SHA256SUMS)
    ;;
  *) echo "usage: bash $0 prepare <exact-source-checkout> | native | browser" >&2; exit 2;;
esac
