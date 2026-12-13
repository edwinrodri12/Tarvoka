"""Bounded read-only diagnostics after an isolated Android battle QA failure.

No collection in the passing path; never restart, touch, or repair the device.
A failed diagnostic command is recorded, not treated as the original failure.
"""
import hashlib
import json
import re
import subprocess
from pathlib import Path

PKG = "com.edwinrodri12.tarvoka.playableqa"
COMMANDS = {
    "pid.txt": ("shell", "pidof", PKG),
    "activities.txt": ("shell", "dumpsys", "activity", "activities"),
    "displays.txt": ("shell", "dumpsys", "window", "displays"),
    "windows.txt": ("shell", "dumpsys", "window", "windows"),
    "surface-list.txt": ("shell", "dumpsys", "SurfaceFlinger", "--list"),
    "surface-flinger.txt": ("shell", "dumpsys", "SurfaceFlinger"),
    "gfxinfo.txt": ("shell", "dumpsys", "gfxinfo", PKG),
    "meminfo.txt": ("shell", "dumpsys", "meminfo", PKG),
    "screen.png": ("exec-out", "screencap", "-p"),
}
MAX_BYTES = 4 * 1024 * 1024


def collect(out, failure, execute):
    root = Path(out) / "failure-diagnostics"
    root.mkdir(parents=True, exist_ok=True)
    records = {}

    def capture(name, args):
        row = {"command": list(args)}
        try:
            raw = execute(*args, timeout=8)
            if not isinstance(raw, bytes):
                raise TypeError("Diagnostic output was not bytes")
            data = raw[:MAX_BYTES]
            (root / name).write_bytes(data)
            row.update(status="OK", size=len(data), truncated=len(raw) > MAX_BYTES,
                       sha256=hashlib.sha256(data).hexdigest())
        except (OSError, ValueError, TypeError, RuntimeError, subprocess.SubprocessError) as exc:
            row.update(status="ERROR", error=f"{type(exc).__name__}: {exc}"[:500])
            for field in ("stdout", "stderr"):
                raw = getattr(exc, field, None)
                if isinstance(raw, bytes) and raw:
                    data = raw[:MAX_BYTES]
                    filename = f"{name}.{field}"
                    (root / filename).write_bytes(data)
                    row[field] = {"file": filename, "size": len(data),
                                  "sha256": hashlib.sha256(data).hexdigest()}
        records[name] = row

    for name, args in COMMANDS.items():
        capture(name, args)
    if records["pid.txt"]["status"] == "OK":
        pid = (root / "pid.txt").read_text(errors="replace").strip()
        if re.fullmatch(r"[1-9][0-9]*", pid):
            capture("process-logcat.txt", ("logcat", "-d", "--pid=" + pid, "-v", "brief"))
    report = {"status": "FAILURE_DIAGNOSTICS", "original_failure": str(failure)[:1000],
              "commands": records, "physical_phone": False}
    (root / "receipt.json").write_text(json.dumps(report, indent=2))
    return report
