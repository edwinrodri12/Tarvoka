"""Trial only: the same touches as android_pending_order_trial, telling why the
confirmation does not save. Case "stay" never leaves the game."""
import json, re, subprocess, sys, time
from pathlib import Path
here = Path(__file__).resolve().parent
sys.path.insert(0, str(here))
case, apk, reference, out = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), Path(sys.argv[4])
source = (here/"android_pending_order_trial.py").read_text()
if case == "stay":
    start = source.index('        qa.adb("shell","input","keyevent","KEYCODE_HOME")')
    end = source.index('        frame("battle-resumed-pending",original,pending)')
    source = source[:start] + source[end:]
space = {"__name__": "trial", "__file__": str(here/"android_pending_order_trial.py")}
exec(compile(source, "trial", "exec"), space)
qa = space["qa"]
real_wait, real_frame = qa.wait_save, qa.await_frame

def memory(stage):
    try:
        text = qa.string("shell", "dumpsys", "meminfo", qa.PKG)
        for line in text.splitlines():
            if re.search(r"Native Heap:|TOTAL PSS:|Graphics:", line):
                print("MEMORY", stage, line.strip(), flush=True)
    except Exception as exc:
        print("MEMORY", stage, "unknown", exc, flush=True)

def frame(directory, stage, *rest):
    value = real_frame(directory, stage, *rest)
    memory(stage)
    return value

def units(data):
    return {u["id"]: (u["pos"], u.get("moved"), u.get("acted")) for u in json.loads(data)["units"]}

def differences(data, expected, path=""):
    a, b = json.loads(data), expected
    for key in sorted(set(a) | set(b)):
        if a.get(key) != b.get(key):
            print("DIFFERENT", key, str(a.get(key))[:300], "| expected", str(b.get(key))[:300], flush=True)

def wait(name, expected, directory, stage, seconds=90):
    if stage != "after_a":
        return real_wait(name, expected, directory, stage, seconds)
    try:
        return real_wait(name, expected, directory, stage, 20)
    except ValueError:
        pass
    data = qa.snapshot(name)
    print("UNITS after one tap", units(data), flush=True); differences(data, expected)
    for picture in ("restage_a-after", "confirm_a-before", "confirm_a-after"):
        print("PICTURE", picture, qa.surface_evidence(directory/(picture+".png")), flush=True)
    tap = json.loads((directory/"confirm_a-tap.json").read_text()); print("TAP", tap, flush=True)
    for again in range(2, 5):
        qa.adb("shell", "input", "tap", *map(str, tap["physical"])); time.sleep(5)
        data = qa.snapshot(name); print("UNITS after tap", again, units(data), flush=True)
        (directory/("again-%d.png" % again)).write_bytes(qa.adb("exec-out", "screencap", "-p"))
        print("PICTURE again", again, qa.surface_evidence(directory/("again-%d.png" % again)), flush=True)
        if qa.matches(data, expected):
            print("SAVED at tap", again, flush=True); break
    raise ValueError("after_a needed more")

qa.wait_save, qa.await_frame = wait, frame
code = 0
try:
    space["run"](apk, reference, out)
    print("CASE", case, "PASS")
except Exception as exc:
    print("CASE", case, "FAILED", type(exc).__name__, exc); code = 1
log = subprocess.run(["adb", "logcat", "-d", "-v", "threadtime"], capture_output=True, text=True, errors="replace").stdout
print("GAME PID", subprocess.run(["adb", "shell", "pidof", qa.PKG], capture_output=True, text=True).stdout.strip())
for line in log.splitlines():
    if re.search(r"Scudo|lowmemory|SCRIPT ERROR|USER ERROR|am_kill", line): print("LOG", line[:260])
for line in [l for l in log.splitlines() if re.search(r" godot ", l)][-25:]: print("GODOT", line[:220])
sys.exit(code)