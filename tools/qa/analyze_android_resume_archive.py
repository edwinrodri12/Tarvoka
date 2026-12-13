#!/usr/bin/env python3
"""Classify archived same-process resume frames and EGL log order.

This is a differential diagnostic, not a substitute for the full Android
receipt auditor. Log order is a correlation, not proof of EGL causality.
"""
import argparse
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path

from PIL import Image

STAGES = ("battle-resumed", "battle-resumed-pending")
MAX_MEMBER = 32 * 1024 * 1024
LINE = re.compile(r"^[VDIWEF]/([^()]+)\(\s*([1-9][0-9]*)\):\s*(.*)$")


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def log_order(raw, pid):
    events = []
    for number, line in enumerate(raw.decode("utf-8", errors="replace").splitlines(), 1):
        match = LINE.match(line)
        if not match or match[2] != pid:
            continue
        tag, message = match[1].strip(), match[3]
        if tag == "Godot" and message.startswith("OnResume:"):
            kind = "resume"
        elif tag == "Godot" and message.startswith("OnPause:"):
            kind = "pause"
        elif tag == "GLThread" and "eglSwapBuffers failed: EGL_BAD_SURFACE" in message:
            kind = "egl_bad_surface"
        elif tag == "TARVOKA_EGL_QA" and message.startswith("renew surface generation "):
            kind = "generation_renewal"
        else:
            continue
        events.append({"line": number, "kind": kind})
    lifecycle = [e for e in events if e["kind"] in ("resume", "pause")]
    need([e["kind"] for e in lifecycle] == ["resume", "pause", "resume"],
         "Expected exactly one same-PID background/resume cycle")
    pause, resume = lifecycle[1]["line"], lifecycle[2]["line"]
    errors = [e["line"] for e in events if e["kind"] == "egl_bad_surface"]
    counts = {"before_pause": sum(i < pause for i in errors),
              "paused": sum(pause < i < resume for i in errors),
              "after_resume": sum(i > resume for i in errors)}
    return {"events": events, "error_counts": counts}


def frame(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format == "PNG" and im.size == (2280, 1080), "Unexpected Android PNG geometry")
        rgb = im.convert("RGB")
        extrema = rgb.getextrema()
        return {"sha256": sha(raw), "all_black": all(high == 0 for _, high in extrema),
                "uniform": all(low == high for low, high in extrema)}


def classify(path):
    path = Path(path)
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        need(len(names) == len(set(names)), "Duplicate archive member")
        matches = [(n, stage) for n in names for stage in STAGES if n.endswith("/" + stage + "-trace.json")]
        need(len(matches) == 1, "Expected one resume trace")
        trace_name, stage = matches[0]
        prefix = trace_name.rsplit("/", 1)[0] + "/"
        def read(name):
            member = z.getinfo(prefix + name)
            need(member.file_size <= MAX_MEMBER, "Oversized diagnostic member")
            return z.read(member)
        trace_raw = read(stage + "-trace.json")
        rows = json.loads(trace_raw)
        need(isinstance(rows, list) and 2 <= len(rows) <= 25, "Invalid resume trace size")
        pid = rows[0]["pid"]
        need(isinstance(pid, str) and re.fullmatch(r"[1-9][0-9]*", pid), "Invalid original PID")
        launch = json.loads(read("launch-trace.json"))
        need(isinstance(launch, list) and len(launch) >= 2 and all(r["pid"] == pid for r in launch),
             "Resume PID differs from launch")
        samples = []
        for i, row in enumerate(rows, 1):
            expected = f"{stage}-attempt-{i:02d}.png"
            need(row["file"] == expected and row["pid"] == pid and row["status"] in ("READY", "REJECT"),
                 "Trace filename/PID/status mismatch")
            value = frame(read(expected))
            if row["status"] == "READY":
                need(not value["uniform"] and row["evidence"]["sha256"] == value["sha256"],
                     "Accepted frame evidence mismatch")
            samples.append(dict(value, status=row["status"]))
        final_exists = prefix + stage + ".png" in names
        if all(s["all_black"] and s["status"] == "REJECT" for s in samples) and not final_exists:
            visual = "all_black_rejected"
        elif final_exists and all(s["status"] == "READY" for s in samples[-2:]):
            need(sha(read(stage + ".png")) == samples[-1]["sha256"], "Final PNG differs from accepted sample")
            visual = "accepted_resume"
        else:
            visual = "other_or_incomplete"
        log = read("final-logcat.txt")
        order = log_order(log, pid)
        return {"schema": 1, "archive_sha256": sha(path.read_bytes()), "pid": pid,
                "stage": stage, "trace_sha256": sha(trace_raw), "log_sha256": sha(log),
                "visual_outcome": visual, "samples": len(samples),
                "black_samples": sum(s["all_black"] for s in samples), **order,
                "scope": "Archived sampled frames and same-PID log order, not causal proof or device certification"}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("archives", nargs="+", type=Path)
    args = p.parse_args()
    try:
        print(json.dumps([dict(archive=path.name, **classify(path)) for path in args.archives], indent=2))
    except (OSError, ValueError, TypeError, KeyError, zipfile.BadZipFile) as error:
        p.exit(1, "Resume archive diagnostic failed: " + str(error) + "\n")


if __name__ == "__main__":
    main()
