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

from PIL import Image

from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction
from android_battle_network import NetworkProof
from android_qa_startup import settle_install, launch as launch_activity, audit_startup
from android_battle_failure_diagnostics import collect as collect_failure
from check_android_battle_navigation import stage_identity, tap_identity

PKG = "com.edwinrodri12.tarvoka.playableqa"
AUTO = "tarvoka_autosave_v1.json"
MANUAL = "tarvoka_battle_v1.json"
ANDROID_2D_MENU = (2216, 60)  # actual 2280x1080 Android 2D HUD, not desktop/3D
COMMAND_HUD_REGIONS = {"signal":(300,110,371,175),"attention":(377,110,471,175),
                       "risk":(476,110,558,175),"alerts":(563,110,665,175)}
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
    # Some adb/run-as implementations return cat diagnostics on stdout.
    # Never treat those bytes as a committed JSON save.
    require(isinstance(json.loads(data), dict), "Invalid save object")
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


def surface_evidence(path):
    """Reject a changed battle camera as evidence of the command screen.
    Pixel predicates are deliberately conservative and scoped to the
    fixed emulator, classic green training map and actual compact HUD.
    Semantic success still requires the independent manual save.
    """
    with Image.open(path) as im:
        require(im.size == (2280, 1080), "Unexpected physical viewport")
        rgb = im.convert("RGB")
    def fraction(rect, predicate):
        pixels = rgb.crop(rect).resize((160, 90), Image.Resampling.BOX)
        return sum(predicate(*p) for p in pixels.getdata()) / 14400
    gold = lambda r,g,b: r > 150 and g > 105 and r > g and g > b+30
    green = lambda r,g,b: g > r+8 and g > b+8 and g > 45
    return {"map_green": fraction((350,100,1930,980), green),
            "battle_title_gold": fraction((850,12,1430,85), gold),
            "battle_end_gold": fraction((1940,930,2260,1050), gold),
            "left_title_gold": fraction((15,12,740,85), gold),
            "command_resume_gold": fraction((45,310,1160,410), gold)}


def require_surface(stage, marks):
    battle = marks["map_green"] >= .25 and marks["battle_title_gold"] >= .005
    if stage.startswith("battle-"):
        require(battle, "Expected actual battle HUD and training map")
    elif stage == "command":
        require(not battle and marks["map_green"] < .18 and
                marks["left_title_gold"] >= .06 and marks["command_resume_gold"] >= .015,
                "Command identity missing; changed camera is not command navigation")
    elif stage in ("launch", "cold-home"):
        require(not battle and marks["map_green"] < .18 and
                .005 <= marks["left_title_gold"] < .055 and marks["command_resume_gold"] < .015,
                "Home identity missing; command surface is not home")


def command_hud_clear(battle_path, command_path):
    """Compare the four distinctive HUD regions with the preceding real map.
    Fixed 2280x1080 compact training HUD; no clean reference PNG needed.
    A bright/chromatic mask avoids mistaking matching dark background for
    a leaked control. Require a real marker in each preceding battle region.
    """
    with Image.open(battle_path) as im:
        require(im.size == (2280,1080), "Invalid battle HUD reference viewport")
        battle = im.convert("RGB")
    with Image.open(command_path) as im:
        require(im.size == (2280,1080), "Invalid command HUD viewport")
        command = im.convert("RGB")
    result = {}
    for name,box in COMMAND_HUD_REGIONS.items():
        a = list(battle.crop(box).getdata())
        b = list(command.crop(box).getdata())
        mask = [i for i,p in enumerate(a) if max(p) >= 100 and max(p)-min(p) >= 25]
        require(len(mask) >= 64, "Missing battle HUD reference: " + name)
        overlap = sum(max(abs(x-y) for x,y in zip(a[i],b[i])) <= 12 for i in mask) / len(mask)
        result[name] = dict(reference_pixels=len(mask), retained_fraction=round(overlap,4))
        require(overlap < .65, "Tactical HUD overlaps command center: " + name)
    return result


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
        raw = adb("exec-out", "screencap", "-p")
        path.write_bytes(raw)
        # A focus/PID change during capture is not an accepted observation.
        focus(expected_pid)
        row = {"file": path.name, "pid": expected_pid,
               "capture_sha256": hashlib.sha256(raw).hexdigest()}
        try:
            evidence = inspect(path)
            require((evidence["width"], evidence["height"]) == (2280, 1080), "Unexpected physical viewport")
            marks = surface_evidence(path)
            row["surface"] = marks
            require_surface(stage, marks)
            stage_identity(path, stage)
            d = difference_fraction(reference, path) if reference else None
            require(not changed or (d is not None and d >= .15), "Still showing prior screen")
            if reference and not changed:
                require(d <= .15, "Returned to a different screen")
            if stage == "command":
                row["hud_clear"] = command_hud_clear(reference,path)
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


