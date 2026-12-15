#!/usr/bin/env bash
# Private focused native gate, never publishes or modifies the checkout.
# Usage: bash tools/qa/run_sfx_ost43_joint_qa.sh GODOT MASTER_DIR NEW_EVIDENCE_DIR [--composed|--extended|--handoff|--repair|--retirement|--final-native]
# MASTER_DIR must contain the 43 exact OGG files and soundtrack_manifest.json.
# --composed verifies already tracked originals without copying over them.
set -euo pipefail
harness_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
pin=d0d256fe7f9e552c3fdb3f261129eb062622dba1
mode=focused
expected_suites=18
unset TARVOKA_QA_ORIGINAL_OST
if [[ $# == 4 && ( ${4} == --composed || ${4} == --extended ) ]]; then
  mode=composed
  expected_suites=19
  if [[ ${4} == --extended ]]; then
    mode=extended
    expected_suites=38
  fi
  pin=0c9d1a1b37f9055e43989f9fe7cb95b588abacf9
elif [[ $# == 4 && ${4} == --handoff ]]; then
  mode=handoff
  expected_suites=6
  pin=c2f8241f7c85b1b0de14dd2b0914b91a078a386f
elif [[ $# == 4 && ${4} == --repair ]]; then
  mode=repair
  expected_suites=7
  pin=a783d36b6b9f8eb16d42f5d81151ec3188ef4602
elif [[ $# == 4 && ${4} == --retirement ]]; then
  mode=retirement
  expected_suites=3
  pin=b24eb0e40f66b810c2daa3097f48065a61953655
elif [[ $# == 4 && ${4} == --final-native ]]; then
  mode=final-native
  expected_suites=59
  pin=b24eb0e40f66b810c2daa3097f48065a61953655
elif [[ $# != 3 ]]; then
  echo 'Usage: run_sfx_ost43_joint_qa.sh GODOT MASTER_DIR NEW_EVIDENCE_DIR [--composed|--extended|--handoff|--repair|--retirement|--final-native]' >&2
  exit 2
fi
for cmd in git realpath tar python3 ffprobe xvfb-run timeout sha256sum find sort xargs mktemp grep tee cmp wc mkdir cp rm; do
  command -v "$cmd" >/dev/null || { echo "Missing dependency: $cmd" >&2; exit 2; }
done
engine=$(realpath -e -- "$1")
masters=$(realpath -e -- "$2")
out=$(realpath -m -- "$3")
[[ -x "$engine" && -f "$engine" && -d "$masters" ]] || { echo 'Invalid engine or master directory' >&2; exit 2; }
[[ ! -e "$out" && ! -L "$out" ]] || { echo 'Evidence directory already exists' >&2; exit 2; }
repo=$(git rev-parse --show-toplevel)
[[ $(git -C "$repo" cat-file -t "$pin") == commit ]] || exit 2
version=$("$engine" --version)
[[ "$version" == 4.3.stable.official.77dcf97d8 ]] || { echo "Wrong Godot: $version" >&2; exit 2; }
shopt -s nullglob
ogg=("$masters"/*.ogg)
[[ ${#ogg[@]} == 43 && -f "$masters/soundtrack_manifest.json" && ! -L "$masters/soundtrack_manifest.json" ]] || { echo 'Exact 43 masters and regular manifest required; no fixture substitution' >&2; exit 2; }
for f in "${ogg[@]}"; do
  [[ -f "$f" && ! -L "$f" ]] || { echo "Non-regular master: $f" >&2; exit 2; }
done
mkdir -- "$out"
work=''
complete=0
finish() {
  local rc=$?
  set +e
  if [[ $rc == 0 && $complete == 1 ]]; then
    printf 'PASS_FOCUSED_LINUX_NATIVE_ONLY\n' > "$out/status.txt"
  else
    if [[ $rc == 0 ]]; then rc=1; fi
    printf 'FAIL_OR_INCOMPLETE exit=%s\n' "$rc" > "$out/status.txt"
  fi
  if ! (cd "$out" && find . -maxdepth 1 -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS); then
    printf 'FAIL_OR_INCOMPLETE evidence hashing failed\n' > "$out/status.txt"
    rm -f -- "$out/SHA256SUMS"
    rc=1
  fi
  if [[ -n "$work" ]]; then rm -rf -- "$work"; fi
  exit "$rc"
}
trap finish EXIT
work=$(mktemp -d)
project="$work/project"
mkdir "$project"
printf '%s\n' "$pin" > "$out/source_commit.txt"
printf '%s\n' "$version" > "$out/engine_version.txt"
sha256sum "$engine" > "$out/engine.sha256"
printf 'ORIGINALS_ONLY; mode=%s; Linux Dummy audio; no Android, Web or release approval\n' "$mode" > "$out/scope.txt"
git -C "$repo" archive --format=tar "$pin" > "$out/source.tar"
tar -xf "$out/source.tar" -C "$project"
prepare_masters() {
  local destination="$project/assets/audio/music" f target
  if [[ "$mode" != focused ]]; then
    [[ -d "$destination" && ! -L "$destination" ]] || { echo 'Missing tracked music directory' >&2; return 1; }
    local tracked=("$destination"/*.ogg)
    [[ ${#tracked[@]} == 43 ]] || { echo 'Composed source must already contain all 43 originals' >&2; return 1; }
    for f in "${ogg[@]}" "$masters/soundtrack_manifest.json"; do
      target="$destination/${f##*/}"
      [[ -f "$target" && ! -L "$target" ]] || { echo "Missing/nonregular tracked master: $target" >&2; return 1; }
      cmp -s -- "$f" "$target" || { echo "Tracked original differs: $target" >&2; return 1; }
    done
    printf 'PASS composed source: 43 exact tracked originals and manifest, no overlay\n'
  else
    mkdir -p "$destination" || return 1
    cp -- "${ogg[@]}" "$masters/soundtrack_manifest.json" "$destination/" || return 1
    printf 'Original transport copied into focused source\n'
  fi
}
prepare_masters | tee "$out/source-masters.log"
python3 "$project/tools/music/verify_ost43.py" "$project" --receipt "$out/masters.json" 2>&1 | tee "$out/masters.log"
grep -F 'PASS OST43 exact masters: 43 tracks' "$out/masters.log"
# Each invocation has its own data/cache profile; no prior user settings.
new_profile() {
  local profile
  unset TARVOKA_QA_USER_ROOT TARVOKA_QA_PROFILE
  profile=$(mktemp -d "$work/profile.XXXXXX") || return 1
  export HOME="$profile/home" XDG_DATA_HOME="$profile/data" XDG_CONFIG_HOME="$profile/config" XDG_CACHE_HOME="$profile/cache"
  mkdir -p "$HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" "$XDG_CACHE_HOME" || return 1
  export TARVOKA_QA_USER_ROOT="$XDG_DATA_HOME"
  if [[ ${1:-} == test_mobile_safe_command_content ]]; then export TARVOKA_QA_PROFILE="$profile"; fi
  return 0
}
strict_log() {
  local status
  [[ -s "$1" && -f "$1" && ! -L "$1" ]] || { echo "Missing or invalid diagnostic log: $1" >&2; return 1; }
  if grep -E 'SCRIPT ERROR:|(^|[[:space:]])ERROR:|Parse Error:|Import failed|Assertion failed|ObjectDB instances leaked|resources still in use at exit' "$1"; then
    echo "Rejected diagnostic in $1" >&2
    return 1
  else
    status=$?
    [[ $status == 1 ]] || { echo "Cannot inspect diagnostic log: $1" >&2; return 1; }
  fi
}
new_profile
timeout 240s "$engine" --headless --editor --path "$project" --import --quit 2>&1 | tee "$out/import.log"
strict_log "$out/import.log"
new_profile
timeout 240s "$engine" --headless --path "$project" --script res://tools/bake_sfx_bank.gd 2>&1 | tee "$out/bake.log"
strict_log "$out/bake.log"
grep -F 'PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes' "$out/bake.log"
cp "$project/assets/generated/sfx_pcm_v32/manifest.json" "$out/sfx-manifest.json"
cp "$project/docs/sfx_pcm_v32_reference.json" "$out/sfx-reference.json"
# Counts alone cannot certify the bank. Compare every PCM identity to the
# independently pinned V32 reference, and record every baked binary hash.
python3 - "$project" "$out" <<'PY' | tee "$out/sfx-reference.log"
import hashlib
import json
import sys
from pathlib import Path
project, out = map(Path, sys.argv[1:])
sys.path.insert(0, str(project / "tools"))
from audit_sfx_pack import inventory, verify_pcm_reference
from audit_sfx_baked_pcm import unique_json
folder = project / "assets/generated/sfx_pcm_v32"
files, manifest = inventory(folder)
reference = unique_json(out / "sfx-reference.json")
if manifest != unique_json(out / "sfx-manifest.json"):
    raise ValueError("Copied manifest differs from generated manifest")
digest = verify_pcm_reference(manifest, reference)
if manifest["loops"] != 18 or len(files) != 67:
    raise ValueError("Unexpected certified bank inventory")
receipt = {"schema": 1, "reference_comparison": True,
           "identity_sha256": digest, "count": len(files),
           "loops": manifest["loops"], "pcm_bytes": manifest["pcm_bytes"],
           "resources": {name: {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}
                         for name, data in sorted(files.items())}}
(out / "sfx-reference-receipt.json").write_text(json.dumps(receipt, indent=2) + "\n", encoding="utf-8")
print("PASS exact V32 PCM identity:", digest)
PY
grep -Fx 'PASS exact V32 PCM identity: d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661' "$out/sfx-reference.log"
# Independent suites continue after a diagnostic failure, but only a fully
# successful ordered inventory can authorize the focused native receipt.
run_suite() {
  local suite=$1 mode=$2 marker=$3 status=0 reason='' extra
  shift 3
  local user_args=() screen="-screen 0 1280x720x24" resolution=960x540
  if [[ "$suite" == test_safe_geometry_receipts || "$suite" == test_mobile_safe_command_content ]]; then
    screen="-screen 0 1600x900x24"
    resolution=1520x720
  fi
  if [[ "$suite" == test_sfx_foundation_v1 ]]; then user_args=(-- --export-sfx); fi
  printf '%s\n' "$suite" >> "$out/attempted_suites.txt"
  if ! new_profile "$suite"; then
    status=125
    reason=profile
  else
    if [[ "$mode" == headless ]]; then
      if timeout 240s "$engine" --verbose --headless --audio-driver Dummy --path "$project" --script "res://tests/$suite.gd" "${user_args[@]}" 2>&1 | tee "$out/$suite.log"; then :; else status=$?; fi
    else
      if timeout 240s xvfb-run -a -s "$screen" env LIBGL_ALWAYS_SOFTWARE=1 "$engine" --verbose --path "$project" --rendering-method gl_compatibility --audio-driver Dummy --resolution "$resolution" --script "res://tests/$suite.gd" "${user_args[@]}" 2>&1 | tee "$out/$suite.log"; then :; else status=$?; fi
    fi
    if [[ $status != 0 ]]; then reason=process; fi
    if ! strict_log "$out/$suite.log"; then reason="${reason:+$reason,}diagnostics"; fi
    if ! grep -E "$marker" "$out/$suite.log"; then reason="${reason:+$reason,}marker"; fi
    for extra in "$@"; do
      if ! grep -Fx -- "$extra" "$out/$suite.log"; then reason="${reason:+$reason,}extra-marker"; fi
    done
  fi
  if [[ -z "$reason" ]]; then
    printf '%s\n' "$suite" >> "$out/completed_suites.txt"
    reason=pass
  fi
  printf '%s\t%s\t%s\n' "$suite" "$status" "$reason" >> "$out/suite_results.tsv"
  # Do not mask I/O errors above; only diagnosed independent suite failures
  # are deferred to the final exact-inventory gate.
}
: > "$out/attempted_suites.txt"
: > "$out/completed_suites.txt"
: > "$out/suite_results.tsv"
if [[ "$mode" == extended || "$mode" == final-native ]]; then
  export TARVOKA_QA_SOURCE="$pin" TARVOKA_QA_ORIGINAL_OST=1
  mkdir -p "$project/receipts"
  plan=sfx_extended_suites.tsv
  if [[ "$mode" == final-native ]]; then plan=sfx_final_native_suites.tsv; fi
  cp "$harness_dir/$plan" "$out/planned_extended.tsv"
  [[ $(wc -l < "$out/planned_extended.tsv") == "$expected_suites" ]]
  while IFS=
  audit_failed=0
  python3 "$project/tools/audit_sfx_baked_pcm.py" --wavs "$project/qa_sfx_wavs" --manifest "$project/assets/generated/sfx_pcm_v32/manifest.json" --reference "$project/docs/sfx_pcm_v32_reference.json" --output "$out/extended-pcm-identity.json" 2>&1 | tee "$out/extended-pcm.log" || audit_failed=1
  python3 "$project/tools/audit_sfx_mix_headroom.py" "$project/receipts" --require-headroom 2>&1 | tee "$out/extended-headroom.log" || audit_failed=1
  raw_paths=()
  for p in receipts qa_sfx_wavs build/qa; do
    if [[ -d "$project/$p" ]]; then raw_paths+=("$p"); fi
  done
  if (( ${#raw_paths[@]} > 0 )); then
    tar -cf "$out/extended-raw-evidence.tar" -C "$project" "${raw_paths[@]}"
  fi
  if [[ $audit_failed != 0 ]]; then
    echo 'Extended native independent PCM/headroom audit failed; all suite logs retained' >&2
    exit 1
  fi
elif [[ "$mode" == handoff || "$mode" == repair || "$mode" == retirement ]]; then
  export TARVOKA_QA_ORIGINAL_OST=1 TARVOKA_QA_SOURCE="$pin"
  plan="sfx_safe_geometry_suites.tsv"
  if [[ "$mode" == repair ]]; then plan="sfx_retirement_a06_suites.tsv"; fi
  if [[ "$mode" == retirement ]]; then plan="sfx_native_retirement_suites.tsv"; fi
  cp "$harness_dir/$plan" "$out/planned_handoff.tsv"
  [[ $(wc -l < "$out/planned_handoff.tsv") == "$expected_suites" ]]
  while IFS=$'\t' read -r suite kind marker extra; do
    [[ "$suite" =~ ^test_[a-z0-9_]+$ && "$kind" == display && -n "$marker" && -f "$project/tests/$suite.gd" ]]
    if [[ -n "$extra" ]]; then
      run_suite "$suite" "$kind" "$marker" "$extra"
    else
      run_suite "$suite" "$kind" "$marker"
    fi
  done < "$out/planned_handoff.tsv"
else
run_suite test_sfx_ost43_joint_reentry display '^Joint OST/SFX reentry: checks=25 failures=0$'
run_suite test_sfx_populated_save_state display '^Populated audio state: checks=[0-9]+ failures=0 populated=[0-9]+$' 'Director re-entry isolation: 16 checks, zero failures'
run_suite test_sfx_baked_bank headless '^SFX baked bank: 67 cues, 18 loops, 3352912 PCM bytes, failures=0$'
run_suite test_sfx_isolated_core display '^SFX isolated core: 67 cues; failures=0$' 'SFX local disable retirement: 12 checks, no stale audio' 'SFX unavailable scope admission: 17 checks, no stale marker'
run_suite test_sfx_unified_actual_main display '^Unified actual Main: checks=[0-9]+ failures=0$'
run_suite test_sfx_a03_native display '^A03 native SFX: checks=[0-9]+ failures=0$'
run_suite test_ost43 headless '^PASS OST43:'
run_suite test_sfx_master_bus_order display '^Master bus order: legacy=false checks=[0-9]+ failures=0$'
run_suite test_campaign_prologue display '^PASS MERIDIAN PROLOGUE:'
run_suite test_ost43_masters display '^PASS OST43 MASTERS:'
run_suite test_ost43_playback_catalog display '^PASS OST43 PLAYBACK:'
run_suite test_ost43_native_mix display '^PASS OST43 PCM:'
run_suite test_ost43_lifecycle display '^PASS OST43 LIFECYCLE:'
run_suite test_ost43_mix_stress display '^PASS OST43 STRESS:'
run_suite test_sfx_native_wrecks display '^SFX native wrecks: failures=0$'
run_suite test_sfx_m08_preview display '^M08 preview SFX: checks=[0-9]+ failures=0$' 'M08 unavailable preview: 9 checks, zero failures'
run_suite test_m08_studio_controls_v1 display '^PASS M08 studio controls: selectors, touch targets, replacement, sink, impact, detach$'
run_suite test_sfx_m08_native_hit_wreck display '^M08 native hit/wreck: checks=[0-9]+ failures=0$'
if [[ "$mode" == composed ]]; then
  export TARVOKA_QA_ORIGINAL_OST=1
  run_suite test_ost43_director_reentry_isolation display '^OST43_REENTRY_CONTRACT checks=[0-9]+ failures=0 original_masters=true$'
fi
fi
[[ $(wc -l < "$out/attempted_suites.txt") == "$expected_suites" && $(sort -u "$out/attempted_suites.txt" | wc -l) == "$expected_suites" ]]
[[ $(wc -l < "$out/suite_results.tsv") == "$expected_suites" ]]
cat "$out/suite_results.tsv"
if ! cmp -s "$out/attempted_suites.txt" "$out/completed_suites.txt"; then
  echo 'One or more independent suites failed; inspect suite_results.tsv and retained logs.' >&2
  exit 1
fi
complete=1
\t' read -r -a row; do
    [[ ${#row[@]} -ge 3 && ${#row[@]} -le 5 ]]
    suite=${row[0]} kind=${row[1]} marker=${row[2]}
    [[ "$suite" =~ ^test_[a-z0-9_]+$ && ( "$kind" == display || "$kind" == headless ) && -n "$marker" && -f "$project/tests/$suite.gd" ]]
    run_suite "${row[@]}"
  done < "$out/planned_extended.tsv"
  audit_failed=0
  python3 "$project/tools/audit_sfx_baked_pcm.py" --wavs "$project/qa_sfx_wavs" --manifest "$project/assets/generated/sfx_pcm_v32/manifest.json" --reference "$project/docs/sfx_pcm_v32_reference.json" --output "$out/extended-pcm-identity.json" 2>&1 | tee "$out/extended-pcm.log" || audit_failed=1
  python3 "$project/tools/audit_sfx_mix_headroom.py" "$project/receipts" --require-headroom 2>&1 | tee "$out/extended-headroom.log" || audit_failed=1
  raw_paths=()
  for p in receipts qa_sfx_wavs build/qa; do
    if [[ -d "$project/$p" ]]; then raw_paths+=("$p"); fi
  done
  if (( ${#raw_paths[@]} > 0 )); then
    tar -cf "$out/extended-raw-evidence.tar" -C "$project" "${raw_paths[@]}"
  fi
  if [[ $audit_failed != 0 ]]; then
    echo 'Extended native independent PCM/headroom audit failed; all suite logs retained' >&2
    exit 1
  fi
elif [[ "$mode" == handoff || "$mode" == repair || "$mode" == retirement ]]; then
  export TARVOKA_QA_ORIGINAL_OST=1 TARVOKA_QA_SOURCE="$pin"
  plan="sfx_safe_geometry_suites.tsv"
  if [[ "$mode" == repair ]]; then plan="sfx_retirement_a06_suites.tsv"; fi
  if [[ "$mode" == retirement ]]; then plan="sfx_native_retirement_suites.tsv"; fi
  cp "$harness_dir/$plan" "$out/planned_handoff.tsv"
  [[ $(wc -l < "$out/planned_handoff.tsv") == "$expected_suites" ]]
  while IFS=$'\t' read -r suite kind marker extra; do
    [[ "$suite" =~ ^test_[a-z0-9_]+$ && "$kind" == display && -n "$marker" && -f "$project/tests/$suite.gd" ]]
    if [[ -n "$extra" ]]; then
      run_suite "$suite" "$kind" "$marker" "$extra"
    else
      run_suite "$suite" "$kind" "$marker"
    fi
  done < "$out/planned_handoff.tsv"
else
run_suite test_sfx_ost43_joint_reentry display '^Joint OST/SFX reentry: checks=25 failures=0$'
run_suite test_sfx_populated_save_state display '^Populated audio state: checks=[0-9]+ failures=0 populated=[0-9]+$' 'Director re-entry isolation: 16 checks, zero failures'
run_suite test_sfx_baked_bank headless '^SFX baked bank: 67 cues, 18 loops, 3352912 PCM bytes, failures=0$'
run_suite test_sfx_isolated_core display '^SFX isolated core: 67 cues; failures=0$' 'SFX local disable retirement: 12 checks, no stale audio' 'SFX unavailable scope admission: 17 checks, no stale marker'
run_suite test_sfx_unified_actual_main display '^Unified actual Main: checks=[0-9]+ failures=0$'
run_suite test_sfx_a03_native display '^A03 native SFX: checks=[0-9]+ failures=0$'
run_suite test_ost43 headless '^PASS OST43:'
run_suite test_sfx_master_bus_order display '^Master bus order: legacy=false checks=[0-9]+ failures=0$'
run_suite test_campaign_prologue display '^PASS MERIDIAN PROLOGUE:'
run_suite test_ost43_masters display '^PASS OST43 MASTERS:'
run_suite test_ost43_playback_catalog display '^PASS OST43 PLAYBACK:'
run_suite test_ost43_native_mix display '^PASS OST43 PCM:'
run_suite test_ost43_lifecycle display '^PASS OST43 LIFECYCLE:'
run_suite test_ost43_mix_stress display '^PASS OST43 STRESS:'
run_suite test_sfx_native_wrecks display '^SFX native wrecks: failures=0$'
run_suite test_sfx_m08_preview display '^M08 preview SFX: checks=[0-9]+ failures=0$' 'M08 unavailable preview: 9 checks, zero failures'
run_suite test_m08_studio_controls_v1 display '^PASS M08 studio controls: selectors, touch targets, replacement, sink, impact, detach$'
run_suite test_sfx_m08_native_hit_wreck display '^M08 native hit/wreck: checks=[0-9]+ failures=0$'
if [[ "$mode" == composed ]]; then
  export TARVOKA_QA_ORIGINAL_OST=1
  run_suite test_ost43_director_reentry_isolation display '^OST43_REENTRY_CONTRACT checks=[0-9]+ failures=0 original_masters=true$'
fi
fi
[[ $(wc -l < "$out/attempted_suites.txt") == "$expected_suites" && $(sort -u "$out/attempted_suites.txt" | wc -l) == "$expected_suites" ]]
[[ $(wc -l < "$out/suite_results.tsv") == "$expected_suites" ]]
cat "$out/suite_results.tsv"
if ! cmp -s "$out/attempted_suites.txt" "$out/completed_suites.txt"; then
  echo 'One or more independent suites failed; inspect suite_results.tsv and retained logs.' >&2
  exit 1
fi
complete=1
