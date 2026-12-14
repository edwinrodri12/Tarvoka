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

from audit_android_native_symbols import CANDIDATE
from android_16k_device_preflight import PACKAGE, adb_reader, require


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
    require(run("get-state") == "device", "ADB device unavailable")
    require(run("shell", "getconf", "PAGE_SIZE") == "16384", "Not a 16KiB shell")
    require(run("shell", "uname", "-m") == "aarch64", "Not native ARM64")
    require("arm64-v8a" in run("shell", "getprop", "ro.product.cpu.abilist").split(","), "ARM64 ABI unavailable")
    sdk = run("shell", "getprop", "ro.build.version.sdk")
    require(sdk.isdecimal() and int(sdk) >= 35, "Lab requires Android API >=35")
    user = run("shell", "am", "get-current-user")
    require(user.isdecimal(), "Invalid current Android user")
    digest = installed_identity(run, user)
    component = run("shell", "cmd", "package", "resolve-activity", "--brief", "--user", user,
                    "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", PACKAGE).splitlines()[-1:]
    require(len(component) == 1 and re.fullmatch(re.escape(PACKAGE) + r"/[A-Za-z0-9_.$]+", component[0]), "Unexpected launcher component")
    return {"sdk": int(sdk), "user": user, "component": component[0], "apk_sha256": digest, "shell_page_size": 16384}


COMPONENT = re.compile(r"(?<![\w.])([A-Za-z0-9_.]+)/([A-Za-z0-9_.$]+)(?![\w.$])")
FATAL_PATTERN = re.compile(r"FATAL EXCEPTION|Fatal signal|CANNOT LINK EXECUTABLE|dlopen failed|UnsatisfiedLinkError", re.I)
BAD_FOCUS = re.compile(r"Application Not Responding|ImmersiveModeConfirmation|PermissionController|Application Error", re.I)


def canonical_component(value):
    package, activity = value.split("/", 1)
    return package + "/" + (package + activity if activity.startswith(".") else activity)


def foreground_component(activities, displays):
    rows = [
        [x for x in activities.splitlines() if re.search(r"\b(?:topResumedActivity|mResumedActivity|ResumedActivity)\s*[:=]", x)],
        [x for x in displays.splitlines() if re.search(r"\bmCurrentFocus\s*=", x)],
    ]
    selected = []
    for group in rows:
        require(bool(group), "Missing activity or focus boundary")
        components = []
        for line in group:
            found = COMPONENT.findall(line)
            require(not BAD_FOCUS.search(line) and len(found) == 1, "Ambiguous or obstructed activity/focus")
            components.append(canonical_component("/".join(found[0])))
        require(len(set(components)) == 1, "Conflicting activity/focus components")
        selected.append(components[0])
    require(selected[0] == selected[1], "Activity and window focus disagree")
    return selected[0]


def wait_state(run, expected_foreground, expected_pid, pause=time.sleep, attempts=30, component=None):
    for _ in range(attempts):
        require(pid(run) == expected_pid, "Application process changed during lifecycle")
        activities = run("shell", "dumpsys", "activity", "activities")
        displays = run("shell", "dumpsys", "window", "displays")
        try:
            observed = foreground_component(activities, displays)
            is_app = observed.split("/", 1)[0] == PACKAGE
            require(is_app == expected_foreground, "Unexpected foreground package")
            if expected_foreground and component is not None:
                require(observed == canonical_component(component), "Unexpected foreground activity")
        except ValueError:
            pause(1)
            continue
        require(pid(run) == expected_pid, "Application process changed during focus capture")
        return {"pid": expected_pid, "activities": activities, "displays": displays, "component": observed}
    raise ValueError("Lifecycle foreground state did not settle")


def write_boundary(out, label, evidence):
    files = {}
    for kind in ("pid", "activities", "displays"):
        data = (evidence[kind] + "\n").encode("utf-8")
        name = label + "-" + kind + ".txt"
        with (out / name).open("xb") as stream:
            stream.write(data)
        files[kind] = hashlib.sha256(data).hexdigest()
    return {"component": evidence["component"], "files": files}


def launch(run, device):
    require(run("shell", "am", "get-current-user") == device["user"], "Android user changed")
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


def capture(run, screencap, out, stage, expected_pid, component):
    before = write_boundary(out, stage + '-before', wait_state(run, True, expected_pid, attempts=1, component=component))
    data = screencap()
    dimensions = png_dimensions(data)
    target = out / (stage + ".png")
    with target.open("xb") as f:
        f.write(data)
    after = write_boundary(out, stage + '-after', wait_state(run, True, expected_pid, attempts=1, component=component))
    log = run("logcat", "-d", "--pid=" + expected_pid, "-v", "threadtime")
    with (out / (stage + "-process.log")).open("x", encoding="utf-8") as f:
        f.write(log + "\n")
    require(pid(run) == expected_pid, "Application process changed after log capture")
    fatal = bool(FATAL_PATTERN.search(log))
    return {"stage": stage, "pid": expected_pid, "png_sha256": hashlib.sha256(data).hexdigest(), "png_dimensions": list(dimensions),
            "before": before, "after": after, "log_sha256": hashlib.sha256((log + "\n").encode("utf-8")).hexdigest(),
            "fatal_pattern_observed": fatal}


def collect(run, screencap, out, pause=time.sleep):
    device = verify_device(run)
    # Require a fresh, separately installed app with no running process.
    # pidof commonly returns status 1 for an absent process; use shell ps
    # rather than force-stop an application we did not launch.
    require(not any(line.split()[-1:] and (line.split()[-1] == PACKAGE or line.split()[-1].startswith(PACKAGE + ":")) for line in run("shell", "ps", "-A").splitlines()),
            "Laboratory app already running; fresh isolated launch required")
    launch(run, device)
    initial = pid(run)
    wait_state(run, True, initial, pause, component=device["component"])
    stages = [capture(run, screencap, out, "cold-launch", initial, device["component"])]
    backgrounds = []
    pre_home = []
    for i in range(1, 4):
        require(run("shell", "am", "get-current-user") == device["user"], "Android user changed")
        require(installed_identity(run, device["user"]) == device["apk_sha256"], "APK identity changed before HOME")
        pre_home.append(write_boundary(out, "pre-home-" + str(i), wait_state(run, True, initial, pause, attempts=1, component=device["component"])))
        require(run("shell", "am", "get-current-user") == device["user"], "Android user changed before HOME")
        run("shell", "input", "keyevent", "KEYCODE_HOME")
        backgrounds.append(write_boundary(out, "background-" + str(i), wait_state(run, False, initial, pause)))
        pause(2)
        launch(run, device)
        wait_state(run, True, initial, pause, component=device["component"])
        stages.append(capture(run, screencap, out, "resume-" + str(i), initial, device["component"]))
    require(installed_identity(run, device["user"]) == device["apk_sha256"], "Final installed APK changed")
    require(run("shell", "getconf", "PAGE_SIZE") == "16384", "Final page size changed")
    require(run("shell", "am", "get-current-user") == device["user"], "Final Android user changed")
    return {"scope": "lab_start_resume_evidence_only", "schema": 2, "device": device, "stages": stages, "backgrounds": backgrounds, "pre_home": pre_home,
            "same_pid_three_resumes": True, "no_fatal_patterns_observed": not any(x["fatal_pattern_observed"] for x in stages),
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