def run(apk, reference, out, network_mode="normal"):
    require(network_mode in ("normal", "offline"), "Invalid battle network mode")
    ref = load_reference(reference)
    out.mkdir(parents=True, exist_ok=True)
    require(not any(out.iterdir()), "Refusing nonempty battle evidence directory")
    qemu = [string("shell", "getprop", p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    abis = string("shell", "getprop", "ro.product.cpu.abilist")
    sdk = string("shell", "getprop", "ro.build.version.sdk")
    (out / "device-qemu.txt").write_text("\n".join(qemu))
    (out / "device-abis.txt").write_text(abis)
    (out / "device-sdk.txt").write_text(sdk)
    require("1" in qemu and "x86_64" in abis.split(",") and sdk == "33", "Refusing non-QA emulator")
    initial_packages = string("shell", "pm", "list", "packages", PKG)
    (out / "initial-packages.txt").write_text(initial_packages)
    require("package:" + PKG not in initial_packages.splitlines(), "Refusing existing package")
    try:
        installed = string("install", "--no-incremental", "--no-streaming", str(apk))
        (out / "install.txt").write_text(installed)
        require("Success" in installed.splitlines(), "APK install failed")
        component = string("shell", "cmd", "package", "resolve-activity", "--brief", "-a",
                           "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", PKG).splitlines()[-1]
        (out / "launcher.txt").write_text(component)
        require(component.startswith(PKG + "/"), "Launcher mismatch")
        adb("shell", "settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        network = NetworkProof(out, network_mode, string, adb, time.sleep)
        network.start()
        adb("logcat", "-c")
        startup_sha = settle_install(out, adb, time.sleep)
        def launch(stage):
            network.check("before-launch-" + stage)
            current = launch_activity(out, stage, component, adb, time.sleep, pid)
            network.check("after-launch-" + stage)
            return current
        def frame(stage, expected, reference=None, changed=False):
            image = await_frame(out, stage, expected, reference, changed)
            network.check("frame-" + stage)
            return image
        def saved(slot, state, stage, boundary):
            raw = wait_save(slot, state, out, stage)
            network.check("save-" + boundary)
            return raw
        def tap(name, expected):
            network.check("before-tap-" + name)
            focus(expected)
            x,y = ref["points"][name]
            physical = ANDROID_2D_MENU if name == "menu_after_first" else (round(2280*x), round(1080*y))
            # Desktop has an extra camera mode control. The archived real
            # Android 2D HUD shows menu as the rightmost top button.
            before = out / (name + "-before-tap.png")
            before.write_bytes(adb("exec-out", "screencap", "-p"))
            tap_identity(before, name)
            focus(expected)
            (out / (name + "-tap.json")).write_text(json.dumps({"control": name,
                "desktop_normalized": [x,y], "physical": list(physical), "pid": expected}))
            adb("shell", "input", "tap", *map(str,physical))
            time.sleep(2)
            (out / (name + "-after-tap.png")).write_bytes(adb("exec-out", "screencap", "-p"))
            network.check("after-tap-" + name)
        checkpoints = {}
        def preserve(name, slot, expected, failure):
            raw = snapshot(slot)
            require(raw == expected, failure)
            (out / (name + ".json")).write_bytes(raw)
            checkpoints[name] = hashlib.sha256(raw).hexdigest()
            network.check("checkpoint-" + name)
        original = launch("initial")
        home = frame("launch", original)
        tap("home", original)
        frame("battle-initial", original, home, changed=True)
        tap("end_initial", original)
        first = saved(AUTO, ref["after_first"], "first-auto", "first")
        frame("battle-first", original, home, changed=True)
        tap("menu_after_first", original)
        frame("command", original, out / "battle-first.png", changed=True)
        tap("save", original)
        manual = saved(MANUAL, ref["after_first"], "first-manual", "manual")
        tap("resume", original)
        battle = frame("battle-saved", original, home, changed=True)
        # No restart or write/injection by the harness. Background the active
        # game and demand same-process surface plus unchanged save files.
        network.check("before-background")
        adb("shell", "input", "keyevent", "KEYCODE_HOME")
        time.sleep(3)
        activity = string("shell", "dumpsys", "activity", "activities")
        (out / "background-activities.txt").write_text(activity)
        require(not any(PKG + "/" in l and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:", l)
                        for l in activity.splitlines()), "Game never backgrounded")
        require(pid() == original, "Background killed process")
        network.check("background")
        require(launch("resume") == original, "Resume restarted game")
        frame("battle-resumed", original, battle)
        preserve("resume-auto", AUTO, first, "Background/resume changed saved data")
        preserve("resume-manual", MANUAL, manual, "Background/resume changed saved data")
        tap("end_after_first", original)
        second = saved(AUTO, ref["after_second"], "second-auto", "second")
        preserve("second-manual", MANUAL, manual, "Second turn changed manual slot")
        frame("battle-second", original, home, changed=True)
        # Force stop only the disposable QA package, preserving its files.
        network.check("before-force-stop")
        adb("shell", "am", "force-stop", PKG)
        network.check("after-force-stop")
        cold = launch("cold")
        require(cold != original, "Cold relaunch retained previous PID")
        cold_home = frame("cold-home", cold, home)
        preserve("cold-auto", AUTO, second, "Cold launch changed checkpoint")
        preserve("cold-manual", MANUAL, manual, "Cold launch changed checkpoint")
        tap("home_relaunch", cold)
        frame("battle-cold", cold, cold_home, changed=True)
        tap("end_relaunch", cold)
        third = saved(AUTO, ref["after_third"], "third-auto", "third")
        preserve("third-manual", MANUAL, manual, "Third turn changed manual slot")
        frame("battle-third", cold, cold_home, changed=True)
        events = string("logcat", "-d", "-b", "events", "-v", "brief")
        (out / "events.txt").write_text(events)
        require(not any(PKG in l and re.search(r"am_crash|am_anr", l) for l in events.splitlines()), "Crash or ANR")
        log = string("logcat", "-d", "-v", "brief")
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION", log), "Runtime error in emulator log")
        startup = audit_startup(out, original, cold)
        require(startup["preflight_sha256"] == startup_sha, "Startup proof changed during run")
        result = dict(schema=3, status="PASS", original_pid=original, cold_pid=cold,
                      startup=startup, network=network.finish(),
                      checkpoints=checkpoints,
                      apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                      saves={k: hashlib.sha256(v).hexdigest() for k,v in
                             (("first",first),("manual",manual),("second",second),("third",third))},
                      physical_phone=False, scope="actual touch turns, active-battle resume and cold restore")
        (out / "active-battle-receipt.json").write_text(json.dumps(result, indent=2))
        print("PASS Android active battle: real touch turns, same PID resume, cold restoration, manual slot unchanged")
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError, KeyError, TypeError) as failure:
        # Only after a failure, on the verified disposable emulator.
        try:
            collect_failure(out, failure, adb)
        except Exception as diagnostic_failure:
            print("Failure diagnostics incomplete: " + str(diagnostic_failure), flush=True)
        raise
    finally:
        try:
            (out / "final-logcat.txt").write_text(string("logcat", "-d", "-v", "brief"))
        except (OSError, subprocess.SubprocessError):
            pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk", type=Path)
    p.add_argument("reference", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--network-mode", choices=("normal", "offline"), default="normal")
    args = p.parse_args()
    try:
        run(args.apk, args.reference, args.out, args.network_mode)
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError, KeyError, TypeError) as exc:
        p.exit(1, "Android active battle QA failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
