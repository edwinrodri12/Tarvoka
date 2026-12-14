#!/usr/bin/env python3
"""Actual Android touch/persistence test using an unchanged isolated debug APK.

The separate desktop reference supplies candidate coordinates, never Android
state. Every action must independently produce the expected on-device save.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import time
from pathlib import Path

from PIL import Image

from check_android_playable_frames import inspect
from check_android_menu_transition import difference_fraction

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


def pid(package=PKG):
    p = string("shell", "pidof", package)
    require(re.fullmatch(r"[1-9][0-9]*", p), "Expected single game PID")
    return p


def focus(expected, package=PKG):
    require(pid(package) == expected, "Unexpected process identity")
    activities = string("shell", "dumpsys", "activity", "activities")
    require(any(package + "/" in line and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:", line)
                for line in activities.splitlines()), "Game not resumed")
    windows = string("shell", "dumpsys", "window", "displays")
    require(any("mCurrentFocus=Window{" in line and package + "/" in line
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


def wait_save(name, expected, out, stage, seconds=90, *, reader=snapshot):
    end = time.monotonic() + seconds
    last = None
    while time.monotonic() < end:
        try:
            data = reader(name)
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
    elif stage in ("launch", "cold-home", "loss-home"):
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


def await_frame(out, stage, expected_pid, reference=None, changed=False, *, package=PKG):
    """Require meaningful content twice, with focus/PID and bounded attempts."""
    end = time.monotonic() + 120
    streak = 0
    trace = []
    for i in range(1, 26):
        if time.monotonic() >= end:
            break
        focus(expected_pid, package)
        path = out / f"{stage}-attempt-{i:02d}.png"
        path.write_bytes(adb("exec-out", "screencap", "-p"))
        row = {"file": path.name, "pid": expected_pid}
        try:
            evidence = inspect(path)
            require((evidence["width"], evidence["height"]) == (2280, 1080), "Unexpected physical viewport")
            marks = surface_evidence(path)
            row["surface"] = marks
            require_surface(stage, marks)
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
            focus(expected_pid, package)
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


def run(apk, reference, out, *, page_trial=None, release_mode=None):
    from android_page_resume_probe import dwell_value, capture
    from android_x86_page_device import PACKAGE, RELEASE
    if release_mode is not None:
        from android_release_process_recovery import validate_mode, memory, kill_background
        validate_mode(release_mode,page_trial)
    package = page_trial.package if page_trial is not None else PACKAGE
    release = package == RELEASE
    reader = snapshot
    observer = None
    def frame(*args, **kwargs):
        return await_frame(*args, **kwargs, package=package)
    probe_dwell = dwell_value(os.environ.get("TARVOKA_QA_BACKGROUND_DWELL"), experimental=page_trial is not None)
    ref = load_reference(reference)
    out.mkdir(parents=True, exist_ok=True)
    qemu = [string("shell", "getprop", p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    abis = string("shell", "getprop", "ro.product.cpu.abilist")
    sdk = string("shell", "getprop", "ro.build.version.sdk")
    (out / "device-qemu.txt").write_text("\n".join(qemu))
    (out / "device-abis.txt").write_text(abis)
    (out / "device-sdk.txt").write_text(sdk)
    device_before = None
    if page_trial is None:
        require("1" in qemu and "x86_64" in abis.split(",") and sdk == "33", "Refusing non-QA emulator")
    else:
        from android_x86_page_device import DeviceContract
        require(isinstance(page_trial, DeviceContract) and package in (PACKAGE, RELEASE) and os.environ.get("ANDROID_SERIAL") == page_trial.serial, "Invalid explicit experimental device contract")
        device_before = page_trial.inspect(string)
        page_trial.ensure_clean(string)
        (out / "page-device-before.json").write_text(json.dumps(device_before, indent=2))
    initial_packages = string("shell", "pm", "list", "packages", package)
    (out / "initial-packages.txt").write_text(initial_packages)
    require("package:" + package not in initial_packages.splitlines(), "Refusing existing package")
    try:
        installed = string("install", "--no-incremental", "--no-streaming", str(apk))
        (out / "install.txt").write_text(installed)
        require("Success" in installed.splitlines(), "APK install failed")
        if page_trial is not None:
            installed_before = page_trial.verify_installed(string, hashlib.sha256(apk.read_bytes()).hexdigest())
            (out / "page-installed-before.json").write_text(json.dumps(installed_before, indent=2))
            from android_x86_page_device import settle_after_install
            settle_after_install(string,
                lambda: adb("shell", "am", "wait-for-broadcast-idle", timeout=180).decode("utf-8", errors="replace").strip(),
                out, time.sleep)
            (out / "page-prelaunch-logcat.txt").write_text(string("logcat", "-d", "-v", "brief"))
        if release:
            from android_release_save_observer import ReleaseObserver, run_as_refusal
            observer = ReleaseObserver(page_trial, string, adb, run_as_refusal)
            (out / 'release-observer-before.json').write_text(json.dumps(observer.verify(), indent=2))
            reader = observer.snapshot
        component = string("shell", "cmd", "package", "resolve-activity", "--brief", "-a",
                           "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", package).splitlines()[-1]
        (out / "launcher.txt").write_text(component)
        require(component.startswith(package + "/"), "Launcher mismatch")
        adb("shell", "settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        adb("logcat", "-c")
        def launch():
            require("Status: ok" in string("shell", "am", "start", "-W", "-n", component), "Launch failed")
            time.sleep(3)
            return pid(package)
        def tap(name, expected, record_name=None):
            focus(expected, package)
            x,y = ref["points"][name]
            physical = ANDROID_2D_MENU if name == "menu_after_first" else (round(2280*x), round(1080*y))
            # Desktop has an extra camera mode control. The archived real
            # Android 2D HUD shows menu as the rightmost top button.
            record_name = name if record_name is None else record_name
            (out / (record_name + "-before-tap.png")).write_bytes(adb("exec-out", "screencap", "-p"))
            (out / (record_name + "-tap.json")).write_text(json.dumps({"control": name,
                "desktop_normalized": [x,y], "physical": list(physical), "pid": expected}))
            adb("shell", "input", "tap", *map(str,physical))
            time.sleep(2)
            (out / (record_name + "-after-tap.png")).write_bytes(adb("exec-out", "screencap", "-p"))
        checkpoints = {}
        def preserve(name, slot, expected, failure):
            raw = reader(slot)
            require(raw == expected, failure)
            (out / (name + ".json")).write_bytes(raw)
            checkpoints[name] = hashlib.sha256(raw).hexdigest()
        original = launch()
        home = frame(out, "launch", original)
        tap("home", original)
        frame(out, "battle-initial", original, home, changed=True)
        tap("end_initial", original)
        first = wait_save(AUTO, ref["after_first"], out, "first-auto", reader=reader)
        frame(out, "battle-first", original, home, changed=True)
        tap("menu_after_first", original)
        frame(out, "command", original, out / "battle-first.png", changed=True)
        tap("save", original)
        manual = wait_save(MANUAL, ref["after_first"], out, "first-manual", reader=reader)
        tap("resume", original)
        battle = frame(out, "battle-saved", original, home, changed=True)
        # No restart or write/injection by the harness. Background the active
        # game and demand same-process surface plus unchanged save files.
        if release_mode is not None: memory(out,"before_home",string,original)
        if probe_dwell is not None:
            capture(out, "before_home", string)
        adb("shell", "input", "keyevent", "KEYCODE_HOME")
        background_started = time.monotonic()
        time.sleep(3 if probe_dwell is None else probe_dwell)
        activity = string("shell", "dumpsys", "activity", "activities")
        (out / "background-activities.txt").write_text(activity)
        require(not any(package + "/" in l and re.search(r"mResumedActivity|topResumedActivity|ResumedActivity:", l)
                        for l in activity.splitlines()), "Game never backgrounded")
        active = original
        loss = None
        try:
            require(pid(package) == original, "Background killed process before resume request")
            if probe_dwell is not None:
                capture(out, "before_resume", string)
                elapsed = time.monotonic() - background_started
                require(elapsed >= probe_dwell, "Background dwell shorter than requested")
                (out / "probe-dwell.json").write_text(json.dumps(dict(requested_seconds=probe_dwell,
                    observed_minimum_seconds=round(elapsed,3),original_pid=original),indent=2))
            if release_mode is not None: memory(out,"before_resume",string,original)
            if release_mode == 'process-loss':
                loss=kill_background(out,page_trial,string,string,original)
                memory(out,"after_loss",string)
                preserve("loss-dead-auto",AUTO,first,"Process loss changed autosave")
                preserve("loss-dead-manual",MANUAL,manual,"Process loss changed manual save")
                active=launch()
                require(active!=original,"Process loss retained previous PID")
                memory(out,"after_resume",string,active)
                restored_home=frame(out,"loss-home",active,home)
                preserve("loss-home-auto",AUTO,first,"Relaunch changed autosave")
                preserve("loss-home-manual",MANUAL,manual,"Relaunch changed manual save")
                tap("home_relaunch",active,record_name="process-loss-home")
                frame(out,"battle-restored-after-process-loss",active,battle)
                loss.update(restarted_pid=active,restored_frame_sha256=hashlib.sha256((out/"battle-restored-after-process-loss.png").read_bytes()).hexdigest())
            else:
                resumed=launch()
                if release_mode is not None:
                    (out/"release-resume-pids.json").write_text(json.dumps(dict(original=original,resumed=resumed),indent=2))
                    memory(out,"after_resume",string,resumed)
                if probe_dwell is not None: capture(out,"after_resume",string)
                require(resumed==original,"Resume restarted game")
                frame(out,"battle-resumed",original,battle)
        except Exception:
            if probe_dwell is not None or release_mode is not None:
                # Evidence only, including early process death, never overwrite the failure.
                for label,slot,expected in (("auto",AUTO,first),("manual",MANUAL,manual)):
                    try:
                        raw=reader(slot)
                        (out/("probe-failure-"+label+".json")).write_bytes(raw)
                        (out/("probe-failure-"+label+"-receipt.json")).write_text(json.dumps(dict(
                            sha256=hashlib.sha256(raw).hexdigest(),unchanged=raw==expected)))
                    except (ValueError,OSError,subprocess.SubprocessError) as exc:
                        (out/("probe-failure-"+label+".error")).write_text(str(exc))
            raise
        finally:
            if probe_dwell is not None: capture(out,"after_frame",string)
            if release_mode is not None: memory(out,"after_frame",string,active)
        preserve("resume-auto", AUTO, first, "Background/resume changed saved data")
        preserve("resume-manual", MANUAL, manual, "Background/resume changed saved data")
        tap("end_after_first", active)
        second = wait_save(AUTO, ref["after_second"], out, "second-auto", reader=reader)
        preserve("second-manual", MANUAL, manual, "Second turn changed manual slot")
        frame(out, "battle-second", active, home, changed=True)
        # Force stop only the disposable QA package, preserving its files.
        adb("shell", "am", "force-stop", package)
        cold = launch()
        require(cold != active and cold != original, "Cold relaunch retained previous PID")
        cold_home = frame(out, "cold-home", cold, home)
        preserve("cold-auto", AUTO, second, "Cold launch changed checkpoint")
        preserve("cold-manual", MANUAL, manual, "Cold launch changed checkpoint")
        tap("home_relaunch", cold)
        frame(out, "battle-cold", cold, cold_home, changed=True)
        tap("end_relaunch", cold)
        third = wait_save(AUTO, ref["after_third"], out, "third-auto", reader=reader)
        preserve("third-manual", MANUAL, manual, "Third turn changed manual slot")
        frame(out, "battle-third", cold, cold_home, changed=True)
        events = string("logcat", "-d", "-b", "events", "-v", "brief")
        (out / "events.txt").write_text(events)
        require(not any(package in l and re.search(r"am_crash|am_anr", l) for l in events.splitlines()), "Crash or ANR")
        log = string("logcat", "-d", "-v", "brief")
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION", log), "Runtime error in emulator log")
        result = dict(schema=2, status="PASS", original_pid=original, cold_pid=cold,
                      checkpoints=checkpoints,
                      apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                      saves={k: hashlib.sha256(v).hexdigest() for k,v in
                             (("first",first),("manual",manual),("second",second),("third",third))},
                      physical_phone=False, scope="actual touch turns, active-battle resume and cold restore")
        if release_mode is not None:
            result["release_mode"]=release_mode
        if loss is not None:
            result["process_loss_trial"]=loss
            result["scope"]="actual touch turns, deliberately requested background process loss, save recovery and cold restore; not same-PID or natural LMK proof"
        if probe_dwell is not None:
            result["background_probe"] = json.loads((out / "probe-dwell.json").read_text())
        if observer is not None:
            result["release_observer"] = observer.verify()
            (out / 'release-observer-after.json').write_text(json.dumps(result["release_observer"], indent=2))
        if page_trial is not None:
            device_after = page_trial.inspect(string)
            installed_after = page_trial.verify_installed(string, result["apk_sha256"])
            require(device_after == device_before and installed_after == installed_before, "Experimental device or installed APK changed during battle")
            (out / "page-device-after.json").write_text(json.dumps(device_after, indent=2))
            (out / "page-installed-after.json").write_text(json.dumps(installed_after, indent=2))
            result["page_size_trial"] = {"before": device_before, "after": device_after, "installed": installed_after}
        (out / "active-battle-receipt.json").write_text(json.dumps(result, indent=2))
        print("PASS Android active battle: deliberate process-loss recovery" if loss is not None else "PASS Android active battle: real touch turns, same PID resume, cold restoration, manual slot unchanged")
    finally:
        if page_trial is not None:
            for filename, args in (
                ("page-final-windows.txt", ("shell", "dumpsys", "window", "displays")),
                ("page-final-activities.txt", ("shell", "dumpsys", "activity", "activities")),
                ("page-final-exit-info.txt", ("shell", "dumpsys", "activity", "exit-info", package)),
                ("page-final-meminfo.txt", ("shell", "cat", "/proc/meminfo")),
                ("page-final-events.txt", ("logcat", "-d", "-b", "events", "-v", "brief")),
            ):
                try:
                    (out / filename).write_text(string(*args))
                except (OSError, subprocess.SubprocessError) as exc:
                    (out / (filename + ".error")).write_text(str(exc))
        try:
            (out / "final-logcat.txt").write_text(string("logcat", "-d", "-v", "brief"))
        except subprocess.SubprocessError:
            pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk", type=Path)
    p.add_argument("reference", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--experimental-sdk", type=int, choices=(35, 36))
    p.add_argument("--experimental-page-size", type=int, choices=(4096, 16384))
    p.add_argument('--release-emulator', action='store_true')
    p.add_argument('--release-recovery-mode', choices=('headroom','process-loss'))
    args = p.parse_args()
    try:
        require(not args.release_emulator or (args.experimental_sdk == 36 and args.experimental_page_size is not None), 'Release mode requires explicit API36 page trial')
        trial = None
        if args.experimental_sdk is not None or args.experimental_page_size is not None:
            from android_x86_page_device import DeviceContract, PACKAGE, RELEASE
            require(args.experimental_sdk is not None and args.experimental_page_size is not None, "Both experimental options are required")
            trial = DeviceContract(os.environ.get("ANDROID_SERIAL"), args.experimental_sdk, args.experimental_page_size, RELEASE if args.release_emulator else PACKAGE)
            require(not args.out.exists(), "Experimental evidence directory must be new")
        run(args.apk, args.reference, args.out, page_trial=trial, release_mode=args.release_recovery_mode)
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError, KeyError, TypeError) as exc:
        p.exit(1, "Android active battle QA failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
