"""Read-only API 33 startup barrier and archive proof for disposable game QA.

The caller must verify emulator identity and an initially absent QA package.
This does not restart Android, change network or renderer settings, or prove
that the engine's activity-recreation bug is fixed.
"""
import hashlib
import json
import re
import subprocess
from pathlib import Path

PACKAGE = "com.edwinrodri12.tarvoka.playableqa"
STAGES = ("initial", "resume", "cold")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def text(raw):
    return raw.decode("utf-8", errors="replace").strip()


def focus_line(row):
    if (row.get("boot_completed") != "1" or row.get("bootanim") != "stopped"
            or row.get("game_pid") != ""):
        return None
    lines = [s.strip() for s in row["windows"].splitlines()
             if s.strip().startswith("mCurrentFocus=")]
    if len(lines) != 1 or not re.fullmatch(r"mCurrentFocus=Window\{[^}]+\}", lines[0]):
        return None
    if re.search(r"Application Not Responding:|Application Error:|ImmersiveModeConfirmation", lines[0]) or PACKAGE in lines[0]:
        return None
    return lines[0]


def validate_startup(proof):
    require(isinstance(proof, dict) and set(proof) == {"broadcast_idle", "samples"}, "Invalid startup proof fields")
    require(isinstance(proof["broadcast_idle"], str) and proof["broadcast_idle"].splitlines()[-1:] ==
            ["All broadcast queues are idle!"], "Install broadcasts did not settle")
    rows = proof["samples"]
    require(isinstance(rows, list) and 3 <= len(rows) <= 12, "Invalid startup sample count")
    require(all(isinstance(row, dict) and set(row) == {"boot_completed", "bootanim", "game_pid", "windows"}
                and all(isinstance(v, str) for v in row.values()) for row in rows), "Invalid startup sample")
    require(all(row["game_pid"] == "" for row in rows), "Game started before initial launch")
    final = [focus_line(row) for row in rows[-3:]]
    require(final[0] is not None and final[0] == final[1] == final[2], "Emulator startup did not stabilize")
    return {"samples": len(rows), "stable_focus": final[0]}


def settle_install(out, execute, sleep):
    """Require idle broadcasts, boot completion and three stable focus samples."""
    out = Path(out)
    path = out / "startup-preflight.json"
    require(not path.exists(), "Refusing stale startup proof")
    proof = {"broadcast_idle": "", "samples": []}

    def save():
        path.write_text(json.dumps(proof, indent=2))

    save()
    try:
        proof["broadcast_idle"] = text(execute("shell", "am", "wait-for-broadcast-idle", timeout=60))
    except subprocess.CalledProcessError as error:
        (out / "startup-broadcast-error.txt").write_bytes((error.stdout or b"") + b"\n" + (error.stderr or b""))
        raise
    save()
    require(proof["broadcast_idle"].splitlines()[-1:] == ["All broadcast queues are idle!"],
            "Install broadcasts did not settle")
    for _ in range(12):
        try:
            current = text(execute("shell", "pidof", PACKAGE))
        except subprocess.CalledProcessError as error:
            if error.returncode != 1 or (error.stdout or b"").strip() or (error.stderr or b"").strip():
                raise
            current = ""
        row = {"boot_completed": text(execute("shell", "getprop", "sys.boot_completed")),
               "bootanim": text(execute("shell", "getprop", "init.svc.bootanim")),
               "game_pid": current,
               "windows": text(execute("shell", "dumpsys", "window", "displays"))}
        proof["samples"].append(row)
        save()
        require(not current, "Game started before initial launch")
        try:
            validate_startup(proof)
        except ValueError:
            if len(proof["samples"]) < 12:
                sleep(2)
        else:
            return digest(path)
    raise ValueError("Emulator startup did not stabilize")


def launch(out, stage, component, execute, sleep, pid):
    """Capture ActivityManager output before querying PID; never retry launch."""
    require(stage in STAGES and component.startswith(PACKAGE + "/"), "Invalid launch stage or component")
    out = Path(out)
    path = out / ("launch-" + stage + "-start.txt")
    require(not path.exists(), "Refusing stale launch evidence")
    try:
        raw = execute("shell", "am", "start", "-W", "-n", component)
    except subprocess.CalledProcessError as error:
        path.write_bytes(error.stdout or b"")
        (out / ("launch-" + stage + "-stderr.txt")).write_bytes(error.stderr or b"")
        raise
    path.write_bytes(raw)
    require("Status: ok" in text(raw).splitlines(), "Launch failed")
    sleep(3)
    current = pid()
    require(isinstance(current, str) and re.fullmatch(r"[1-9][0-9]*", current), "Invalid launch PID")
    (out / ("launch-" + stage + "-pid.txt")).write_text(current + "\n")
    return current


def audit_startup(out, original, cold):
    out = Path(out)
    require(all(isinstance(p, str) and re.fullmatch(r"[1-9][0-9]*", p) for p in (original, cold))
            and original != cold, "Invalid process transition")
    path = out / "startup-preflight.json"
    proof = validate_startup(json.loads(path.read_text()))
    result = {"schema": 1, "preflight_sha256": digest(path), **proof, "launches": {}}
    for stage, expected in zip(STAGES, (original, original, cold)):
        start = out / ("launch-" + stage + "-start.txt")
        pid_file = out / ("launch-" + stage + "-pid.txt")
        require("Status: ok" in text(start.read_bytes()).splitlines(), "Invalid launch output: " + stage)
        require(pid_file.read_text().strip() == expected, "Launch PID mismatch: " + stage)
        require(not (out / ("launch-" + stage + "-stderr.txt")).exists(), "Failed launch evidence present: " + stage)
        result["launches"][stage] = {"pid": expected, "start_sha256": digest(start), "pid_sha256": digest(pid_file)}
    return result
