set -euo pipefail
# Refuse previous receipts; a new audit must never inherit a PASS.
mkdir evidence
python -m pip install Pillow==11.3.0
checkout="$(git rev-parse HEAD)"
audit_menu() {
  python - "$checkout" <<'PY'
import hashlib, json, sys
from pathlib import Path
root = Path("archive/menu-audit")
expected = {"replay.json"} | {f"{mode}-menu-{kind}.json" for mode in ("normal", "offline") for kind in ("identity", "hud-clear", "taps")}
if {p.name for p in root.iterdir()} != expected:
    raise SystemExit("Menu audit handoff inventory mismatch")
reports = {name: json.loads((root/name).read_text()) for name in expected}
if any(report.get("status") != "PASS" for report in reports.values()):
    raise SystemExit("Unsuccessful menu audit handoff")
replay = reports["replay.json"]
apk = Path("archive/apk/TARVOKA-playable-emulator-qa.apk")
if replay["checkout"] != sys.argv[1] or replay["apk_sha256"] != hashlib.sha256(apk.read_bytes()).hexdigest():
    raise SystemExit("Menu audit handoff belongs to a different build")
print(json.dumps(replay))
PY
}
audit_pending() {
  local scope="$1" file
  shift
  (cd archive/apk && sha256sum --check pending-reference.sha256) >&2 || return 1
  for file in source_commit.txt main-source.sha256 apk.sha256 pending-reference.sha256 pending-reference.json; do
    cmp "archive/apk/$file" "archive/$scope/$file" >&2 || return 1
  done
  python tools/qa/audit_android_pending_order.py archive/apk/TARVOKA-playable-emulator-qa.apk archive/apk/pending-reference.json "archive/$scope/android" --require-trace "$@"
}
audit_case() {
  local name="$1"
  shift
  local tmp="evidence/$name.tmp" log="evidence/$name.log"
  # Do not manufacture a PASS receipt if the command failed or produced invalid JSON.
  if "$@" > "$tmp" 2> "$log" && python - "$tmp" 2>> "$log" <<'PY'
import json, sys
from pathlib import Path
value = json.loads(Path(sys.argv[1]).read_text())
if not isinstance(value, dict) or value.get("status") != "PASS":
    raise SystemExit("Audit did not emit a PASS report")
PY
  then
    mv "$tmp" "evidence/$name.json"
    printf 'PASS archived audit: %s\n' "$name"
  else
    cat "$log"
    mv "$tmp" "evidence/$name.failed.txt"
    printf 'FAILED archived audit: %s\n' "$name"
  fi
}
audit_case menu-handoff audit_menu
if [ -f evidence/menu-handoff.json ]; then
  cp archive/menu-audit/*.json evidence/
fi
for mode in normal offline; do
  audit_case "active-battle-$mode" python tools/qa/audit_android_active_battle.py "$checkout" archive/apk "archive/active-$mode" --network-mode "$mode" --require-terminal
done
audit_case pending-orders audit_pending pending
audit_case pending-native-back audit_pending pending-back --cancel-with-back
# Individual archive success cannot turn a failed/cancelled runtime job into a green gate.
python - <<'PY'
import json, os
from pathlib import Path
root = Path("evidence")
names = ("menu-handoff", "active-battle-normal", "active-battle-offline", "pending-orders", "pending-native-back")
checks = {name: "PASS" if (root / (name + ".json")).is_file() else "FAIL" for name in names}
upstream = {name: os.environ[key] for name, key in (("build-once", "BUILD_RESULT"), ("menu", "MENU_RESULT"), ("active-battle", "ACTIVE_RESULT"), ("pending-orders", "PENDING_RESULT"))}
passed = all(v == "success" for v in upstream.values()) and all(v == "PASS" for v in checks.values())
report = {"status": "PASS" if passed else "FAIL", "upstream": upstream, "archive_audits": checks, "scope": "Archived evidence consistency; failed or cancelled runtime jobs remain unsuccessful"}
(root / "audit-status.json").write_text(json.dumps(report, indent=2) + "\n")
print(json.dumps(report, indent=2))
if not passed:
    raise SystemExit(1)
PY
