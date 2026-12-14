"""Disposable emulator-only platform Back control. Never installs TARVOKA."""
import hashlib
import json
import re
import struct
import subprocess
import time
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path("evidence")
PACKAGE = "com.tarvoka.qa.edgecontrol"
COMPONENT = PACKAGE + "/.ControlActivity"
TAG = "TARVOKA_EDGE_CONTROL"
SWIPE = ("2240", "540", "1940", "540", "450")

def adb(*args, binary=False):
    return subprocess.check_output(["adb", "-s", "emulator-5554", *args],
                                   timeout=40, text=not binary)

def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)

def save(name, data):
    path = ROOT / name
    if isinstance(data, bytes):
        path.write_bytes(data)
    else:
        path.write_text(data)

def screen(name):
    data = adb("exec-out", "screencap", "-p", binary=True)
    save(name, data)
    require(data[:8] == b"\x89PNG\r\n\x1a\n" and
            struct.unpack(">II", data[16:24]) == (2280, 1080),
            "Control screen geometry differs from game trial")
    return hashlib.sha256(data).hexdigest()

def verify_focus(activities, displays):
    expected = PACKAGE + "/"
    component = re.compile(r"(?<![\w.])" + re.escape(expected) +
                           r"(\.ControlActivity|" + re.escape(PACKAGE) + r"\.ControlActivity)(?![\w.$])")
    resumed = re.findall(r"(?m)^\s*(?:mResumedActivity|topResumedActivity|ResumedActivity)\s*[:=]\s*(.*)$", activities)
    current = re.findall(r"(?m)^\s*mCurrentFocus\s*=\s*(.*)$", displays)
    blocked = re.compile(r"Application Not Responding|Application Error|ImmersiveModeConfirmation|Splash Screen|Starting Window|Keyguard", re.I)
    def valid(row):
        return len(component.findall(row)) == 1 and not blocked.search(row) and bool(re.search(r"\bu0\b", row))
    require(resumed and all(valid(row) for row in resumed), "Control not resumed")
    require(len(current) == 1 and re.fullmatch(r"Window\{[^}]+\}", current[0]) and valid(current[0]),
            "Control not focused")

def focus(name):
    # API36's 'windows' subcommand does not include mCurrentFocus or
    # InsetsSource frame records. Capture displays and activities separately.
    activities = adb("shell", "dumpsys", "activity", "activities")
    displays = adb("shell", "dumpsys", "window", "displays")
    save(name + "-activities.txt", activities)
    save(name + "-displays.txt", displays)
    verify_focus(activities, displays)
    return displays

def overlay_focused(displays):
    rows = re.findall(r"(?m)^\s*mCurrentFocus\s*=\s*(.*)$", displays)
    return len(rows) == 1 and bool(re.fullmatch(r"Window\{\w+ u0 ImmersiveModeConfirmation\}", rows[0]))

