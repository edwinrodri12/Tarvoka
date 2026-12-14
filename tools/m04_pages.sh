#!/usr/bin/env bash
# M04-only publisher hooks. Invoked from the original Pages workflow.
set -euo pipefail
case "${1:-}" in
  stage)
    src=hq-android-v15
    if grep -Fq 'res://scripts/ui/M04FrigateV1.gd' scripts/ui/BattleTerrain3D.gd; then
      test -s "$src/scripts/ui/M04FrigateV1.gd"
      cp "$src/scripts/ui/M04FrigateV1.gd" scripts/ui/
      cmp -s "$src/scripts/ui/M04FrigateV1.gd" scripts/ui/M04FrigateV1.gd
    fi
    # Legacy showroom map stays unchanged. Copy only a dependency that its
    # own factory actually preloads; playable battle exports use their full
    # source checkout, including both M04 motion files.
    if grep -Fq 'res://scripts/ui/M04BattleReceiptsV1.gd' scripts/ui/Battle3DMapView.gd; then
      for stem in M04BattleReceiptsV1 M04BattleMotionV1; do
        test -s "$src/scripts/ui/$stem.gd"
        cp "$src/scripts/ui/$stem.gd" scripts/ui/
        cmp -s "$src/scripts/ui/$stem.gd" "scripts/ui/$stem.gd"
      done
    fi
    if ! test -f "$src/scripts/publishing/M04InspectionV13.enabled"; then exit 0; fi
    test "$(cat "$src/scripts/publishing/M04InspectionV13.enabled")" = 1.3
    test -s /tmp/tarvoka-m08-composed/m08-assembly-receipt.json
    commit="$(git -C "$src" rev-parse HEAD)"
    (cd "$src" && node tools/test_m04_studio_overlay.cjs && node tools/test_m04_staging.cjs)
    node "$src/tools/stage_m04_studio_candidate.cjs" "$src" . /tmp/tarvoka-m08-composed/m08-assembly-receipt.json /tmp/tarvoka-m04-composed "$commit"
    for stem in M04FrigateV1 M04StudioControlsV1 M04StudioFrameV1 CampUnifiedStudioAdapterV1; do
      cp "/tmp/tarvoka-m04-composed/scripts/ui/$stem.gd" scripts/ui/
      cmp -s "/tmp/tarvoka-m04-composed/scripts/ui/$stem.gd" "scripts/ui/$stem.gd"
    done
    cp /tmp/tarvoka-m04-composed/m04-assembly-receipt.json /tmp/tarvoka-m08-composed/m08-assembly-receipt.json
    cp "$src/tests/test_m04_shared_studio_v13.gd" tests/
    mkdir -p /tmp/tarvoka-m04-tools
    cp "$src/tools/check_m04_studio.cjs" /tmp/tarvoka-m04-tools/
    cp "$src/tools/m04_pages_manifest.py" /tmp/tarvoka-m04-manifest.py
    cp "$src/tools/m04_pages.sh" /tmp/tarvoka-m04-pages.sh
    ;;
  native)
    mkdir -p build/qa/m04-shared
    timeout 240s xvfb-run -a -s '-screen 0 1280x800x24' env LIBGL_ALWAYS_SOFTWARE=1 /tmp/Godot_v4.3-stable_linux.x86_64 --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_m04_shared_studio_v13.gd 2>&1 | tee build/qa/m04-shared/native.log
    if grep -E 'SCRIPT ERROR:|ERROR:|Parse Error:|FAIL M04' build/qa/m04-shared/native.log; then exit 1; fi
    grep -F 'PASS M04 SHARED NATIVE:' build/qa/m04-shared/native.log
    ;;
  replay)
    # Reuse the exact M08 server and existing replay artifact, not a
    # second browser host or an unverified manifest.
    replay=build/qa/m08-replay
    test -s "$replay/studio-version.json"
    cp /tmp/tarvoka-m04-tools/check_m04_studio.cjs "$replay/"
    cp /tmp/tarvoka-m04-pages.sh "$replay/m04_pages.sh"
    for stem in M04FrigateV1 M04StudioControlsV1 M04StudioFrameV1; do
      cp "scripts/ui/$stem.gd" "$replay/scripts/ui/"
    done
    cp /tmp/tarvoka-m04-composed/*receipt.json "$replay/"
    M04_REQUIRE_PUBLIC_MENU=1 node "$replay/check_m04_studio.cjs"
    test -s build/qa/m04-browser/report.json
    ;;
  public)
    M04_STUDIO_BASE="$M08_STUDIO_BASE" M04_MANIFEST="$M08_MANIFEST" M04_SOURCE_ROOT="$M08_SOURCE_ROOT" M04_EVIDENCE_DIR="$M08_EVIDENCE_DIR/m04" M04_REQUIRE_PUBLIC_MENU=1 node "$M08_SOURCE_ROOT/check_m04_studio.cjs"
    test -s "$M08_EVIDENCE_DIR/m04/report.json"
    ;;
  *) echo 'invalid M04 publisher phase' >&2; exit 1;;
esac
