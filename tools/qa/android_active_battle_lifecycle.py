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
import android_battle_focus as focus_proof
import android_battle_startup as startup_proof
from android_qa_focus import background_component, foreground_component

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


def focus(expected, evidence=None):
    sample = dict(pid=string("shell","pidof",PKG),
                  activities=string("shell","dumpsys","activity","activities"),
                  windows=string("shell","dumpsys","window","displays"))
    if evidence is not None:
        focus_proof.save(evidence,sample,expected,PKG)
    else:
        focus_proof.validate(sample,expected,PKG)
    return sample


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
        focus(expected_pid, out / f"focus-{stage}-attempt-{i:02d}.json")
        path = out / f"{stage}-attempt-{i:02d}.png"
        path.write_bytes(adb("exec-out", "screencap", "-p"))
        focus(expected_pid, out / f"focus-{stage}-attempt-{i:02d}-after.json")
        row = {"file": path.name, "pid": expected_pid,
               "capture_sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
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
            focus(expected_pid, out / f"focus-{stage}-accepted.json")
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


STOP_FILES = ("stopped-pid.txt", "stopped-pid-status.txt", "stopped-pid-stderr.txt")
TERMINAL_FILES = ("launcher.txt", "background-activities.txt", "background-pid.txt",
                  *STOP_FILES, "events.txt", "final-logcat.txt")


def validate_stopped(root):
    require((root / STOP_FILES[1]).read_text().strip() == "1" and
            not (root / STOP_FILES[0]).read_bytes() and not (root / STOP_FILES[2]).read_bytes(),
            "Force-stop absence not confirmed")
    return {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in STOP_FILES}


def confirm_stopped(out):
    """Accept only pidof's expected no-match exit, with no diagnostic output."""
    status, stderr = 0, b""
    try:
        stopped = string("shell", "pidof", PKG).encode()
    except subprocess.CalledProcessError as exc:
        status, stopped, stderr = exc.returncode, exc.stdout or b"", exc.stderr or b""
    (out / STOP_FILES[0]).write_bytes(stopped)
    (out / STOP_FILES[1]).write_text(str(status) + "\n")
    (out / STOP_FILES[2]).write_bytes(stderr)
    return validate_stopped(out)


def terminal_receipt(root):
    return {name: hashlib.sha256((root / name).read_bytes()).hexdigest() for name in TERMINAL_FILES}


def physical_point(name,point,expected_sdk="33"):
    if expected_sdk=="36":
        from android_unified_active_visual import POINTS as safe_points
        return tuple(safe_points[name])
    require(expected_sdk=="33","Unexpected QA SDK")
    return ANDROID_2D_MENU if name=="menu_after_first" else (round(2280*point[0]),round(1080*point[1]))


def run(apk, reference, out, network_mode="normal", *, expected_sdk="33", visual_guard=None):
    require(expected_sdk in ("33","36") and (visual_guard is not None)==(expected_sdk=="36"),"Exact API36 visual opt-in required")
    if expected_sdk=="36":
        from android_unified_active_visual import APK, REF
        require(hashlib.sha256(apk.read_bytes()).hexdigest()==APK,"Wrong exact unified APK")
        require(hashlib.sha256(reference.read_bytes()).hexdigest()==REF,"Wrong unchanged battle reference")
    require(network_mode in ("normal", "offline"), "Invalid battle network mode")
    ref = load_reference(reference)
    require(not out.exists(), "Refusing existing active-battle evidence directory")
    out.mkdir(parents=True, exist_ok=False)
    if visual_guard is not None:
        visual_dir=out.parent/"visual-dispatch"
        visual_dir.mkdir(exist_ok=False)
    qemu = [string("shell", "getprop", p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    abis = string("shell", "getprop", "ro.product.cpu.abilist")
    sdk = string("shell", "getprop", "ro.build.version.sdk")
    (out / "device-qemu.txt").write_text("\n".join(qemu))
    (out / "device-abis.txt").write_text(abis)
    (out / "device-sdk.txt").write_text(sdk)
    require("1" in qemu and "x86_64" in abis.split(",") and sdk == expected_sdk, "Refusing non-QA emulator")
    if expected_sdk=="36":
        mode=string("shell","settings","get","secure","navigation_mode")
        (out/"navigation-mode.txt").write_text(mode+"\n")
        require(mode=="2","Refusing non-gesture navigation mode")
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
        if expected_sdk=="33":
            adb("shell", "settings", "put", "secure", "immersive_mode_confirmations", "confirmed")
        network = NetworkProof(out, network_mode, string, adb, time.sleep)
        network.start()
        adb("logcat", "-c")
        startup = startup_proof.settle_install(out,PKG,adb,string,time.sleep,expected_sdk)
        def launch(stage):
            if stage != "initial": network.check("before-launch-" + stage)
            raw=string("shell", "am", "start", "-W", "-n", component)
            (out/(stage+"-launch.txt")).write_text(raw+"\n")
            require("Status: ok" in raw.splitlines(), "Launch failed")
            time.sleep(3)
            current = pid()
            (out/(stage+"-pid.txt")).write_text(current+"\n")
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
            before=focus(expected, out / f"focus-tap-{name}-before.json")
            x,y = ref["points"][name]
            physical = physical_point(name,(x,y),expected_sdk)
            # Desktop has an extra camera mode control. The archived real
            # Android 2D HUD shows menu as the rightmost top button.
            raw=adb("exec-out","screencap","-p")
            (out / (name + "-before-tap.png")).write_bytes(raw)
            if visual_guard is not None:
                dispatch=focus(expected)
                evidence=visual_dir/(name+"-focus.json")
                focus_proof.save(evidence,dispatch,expected,PKG)
                verified=visual_guard.inspect(name,raw,dispatch["windows"],list(physical))
                import android_nav_visible_guard as nav
                require(nav.check(before["windows"],{"physical":list(physical)})==verified["bars"],"Pre-dispatch navigation changed")
                require(foreground_component(before["activities"],before["windows"])==foreground_component(dispatch["activities"],dispatch["windows"])==component,"Pre-dispatch activity changed")
                (visual_dir/(name+"-dispatch.json")).write_text(json.dumps({"visual":verified,"dispatch_focus_sha256":hashlib.sha256(evidence.read_bytes()).hexdigest()},indent=2))
            (out / (name + "-tap.json")).write_text(json.dumps({"control": name,
                "desktop_normalized": [x,y], "physical": list(physical), "pid": expected}))
            require(pid() == expected, "Process changed immediately before battle input")
            adb("shell", "input", "tap", *map(str,physical))
            time.sleep(2)
            (out / (name + "-after-tap.png")).write_bytes(adb("exec-out", "screencap", "-p"))
            after=focus(expected, out / f"focus-tap-{name}-after.json")
            if visual_guard is not None:
                require(nav.check(after["windows"],{"physical":list(physical)})==verified["bars"],"Post-dispatch navigation changed")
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
        background_component(activity)
        background_pid = pid()
        (out / "background-pid.txt").write_text(background_pid + "\n")
        require(background_pid == original, "Background killed process")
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
        confirm_stopped(out)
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
        network_receipt = network.finish()
        final = focus(cold, out / "focus-final.json")
        require(foreground_component(final["activities"], final["windows"]) == component,
                "Final battle foreground activity changed")
        events = string("logcat", "-d", "-b", "events", "-v", "brief")
        (out / "events.txt").write_text(events)
        require(not any(PKG in l and re.search(r"am_crash|am_anr", l) for l in events.splitlines()), "Crash or ANR")
        log = string("logcat", "-d", "-v", "brief")
        (out / "final-logcat.txt").write_text(log)
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION", log), "Runtime error in emulator log")
        require(pid() == cold, "Final battle process changed")
        result = dict(schema=6, status="PASS", original_pid=original, cold_pid=cold,
                      startup_sha256=startup,
                      focus=focus_proof.manifest(out),
                      terminal_evidence=terminal_receipt(out),
                      network=network_receipt,
                      checkpoints=checkpoints,
                      apk_sha256=hashlib.sha256(apk.read_bytes()).hexdigest(),
                      saves={k: hashlib.sha256(v).hexdigest() for k,v in
                             (("first",first),("manual",manual),("second",second),("third",third))},
                      physical_phone=False, scope="actual touch turns, active-battle resume and cold restore")
        (out / "active-battle-receipt.json").write_text(json.dumps(result, indent=2))
        print("PASS Android active battle: real touch turns, same PID resume, cold restoration, manual slot unchanged")
    finally:
        if not (out / "final-logcat.txt").exists():
            try:
                (out / "final-logcat.txt").write_text(string("logcat", "-d", "-v", "brief"))
            except subprocess.SubprocessError:
                pass


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk", type=Path)
    p.add_argument("reference", type=Path)
    p.add_argument("out", type=Path)
    p.add_argument("--network-mode", choices=("normal", "offline"), default="normal")
    p.add_argument("--expected-sdk", choices=("33","36"),default="33")
    p.add_argument("--visual-archives",nargs=3,type=Path,metavar=("UNIFIED","HISTORY","ORIGINAL"))
    args = p.parse_args()
    try:
        guard=None
        if args.visual_archives:
            from android_unified_active_visual import Guard
            guard=Guard(*args.visual_archives)
        run(args.apk, args.reference, args.out, args.network_mode,expected_sdk=args.expected_sdk,visual_guard=guard)
    except (ValueError, OSError, RuntimeError, subprocess.SubprocessError, KeyError, TypeError) as exc:
        p.exit(1, "Android active battle QA failed: " + str(exc) + "\n")


if __name__ == "__main__":
    main()
