#!/usr/bin/env python3
"""Collect controlled start/resume evidence on an explicitly selected lab device.

Requires a separately installed exact signed laboratory APK. Never installs,
uninstalls, clears data, changes settings, or touches a production package.
A passing collection is not visual, gameplay, or linker-mode certification.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import struct
import time
import zlib

from api36_release_lab_device import CANDIDATE, PACKAGE, SOURCE, isolated, adb_reader, require


def pid(run):
    value = run("shell", "pidof", PACKAGE)
    require(re.fullmatch(r"[1-9]\d*", value), "Expected exactly one application process")
    return value


def installed_identity(run, user):
    output = run("shell", "pm", "path", "--user", user, PACKAGE).splitlines()
    require(len(output) == 1 and re.fullmatch(r"package:/[A-Za-z0-9_./=+~-]+/base\.apk", output[0]),
            "Expected one installed base APK")
    path = output[0].removeprefix("package:")
    digest = run("shell", "sha256sum", path).split()
    require(len(digest) == 2 and digest[0] == CANDIDATE and digest[1] == path,
            "Installed APK is not the pinned laboratory artifact")
    return digest[0]


def verify_device(run):
    caps = isolated(run,installed=True)
    user = caps["user"]
    digest = installed_identity(run, user)
    component = run("shell", "cmd", "package", "resolve-activity", "--brief", "--user", user,
                    "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", PACKAGE).splitlines()[-1:]
    require(len(component) == 1 and re.fullmatch(re.escape(PACKAGE) + r"/[A-Za-z0-9_.$]+", component[0]), "Unexpected launcher component")
    return {**caps, "component": component[0], "apk_sha256": digest}


def focus_sample(run, expected_foreground, expected_pid, component, user):
    """Fail closed on ambiguous multi-display, stale, or foreign focus.

    Accept the API36 topResumedActivity/ResumedActivity pair only when
    both explicitly identify the same user and component. Require one
    focused window. Do not retain raw foreign
    activity names in the receipt.
    """
    require(pid(run)==expected_pid,"Application process changed during lifecycle")
    require(run("shell","am","get-current-user")==user,"Android user changed")
    activities=run("shell","dumpsys","activity","activities")
    windows=run("shell","dumpsys","window","displays")
    def extract(raw,pattern,allow_resume_pair=False):
        rows=[(re.search(pattern,l),l) for l in raw.splitlines() if re.search(pattern,l)]
        if not rows or len(rows)>(2 if allow_resume_pair else 1):return None
        if len(rows)==2:
            # Real API36 dumpsys reports the same record in two sections.
            # Duplicate record types or different components remain invalid.
            if {m[1] for m,_ in rows} not in ({"topResumedActivity","ResumedActivity"},{"topResumedActivity","mResumedActivity"}):return None
        values=[]
        for _,row in rows:
            matches=re.findall(r"\bu(\d+)\s+([A-Za-z0-9_.$]+/[A-Za-z0-9_.$]+)",row)
            if len(matches)!=1:return None
            u,c=matches[0]
            package,activity=c.split("/",1)
            values.append((u,package+"/"+(package+activity if activity.startswith(".") else activity)))
        return values[0] if len(set(values))==1 else None
    resumed=extract(activities,r"\b(topResumedActivity|mResumedActivity|ResumedActivity)\s*[:=]",True)
    focused=extract(windows,r"\bmCurrentFocus\s*=\s*Window\{")
    package,activity=component.split("/",1)
    canonical=package+"/"+(package+activity if activity.startswith(".") else activity)
    if not resumed or resumed!=focused or resumed[0]!=user:return None
    if expected_foreground:
        if resumed[1]!=canonical:return None
    elif resumed[1].split("/",1)[0]==PACKAGE:
        return None
    require(pid(run)==expected_pid,"Application process changed during focus sample")
    require(run("shell","am","get-current-user")==user,"Android user changed")
    return {"pid":expected_pid,"user":user,"foreground":expected_foreground,
            "matching_resumed_and_focused_component":True}


def wait_state(run, expected_foreground, expected_pid, pause=time.sleep, attempts=30, *, component=PACKAGE+"/com.godot.game.GodotApp",user="0"):
    for _ in range(attempts):
        sample=focus_sample(run,expected_foreground,expected_pid,component,user)
        if sample:return sample
        pause(1)
    raise ValueError("Lifecycle foreground state did not settle")


def launch(run, device):
    require(isolated(run,installed=True)["user"]==device["user"], "Android user changed")
    require(installed_identity(run, device["user"]) == device["apk_sha256"], "APK identity changed")
    result = run("shell", "am", "start", "-W", "--user", device["user"], "-n", device["component"])
    require(re.search(r"(?m)^Status:\s+ok\s*$", result), "Activity launch unsuccessful")
    return result


def png_dimensions(data):
    require(33 <= len(data) <= 64 * 1024 * 1024 and data.startswith(b"\x89PNG\r\n\x1a\n"), "Invalid screenshot payload")
    pos, dimensions, idat = 8, None, False
    while pos + 12 <= len(data):
        length = struct.unpack_from(">I", data, pos)[0]
        end = pos + 12 + length
        require(end <= len(data), "Truncated screenshot chunk")
        kind, payload = data[pos+4:pos+8], data[pos+8:end-4]
        require(zlib.crc32(kind + payload) == struct.unpack_from(">I", data, end-4)[0], "Screenshot CRC mismatch")
        if dimensions is None:
            require(kind == b"IHDR" and length == 13, "Missing screenshot IHDR")
            dimensions = struct.unpack_from(">II", payload)
            require(all(0 < n <= 8192 for n in dimensions), "Invalid screenshot dimensions")
        else:
            require(kind != b"IHDR", "Duplicate screenshot IHDR")
        if kind == b"IDAT":
            idat = True
        if kind == b"IEND":
            require(length == 0 and idat and end == len(data), "Invalid screenshot end")
            return dimensions
        pos = end
    raise ValueError("Missing screenshot IEND")


def capture(run, screencap, out, stage, expected_pid, device):
    before=focus_sample(run,True,expected_pid,device["component"],device["user"])
    require(before is not None,"Foreground changed before capture")
    require(pid(run) == expected_pid, "Application process changed before capture")
    data = screencap()
    dimensions = png_dimensions(data)
    target = out / (stage + ".png")
    with target.open("xb") as f:
        f.write(data)
    log = run("logcat", "-d", "--pid=" + expected_pid, "-v", "threadtime")
    require(pid(run)==expected_pid,"Application process changed during capture")
    after=focus_sample(run,True,expected_pid,device["component"],device["user"])
    require(after is not None,"Foreground changed during capture")
    with (out / (stage + "-process.log")).open("x", encoding="utf-8") as f:
        f.write(log + "\n")
    fatal = bool(re.search(r"FATAL EXCEPTION|Fatal signal|CANNOT LINK EXECUTABLE|dlopen failed|UnsatisfiedLinkError|SCRIPT ERROR:|Parse Error:", log, re.I))
    return {"stage": stage, "pid": expected_pid, "png_sha256": hashlib.sha256(data).hexdigest(), "png_dimensions": list(dimensions),
            "fatal_pattern_observed": fatal,"focus_before":before,"focus_after":after,
            "process_log_sha256":hashlib.sha256((log+"\n").encode()).hexdigest()}


def collect(run, screencap, out, pause=time.sleep):
    device = verify_device(run)
    # Require a fresh, separately installed app with no running process.
    # pidof commonly returns status 1 for an absent process; use shell ps
    # rather than force-stop an application we did not launch.
    require(not any(line.split()[-1:] and (line.split()[-1] == PACKAGE or line.split()[-1].startswith(PACKAGE + ":")) for line in run("shell", "ps", "-A").splitlines()),
            "Laboratory app already running; fresh isolated launch required")
    launch(run, device)
    initial = pid(run)
    wait_state(run, True, initial, pause,component=device["component"],user=device["user"])
    stages = [capture(run, screencap, out, "cold-launch", initial,device)]
    background=[]
    for i in range(1, 4):
        require(isolated(run,installed=True)["user"]==device["user"], "Android user changed")
        require(installed_identity(run,device["user"])==device["apk_sha256"],"APK identity changed before HOME")
        require(focus_sample(run,True,initial,device["component"],device["user"]) is not None,"Foreground changed before HOME")
        run("shell", "input", "keyevent", "KEYCODE_HOME")
        background.append(wait_state(run, False, initial, pause,component=device["component"],user=device["user"]))
        pause(2)
        launch(run, device)
        wait_state(run, True, initial, pause,component=device["component"],user=device["user"])
        stages.append(capture(run, screencap, out, "resume-" + str(i), initial,device))
    require(installed_identity(run, device["user"]) == device["apk_sha256"], "Final installed APK changed")
    require(isolated(run,installed=True)["user"]==device["user"],"Final device identity changed")
    return {"scope": "lab_start_resume_evidence_only", "device": device, "stages": stages,"background_focus":background,
            "source_commit":SOURCE,"same_pid_three_resumes": True, "no_fatal_patterns_observed": not any(x["fatal_pattern_observed"] for x in stages),
            "visual_review_required": True, "linker_mode_certified": False, "runtime_certified": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--serial", required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--dedicated-lab-device", action="store_true",
                   help="Explicitly authorize launching the pinned APK and HOME on a dedicated lab device only")
    a = p.parse_args()
    try:
        require(a.dedicated_lab_device, "Explicit dedicated lab authorization required")
        require(not a.out.exists() and not a.out.is_symlink(), "Output directory must be new")
        run = adb_reader(a.serial)
        a.out.mkdir(parents=False, exist_ok=False)
        def screencap():
            return subprocess.check_output(["adb", "-s", a.serial, "exec-out", "screencap", "-p"], timeout=30)
        report = collect(run, screencap, a.out)
        report["serial_sha256"] = hashlib.sha256(a.serial.encode()).hexdigest()
        with (a.out / "receipt.json").open("x", encoding="utf-8") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
        if not report["no_fatal_patterns_observed"]:
            p.exit(1, "REVIEW: fatal pattern in captured process logs\n")
        print("Collected three same-PID resumes; visual/linker review still required")
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        p.exit(2, "Laboratory collection blocked: " + str(e) + "\n")


if __name__ == "__main__":
    main()