def education_button(xml):
    """Only the exact Android full-screen education button, never an app button."""
    root = ET.fromstring(xml)
    system = {"android", "com.android.systemui"}
    titles = [n for n in root.iter("node") if n.get("text") == "Viewing full screen"
              and n.get("package") in system]
    buttons = [n for n in root.iter("node") if n.get("text") == "Got it"
               and n.get("package") in system and n.get("class") == "android.widget.Button"
               and n.get("enabled") == "true" and n.get("clickable") == "true"]
    require(len(titles) == len(buttons) == 1, "Exact system education controls not found")
    require(titles[0].get("package") == buttons[0].get("package"), "Education package mismatch")
    m = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", buttons[0].get("bounds", ""))
    require(m is not None, "Invalid education button bounds")
    l,t,r,b = map(int,m.groups())
    require(0 < l < r < 2280 and 0 < t < b < 1080 and r-l >= 20 and b-t >= 20,
            "Education button outside expected screen")
    return [(l+r)//2,(t+b)//2]

def settle_immersive_education(p):
    """Acknowledge a visible system education dialog on this disposable emulator.
    No setting overrides, coordinate guessing, foreign dialogs or Back fallback.
    """
    result = {"observed": False, "tap_count": 0}
    for attempt in range(8):
        displays = adb("shell", "dumpsys", "window", "displays")
        if overlay_focused(displays):
            require(pid() == p, "Control PID changed before education")
            result["observed"] = True
            save("education-before-displays.txt", displays)
            screen("education-before.png")
            remote = "/data/local/tmp/tarvoka-edge-education.xml"
            adb("shell", "uiautomator", "dump", remote)
            xml = adb("shell", "cat", remote)
            save("education.xml", xml)
            adb("shell", "rm", "-f", remote)
            point = education_button(xml)
            require(overlay_focused(adb("shell", "dumpsys", "window", "displays")) and pid() == p,
                    "Education focus or PID changed before touch")
            adb("shell", "input", "tap", *map(str,point))
            result.update(tap_count=1, point=point)
            save("education-action.json", json.dumps(result, indent=2) + "\n")
            break
        try:
            verify_focus(adb("shell", "dumpsys", "activity", "activities"), displays)
            # Require two stable observations to avoid a delayed first-run overlay.
            time.sleep(1)
            again = adb("shell", "dumpsys", "window", "displays")
            if overlay_focused(again):
                continue
            verify_focus(adb("shell", "dumpsys", "activity", "activities"), again)
            verify_bars(again, True)
            require(pid() == p, "Control PID changed")
            return result
        except RuntimeError:
            time.sleep(1)
    require(result["tap_count"] == 1, "Immersive education/focus did not settle")
    for attempt in range(10):
        time.sleep(1)
        try:
            after = focus("education-after")
            verify_bars(after, True)
            require(pid() == p, "Control PID changed after education")
            screen("education-after.png")
            return result
        except RuntimeError:
            continue
    raise RuntimeError("System education acknowledgement did not restore immersive control focus")

def right_region(w):
    require(re.findall(r"(?m)^\s*mSystemGestureExclusion=(.*)$", w) == ["SkRegion()"],
            "Missing or nonempty gesture exclusion")
    rects = set(re.findall(r"type=systemGestures frame=\[(\d+),(\d+)\]\[(\d+),(\d+)\] visible=true[^\n]*sideHint=RIGHT\b", w))
    require(len(rects) == 1, "Missing or ambiguous right gesture region")
    l, t, r, b = map(int, next(iter(rects)))
    require(0 <= l < 2240 < r == 2280 and t <= 540 < b and 1940 < l,
            "Exact right-edge swipe not in system gesture region")
    return [l, t, r, b]

def verify_bars(w, immersive):
    states = {}
    for kind in ("statusBars", "navigationBars"):
        values = set(re.findall(r"type=" + kind + r"\b[^\n]*?visible=(true|false)\b", w))
        require(values == {"false" if immersive else "true"},
                "Missing, ambiguous or unexpected system bar visibility: " + kind)
        states[kind] = next(iter(values))
    return states

def pid():
    s = adb("shell", "pidof", PACKAGE).strip()
    require(re.fullmatch(r"[1-9][0-9]*", s), "Missing/ambiguous control PID")
    return s

def logs(p):
    return adb("logcat", "-d", "--pid=" + p, "-v", "brief", "-s", TAG + ":I", "*:S")

def messages(log, p):
    prefix = re.compile(r"^I/" + TAG + r"\s*\(\s*" + p + r"\):\s*(.*)$")
    return [m.group(1) for row in log.splitlines() if (m := prefix.fullmatch(row))]

def trial(immersive):
    name = "immersive" if immersive else "normal"
    p = None
    result = {"mode": name, "swipe": list(map(int, SWIPE)), "valid": False}
    try:
        save(name + "-launch.txt", adb("shell", "am", "start", "-W", "-S",
             "-n", COMPONENT, "--ez", "immersive", str(immersive).lower()))
        time.sleep(3)
        p = pid()
        result["pid"] = p
        if immersive:
            result["education"] = settle_immersive_education(p)
        before = logs(p)
        save(name + "-before-log.txt", before)
        expected = "ready immersive=" + str(immersive).lower()
        baseline = messages(before, p)
        require(baseline and all(x == expected for x in baseline), "Unexpected control baseline")
        result["ready_records"] = len(baseline)
        before_sha = screen(name + "-before.png")
        displays = focus(name + "-before")
        result["right_region"] = right_region(displays)
        result["bars"] = verify_bars(displays, immersive)
        require(pid() == p, "PID changed before swipe")
        adb("shell", "input", "touchscreen", "swipe", *SWIPE)
        time.sleep(2)
        after = logs(p)
        save(name + "-after-log.txt", after)
        after_sha = screen(name + "-after.png")
        focus(name + "-after")
        require(pid() == p, "PID changed after swipe")
        all_msgs = messages(after, p)
        require(all_msgs[:len(baseline)] == baseline, "Baseline log lost")
        observed = all_msgs[len(baseline):]
        allowed = {"started edge=1", "started edge=0", "progress", "cancelled", "committed"}
        require(all(x in allowed for x in observed), "Unexpected callback message")
        exact = observed == ["started edge=1", "progress", "committed"]
        require(not exact or before_sha != after_sha, "Committed control has no visual change")
        result.update(valid=True, events=observed, exact_sequence=exact,
                      screenshot_sha256={"before": before_sha, "after": after_sha},
                      committed=observed.count("committed"),
                      started=sum(x.startswith("started ") for x in observed),
                      progress=observed.count("progress"),
                      cancelled=observed.count("cancelled"))
    except (RuntimeError, subprocess.SubprocessError, ValueError) as e:
        result["error"] = str(e)
    finally:
        try:
            save(name + "-system-log.txt", adb("logcat", "-d", "-v", "brief"))
        except subprocess.SubprocessError:
            pass
    return result

def main():
    self_test()
    ROOT.mkdir(exist_ok=True)
    require(adb("shell", "getprop", "ro.kernel.qemu").strip() == "1", "Emulator required")
    require(adb("shell", "getprop", "ro.build.version.sdk").strip() == "36", "API36 required")
    require(adb("shell", "settings", "get", "secure", "navigation_mode").strip() == "2",
            "Gesture navigation required")
    save("device.txt", adb("shell", "getprop", "ro.product.cpu.abilist") +
         adb("shell", "getconf", "PAGE_SIZE"))
    packages = adb("shell", "pm", "list", "packages", PACKAGE).splitlines()
    require("package:" + PACKAGE not in packages, "Lab package already present")
    installed = adb("install", "lab/control.apk")
    save("install.txt", installed)
    require("Success" in installed.splitlines(), "Lab install failed")
    normal = trial(False)
    immersive = trial(True)
    # Classification is diagnostic only; never promote this to game approval.
    if not normal["valid"] or not immersive["valid"]:
        verdict = "INVALID_CONTROL"
    elif not normal["exact_sequence"]:
        verdict = "NORMAL_CONTROL_NOT_DELIVERED"
    elif not immersive["exact_sequence"]:
        verdict = "IMMERSIVE_CONTROL_NOT_DELIVERED"
    else:
        verdict = "BOTH_PLATFORM_CALLBACKS_DELIVERED"
    receipt = {"schema": 1, "game_installed": False, "game_certified": False,
               "hardware_certified": False, "verdict": verdict,
               "immersive_education_method": "visible_system_dialog_only",
               "normal": normal, "immersive": immersive}
    save("result.json", json.dumps(receipt, indent=2) + "\n")
    print(json.dumps(receipt, indent=2))
    return 0 if verdict == "BOTH_PLATFORM_CALLBACKS_DELIVERED" else 1

def self_test():
    # Exact structure observed in archived API36 game focus receipts.
    a = "  topResumedActivity=ActivityRecord{abc u0 " + COMPONENT + " t8}\n"
    a += "  ResumedActivity: ActivityRecord{abc u0 " + COMPONENT + " t8}\n"
    w = "  mCurrentFocus=Window{abc u0 " + PACKAGE + "/" + PACKAGE + ".ControlActivity}\n"
    w += "  mSystemGestureExclusion=SkRegion()\n"
    w += "  InsetsSource type=systemGestures frame=[2198,0][2280,1080] visible=true sideHint=RIGHT\n"
    verify_focus(a, w)
    require(right_region(w) == [2198, 0, 2280, 1080], "Fixture inset")
    def rejected(fn):
        try:
            fn()
        except RuntimeError:
            return
        raise RuntimeError("Negative fixture unexpectedly accepted")
    rejected(lambda: verify_focus(a, ""))
    rejected(lambda: verify_focus(a, w + w))
    rejected(lambda: verify_focus(a.replace("u0", "u10"), w))
    rejected(lambda: verify_focus(a, w.replace(".ControlActivity}", ".ControlActivityFake}")))
    rejected(lambda: verify_focus(a, w.replace("Window{abc", "Window{Keyguard abc")))
    rejected(lambda: right_region(w.replace("SkRegion()", "SkRegion(1,2,3,4)")))
    rejected(lambda: right_region(w.replace("2198", "2250")))
    for immersive in (False, True):
        v = str(not immersive).lower()
        b = "type=statusBars frame=[0,0][2280,66] visible=" + v + "\n"
        b += "type=navigationBars frame=[0,1014][2280,1080] visible=" + v + "\n"
        verify_bars(b, immersive)
        rejected(lambda: verify_bars(b, not immersive))
    overlay = "  mCurrentFocus=Window{abc u0 ImmersiveModeConfirmation}\n"
    require(overlay_focused(overlay), "Education overlay fixture")
    require(not overlay_focused(overlay + overlay), "Ambiguous education fixture")
    require(not overlay_focused(overlay.replace("u0", "u10")), "Foreign education user fixture")
    xml = ('<hierarchy><node text="Viewing full screen" package="com.android.systemui"/>'
           '<node text="Got it" package="com.android.systemui" class="android.widget.Button" '
           'enabled="true" clickable="true" bounds="[1566,455][1760,588]"/></hierarchy>')
    require(education_button(xml) == [1663,521], "Education button fixture")
    rejected(lambda: education_button(xml.replace("com.android.systemui", PACKAGE)))
    rejected(lambda: education_button(xml.replace("Got it", "Allow")))
    rejected(lambda: education_button(xml.replace("clickable=\"true\"", "clickable=\"false\"")))
    rejected(lambda: education_button(xml.replace("[1566,455][1760,588]", "[0,0][2300,1100]")))
    rejected(lambda: education_button(xml.replace("</hierarchy>", xml[11:-12] + "</hierarchy>")))
    print("PASS strict focus, inset, bar and education fixtures")

if __name__ == "__main__":
    raise SystemExit(main())
