#!/usr/bin/env python3
"""Actual Android touch/persistence test using an unchanged isolated debug APK.

The separate desktop reference supplies candidate coordinates, never Android
state. Every action must independently produce the expected on-device save.
"""
import argparse
import hashlib
import json
import re
import subprocess
import time
from pathlib import Path

from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction

PKG = "com.edwinrodri12.tarvoka.playableqa"
AUTO = "tarvoka_autosave_v1.json"
MANUAL = "tarvoka_battle_v1.json"
POINTS = {"home", "end_initial", "menu_after_first", "save", "resume",
          "end_after_first", "home_relaunch", "end_relaunch"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def adb(*args, timeout=30):
    return subprocess.run(["adb", *args], check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.PIPE, timeout=timeout).stdout


def string(*args):
    return adb(*args).decode("utf-8", errors="replace").strip()


def pid():
    p = string("shell", "pidof", PKG)
    require(re.fullmatch(r"[1-9][0-9]*", p), "Expected single game PID")
    return p


def focus(expected):
    require(pid() == expected, "Unexpected process identity")
    activities = string("shell", "dumpsys", "activity", "activities")
    require(any(PKG + "/" in line and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:", line)
                for line in activities.splitlines()), "Game not resumed")
    windows = string("shell", "dumpsys", "window", "displays")
    require(any("mCurrentFocus=Window{" in line and PKG + "/" in line
                for line in windows.splitlines()), "Game not focused")


def snapshot(name):
    data = adb("exec-out", "run-as", PKG, "cat", "files/" + name)
    require(0 < len(data) <= 262144, "Invalid save size")
    return data


def matches(data, expected):
    return json.loads(data) == expected


def wait_save(name, expected, out, stage, seconds=90):
    end = time.monotonic() + seconds
    last = None
    while time.monotonic() < end:
        try:
            data = snapshot(name)
            last = data
            if matches(data, expected):
                (out / (stage + ".json")).write_bytes(data)
                print(f"PASS Android committed {stage}: {hashlib.sha256(data).hexdigest()}", flush=True)
                return data
        except (ValueError, subprocess.SubprocessError):
            pass
        time.sleep(2)
    if last is not None:
        (out / (stage + "-unexpected.json")).write_bytes(last)
    raise ValueError("Expected actual on-device save never appeared: " + stage)


def await_frame(out, stage, expected_pid, reference=None, changed=False):
    """Require meaningful content twice, with focus/PID and bounded attempts."""
    end = time.monotonic() + 120
    streak = 0
    trace = []
    for i in range(1, 26):
        if time.monotonic() >= end:
            break
        focus(expected_pid)
        path = out / f"{stage}-attempt-{i:02d}.png"
        path.write_bytes(adb("exec-out", "screencap", "-p"))
        row = {"file": path.name}
        try:
            evidence = inspect(path)
            require((evidence["width"], evidence["height"]) == (2280, 1080), "Unexpected physical viewport")
            d = difference_fraction(reference, path) if reference else None
            require(not changed or (d is not None and d >= .15), "Still showing prior screen")
            if reference and not changed:
                require(d <= .15, "Returned to a different screen")
            streak += 1
            row.update(status="READY", evidence=evidence, delta=d)
        except (ValueError, OSError, RuntimeError) as exc:
            streak = 0
            row.update(status="REJECT", reason=str(exc))
        trace.append(row)
        (out / (stage + "-trace.json")).write_text(json.dumps(trace, indent=2))
        if streak >= 2:
            focus(expected_pid)
            result = out / (stage + ".png")
            result.write_bytes(path.read_bytes())
            print("PASS Android active battle frame: " + stage, flush=True)
            return result
        time.sleep(3)
    raise ValueError("Surface did not recover: " + stage)


def load_reference(path):
    ref = json.loads(path.read_text())
    require(ref["schema"] == 1 and ref["canvas"] == [1520, 720] and ref["physical"] == [2280, 1080], "Reference geometry mismatch")
    require(set(ref["points"]) == POINTS, "Missing reference touch controls")
    for name, point in ref["points"].items():
        require(isinstance(point, list) and len(point) == 2 and
                all(type(x) in (int, float) and 0 < x < 1 for x in point), "Invalid coordinate " + name)
    states = [ref[k] for k in ("initial", "after_first", "after_second", "after_third")]
    require(all(s["version"] == 1 and s["faction"] == 0 and s["winner"] == -1 and s["units"] for s in states)
            and all(a != b for a,b in zip(states, states[1:])), "No distinct legal reference states")
    return ref


def run(apk, reference, out):
    ref = load_reference(reference)
    out.mkdir(parents=True, exist_ok=True)
    require("1" in (string("shell", "getprop", "ro.kernel.qemu"), string("shell", "getprop", "ro.boot.qemu"))
            and "x86_64" in string("shell", "getprop", "ro.product.cpu.abilist").split(",")
            and string("shell", "getprop", "ro.build.version.sdk") == "33", "Refusing non-QA emulator")
    require("package:" + PKG not in string("shell", "pm", "list", "packages", PKG).splitlines(), "Refusing existing package")
    try:
        installed = string("install", "--no-incremental", "--no-streaming", str(apk))
        require("Success" in installed.splitlines(), "APK install failed")
        component = string("shell", "cmd", "package", "resolve-activity", "--brief", "-a",
                           "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", PKG).splitlines()[-1]
        require(component.startswith(PKG + "/"), "Launcher mismatch")
        adb("shell", "settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        adb("logcat", "-c")
        def launch():
            require("Status: ok" in string("shell", "am", "start", "-W", "-n", component), "Launch failed")
            time.sleep(3)
            return pid()
        def tap(name, expected):
            focus(expected)
            x,y = ref["points"][name]
            adb("shell", "input", "tap", str(round(2280*x)), str(round(1080*y)))
            time.sleep(2)
        original = launch()
        home = await_frame(out, "launch", original)
        tap("home", original)
        await_frame(out, "battle-initial", original, home, changed=True)
        tap("end_initial", original)
        first = wait_save(AUTO, ref["after_first"], out, "first-auto")
        await_frame(out, "battle-first", original, home, changed=True)
        tap("menu_after_first", original)
        await_frame(out, "command", original, out / "battle-first.png", changed=True)
        tap("save", original)
        manual = wait_save(MANUAL, ref["after_first"], out, "first-manual")
        tap("resume", original)
        battle = await_frame(out, "battle-saved", original, home, changed=True)
        # No restart or write/injection by the harness. Background the active
        # game and demand same-process surface plus unchanged save files.
        adb("shell", "input", "keyevent", "KEYCODE_HOME")
        time.sleep(3)
        activity = string("shell", "dumpsys", "activity", "activities")
        (out / "background-activities.txt").write_text(activity)
        require(not any(PKG + "/" in l and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:", l)
                        for l in activity.splitlines()), "Game never backgrounded")
        require(pid() == original, "Background killed process")
        require(launch() == original, "Resume restarted game")
        await_frame(out, "battle-resumed", original, battle)
        require(snapshot(AUTO) == first and snapshot(MANUAL) == manual, "Background/resume changed saved data")
        tap("end_after_first", original)
        second = wait_save(AUTO, ref["after_second"], out, "second-auto")
        require(snapshot(MANUAL) == manual, "Second turn changed manual slot")
        await_frame(out, "battle-second", original, home, changed=True)
        # Force stop only the disposable QA package, preserving its files.
        adb("shell", "am", "force-stop", PKG)
        cold = launch()
        require(cold != original, "Cold relaunch retained previous PID")
        cold_home = await_frame(out, "cold-home", cold, home)
        require(snapshot(AUTO) == second and snapshot(MANUAL) == manual, "Cold launch changed checkpoint")
        tap("home_relaunch", cold)
        await_frame(out, "battle-cold", cold, cold_home, changed=True)
        tap("end_relaunch", cold)
        third = wait_save(AUTO, ref["after_third"], out, "third-auto")
        require(snapshot(MANUAL) == manual, "Third turn changed manual slot")
        await_frame(out, "battle-third", cold, cold_home, changed=True)
        events = string("logcat", "-d", "-b", "events", "-v", "brief")
        (out / "events.txt").write_text(events)
        require(not any(PKG in l and re.search(r"am_crash|am_anr", l) for l in events.splitlines()), "Crash or ANR")
        log = string("logcat", "-d", "-v", "brief")
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION", log), "Runtime error in emulator log")
        result = dict(status="PASS", original_pid=original, cold_pid=cold,
                      apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                      saves={k: hashlib.sha256(v).hexdigest() for k,v in
                             (("first",first),("manual",manual),("second",second),("third",third))},
                      physical_phone=False, scope="actual touch turns, active-battle resume and cold restore")
        (out / "active-battle-receipt.json").write_text(json.dumps(result, indent=2))
        print("PASS Android active battle: real touch turns, same PID resume, cold restoration, manual slot unchanged")
    finally:
        try:
            (out / "final-logcat.txt").write_text(string("logcat", "-d", "-v", "brief"))
        except subprocess.SubprocessError:
            pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk", type=Path)
    p.add_argument("reference", type=Path)
    p.add_argument("out", type=Path)
    args = p.parse_args()
    try:
        run(args.apk, args.reference, args.out)
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError, KeyError, TypeError) as exc:
        p.exit(1, "Android active battle QA failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
