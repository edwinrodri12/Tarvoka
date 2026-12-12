"""Summarize diagnostic Godot counters without equating them with presentation."""
import argparse
import hashlib
import json
from pathlib import Path
import re

MARKER = "TARVOKA_RESUME_PROBE "
EVENTS = {"ready", "paused", "resumed", "focus_in", "focus_out", "heartbeat",
          "before_redraw", "redraw_requested"}
COUNTERS = ("ticks_ms", "process_frames", "post_draw_count")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def read_events(log, pid):
    rows = []
    for line in log.splitlines():
        if MARKER not in line:
            continue
        match = re.match(r"^[VDIWEF]/[^\(]+\(\s*(\d+)\):\s*", line)
        require(match is not None, "Probe record has no logcat PID")
        if match.group(1) != pid:
            continue
        row = json.loads(line.split(MARKER, 1)[1])
        require(isinstance(row, dict) and row.get("event") in EVENTS, "Invalid probe event")
        require(all(type(row.get(k)) is int and row[k] >= 0 for k in COUNTERS), "Invalid counter")
        require(type(row.get("tree_paused")) is bool and type(row.get("root_visible")) is bool,
                "Invalid visibility/pause evidence")
        require(isinstance(row.get("scene"), str) and type(row.get("redraw_count")) is int and
                row["redraw_count"] >= 0, "Invalid scene/redraw evidence")
        if rows:
            require(all(row[k] >= rows[-1][k] for k in COUNTERS), "Nonmonotonic probe counter")
        rows.append(row)
    return rows


def readiness(directory):
    path = directory / "resume-readiness.json"
    if not path.exists():
        return "NOT_RECORDED"
    row = json.loads(path.read_text())
    require(row.get("stage") == "resume" and row.get("status") in ("PASS", "FAIL"),
            "Invalid resume readiness trace")
    if row["status"] == "PASS":
        samples = row.get("samples", [])
        require(len(samples) >= 2 and samples[-1]["status"] == "READY" and
                samples[-2]["status"] == "READY" and samples[-1].get("consecutive", 0) >= 2,
                "Missing consecutive ready samples")
        image = directory / "resume.png"
        require(image.is_file() and hashlib.sha256(image.read_bytes()).hexdigest() ==
                samples[-1]["evidence"]["sha256"], "Accepted resume image hash mismatch")
    else:
        require(not (directory / "resume.png").exists(), "Failed trace has accepted image")
    return row["status"]


def analyze(directory):
    report = {"schema": 1, "scope": "diagnostic only; engine counters do not establish display presentation",
              "physical_phone": False, "visual_readiness": readiness(directory)}
    pidfile = directory / "resume-pid.txt"
    logfile = directory / "resume-process-logcat.txt"
    if not pidfile.is_file() or not logfile.is_file():
        return {**report, "finding": "NO_RESUME_LOG"}
    pid = pidfile.read_text().strip()
    require(pid.isdigit() and pid == (directory / "launch-pid.txt").read_text().strip(),
            "Resume process differs from launch")
    rows = read_events(logfile.read_text(errors="replace"), pid)
    report.update(pid=pid, event_count=len(rows))
    # Use the last recorded pause and first resume after it; an initial
    # application resume at cold startup must never be used as the anchor.
    pauses = [i for i, row in enumerate(rows) if row["event"] == "paused"]
    if not pauses:
        return {**report, "finding": "NO_PAIRED_ENGINE_RESUME"}
    resumed = next((i for i in range(pauses[-1] + 1, len(rows)) if rows[i]["event"] == "resumed"), None)
    if resumed is None:
        return {**report, "finding": "NO_PAIRED_ENGINE_RESUME"}
    after = rows[resumed:]
    first, last = after[0], after[-1]
    redraws = [row for row in after if row["event"] == "redraw_requested"]
    require(len(redraws) <= 1, "Multiple redraw interventions in one resume")
    report.update(observed_after_resume_ms=last["ticks_ms"] - first["ticks_ms"],
                  process_frame_delta=last["process_frames"] - first["process_frames"],
                  post_draw_delta=last["post_draw_count"] - first["post_draw_count"],
                  last_scene=last["scene"], last_root_visible=last["root_visible"],
                  last_tree_paused=last["tree_paused"], intervention=None)
    if redraws:
        redraw = redraws[0]
        require(redraw["ticks_ms"] - first["ticks_ms"] >= 30000, "Premature redraw intervention")
        report["intervention"] = {"after_resume_ms": redraw["ticks_ms"] - first["ticks_ms"],
                                  "visible_canvas_items": redraw["redraw_count"],
                                  "process_frames_after": last["process_frames"] - redraw["process_frames"],
                                  "post_draw_after": last["post_draw_count"] - redraw["post_draw_count"]}
    if report["observed_after_resume_ms"] < 10000:
        finding = "SHORT_ENGINE_OBSERVATION"
    elif report["process_frame_delta"] == 0:
        finding = "NO_PROCESS_PROGRESS_OBSERVED"
    elif report["post_draw_delta"] == 0:
        finding = "PROCESS_PROGRESS_WITHOUT_POST_DRAW"
    else:
        finding = "PROCESS_AND_POST_DRAW_PROGRESS"
    return {**report, "finding": finding}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    output = args.directory / "resume-probe-analysis.json"
    output.unlink(missing_ok=True)
    try:
        report = analyze(args.directory)
        output.write_text(json.dumps(report, indent=2) + "\n")
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(1, "Invalid resume probe evidence: " + str(error) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
