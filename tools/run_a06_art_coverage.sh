#!/usr/bin/env bash
# Supplemental art coverage; never publishes or changes production sources.
set -euo pipefail
cd "$(dirname "$0")/.."
test -z "$(git status --porcelain --untracked-files=no)"
source_sha="$(git rev-parse HEAD)"
if [[ -n "${GITHUB_SHA:-}" ]]; then test "$source_sha" = "$GITHUB_SHA"; fi
godot="${GODOT_BIN:-godot}"
case "$("$godot" --version)" in 4.3.stable.*) ;; *) echo "Godot 4.3 stable required" >&2; exit 1;; esac
test -n "${DISPLAY:-}" || { echo "Run under an existing Xvfb or OpenGL display" >&2; exit 1; }
export TARVOKA_QA_SOURCE="$source_sha"
export LIBGL_ALWAYS_SOFTWARE="${LIBGL_ALWAYS_SOFTWARE:-1}"
out=build/qa/a06-art-coverage
mkdir -p "$out"
# Never validate stale captures from another execution.
rm -f "$out"/{faction_*,orbit_*,macro_*,lod_*,a06_*,bastion_*}.png "$out/receipt.json" "$out/audit.json"
python3 -m unittest discover -s tools -p test_review_a06_art_coverage.py -v
node tools/test_a06_mechanical_contract.cjs --self-test | tee "$out/mechanical.json"
timeout 600s "$godot" --headless --editor --path . --import --quit 2>&1 | tee "$out/import.log"
if grep -E 'SCRIPT ERROR:|Parse Error:|ERROR:' "$out/import.log"; then exit 1; fi
timeout 600s "$godot" --rendering-method gl_compatibility --audio-driver Dummy --path . --script res://tests/test_a06_art_coverage.gd 2>&1 | tee "$out/native.log"
if grep -E 'SCRIPT ERROR:|Parse Error:|ERROR:' "$out/native.log"; then exit 1; fi
grep -F 'PASS A06 ART COVERAGE: 38 native frames' "$out/native.log"
python3 tools/review_a06_art_coverage.py "$out" --source "$source_sha" --output "$out/audit.json"
test "$(git rev-parse HEAD)" = "$source_sha"
test -z "$(git status --porcelain --untracked-files=no)"
