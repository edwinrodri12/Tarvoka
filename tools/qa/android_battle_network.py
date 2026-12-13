"""Offline battle evidence for an isolated API 33 QA emulator.

No networking changes are made in normal mode. The caller must first
validate emulator identity and absence of an existing QA package.
"""
import hashlib
import json
import re
from pathlib import Path

STAGES = (
    "before-launch", "before-launch-initial", "after-launch-initial", "frame-launch",
    "before-tap-home", "after-tap-home", "frame-battle-initial",
    "before-tap-end_initial", "after-tap-end_initial", "save-first",
    "frame-battle-first", "before-tap-menu_after_first",
    "after-tap-menu_after_first", "frame-command",
    "before-tap-save", "after-tap-save", "save-manual",
    "before-tap-resume", "after-tap-resume", "frame-battle-saved",
    "before-background", "background", "before-launch-resume",
    "after-launch-resume", "frame-battle-resumed",
    "checkpoint-resume-auto", "checkpoint-resume-manual",
    "before-tap-end_after_first", "after-tap-end_after_first", "save-second",
    "checkpoint-second-manual", "frame-battle-second",
    "before-force-stop", "after-force-stop", "before-launch-cold",
    "after-launch-cold", "frame-cold-home", "checkpoint-cold-auto",
    "checkpoint-cold-manual", "before-tap-home_relaunch",
    "after-tap-home_relaunch", "frame-battle-cold",
    "before-tap-end_relaunch", "after-tap-end_relaunch", "save-third",
    "checkpoint-third-manual", "frame-battle-third", "final",
)


def require(ok, message):
    if not ok:
        raise ValueError(message)


def validate(snapshot):
    """Check positive proof; a missing line or failed command is not offline."""
    require(set(snapshot) == {"airplane", "wifi", "connectivity"}, "Invalid network evidence fields")
    require(all(isinstance(value, str) for value in snapshot.values()), "Invalid network evidence types")
    require(snapshot["airplane"].strip() == "enabled", "Airplane mode not enabled")
    require(snapshot["wifi"].strip() == "0", "Wi-Fi not disabled")
    active = re.findall(r"^\s*Active default network:\s*(.*?)\s*$",
                        snapshot["connectivity"], re.MULTILINE)
    require(active == ["none"], "Active default network not uniquely absent")


class NetworkProof:
    def __init__(self, root, mode, read, command, sleep):
        require(mode in ("normal", "offline"), "Invalid battle network mode")
        self.root, self.mode, self.read = Path(root), mode, read
        self.command, self.sleep = command, sleep
        self.records = {}
        (self.root / "network-mode.txt").write_text(mode + "\n")

    def capture(self):
        return {
            "airplane": self.read("shell", "cmd", "connectivity", "airplane-mode"),
            "wifi": self.read("shell", "settings", "get", "global", "wifi_on"),
            "connectivity": self.read("shell", "dumpsys", "connectivity"),
        }

    def start(self):
        if self.mode == "normal":
            return
        self.command("shell", "cmd", "connectivity", "airplane-mode", "enable")
        self.command("shell", "svc", "wifi", "disable")
        self.command("shell", "svc", "data", "disable")
        for attempt in range(1, 31):
            sample = self.capture()
            try:
                validate(sample)
            except ValueError:
                (self.root / f"network-preflight-reject-{attempt:02d}.json").write_text(
                    json.dumps(sample, indent=2))
                self.sleep(2)
            else:
                self.check("before-launch", sample)
                return
        raise ValueError("Could not establish offline battle emulator state")

    def check(self, stage, sample=None):
        if self.mode == "normal":
            return
        require(len(self.records) < len(STAGES) and stage == STAGES[len(self.records)],
                "Unexpected offline battle boundary: " + stage)
        sample = self.capture() if sample is None else sample
        path = self.root / ("network-" + stage + ".json")
        raw = json.dumps(sample, indent=2).encode()
        path.write_bytes(raw)
        try:
            validate(sample)
        except ValueError as exc:
            raise ValueError(f"Offline proof failed at {stage}: {exc}") from exc
        self.records[stage] = hashlib.sha256(raw).hexdigest()

    def finish(self):
        self.check("final")
        require(self.mode == "normal" or tuple(self.records) == STAGES, "Incomplete offline battle proof")
        return {"mode": self.mode, "snapshots": self.records}


def audit_network(root, proof, mode):
    root = Path(root)
    require(mode in ("normal", "offline"), "Invalid audit network mode")
    require((root / "network-mode.txt").read_text().strip() == mode, "Network mode mismatch")
    require(isinstance(proof, dict) and set(proof) == {"mode", "snapshots"}
            and proof["mode"] == mode and isinstance(proof["snapshots"], dict),
            "Invalid network receipt")
    expected = STAGES if mode == "offline" else ()
    require(tuple(proof["snapshots"]) == expected, "Network receipt inventory/order mismatch")
    actual = {p.name for p in root.glob("network-*.json")
              if not re.fullmatch(r"network-preflight-reject-\d{2}\.json", p.name)}
    require(actual == {"network-" + s + ".json" for s in expected}, "Network file inventory mismatch")
    if mode == "normal":
        require(not list(root.glob("network-preflight-reject-*.json")), "Unexpected offline preflight in normal mode")
    for stage in expected:
        raw = (root / ("network-" + stage + ".json")).read_bytes()
        require(hashlib.sha256(raw).hexdigest() == proof["snapshots"][stage],
                "Network evidence digest mismatch: " + stage)
        try:
            validate(json.loads(raw))
        except ValueError as exc:
            raise ValueError(f"Archived offline proof failed at {stage}: {exc}") from exc
    return {"mode": mode, "offline_snapshots": len(expected)}
