"""Counterbalanced API36 native Back control; no Godot/game installation.

Repeat each visibility mode twice in reverse order on one disposable emulator.
Do not retry a missed swipe within a trial, alter gesture coordinates, or treat
missing delivery as success. The experiment's output is not a release gate.
"""
import hashlib
import json
import re
import subprocess
import time
from pathlib import Path

import api36_platform_edge_control as base

ORDERS = (
    ("normal", "status-hidden", "immersive", "navigation-hidden"),
    ("navigation-hidden", "immersive", "status-hidden", "normal"),
)
CALLBACK = ["started edge=1", "progress", "committed"]
COMPONENT = base.PACKAGE + "/" + base.PACKAGE + ".ControlActivity"


def need(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def window_id(displays):
    rows = re.findall(r"(?m)^\s*mCurrentFocus=(.*)$", displays)
    need(len(rows) == 1 and re.fullmatch(r"Window\{\w+ u0 " + re.escape(COMPONENT) + r"\}", rows[0]), "Exact current window not established")
    return rows[0]


def system_counts(log, window):
    rows = [s for s in log.splitlines() if re.search(r"^[VDIWEAF]/CoreBackPreview\s*\(\s*\d+\):", s)]
    registrations = [s for s in rows if window + ": Setting back callback " in s]
    valid = bool(registrations and "mPriority=0," in registrations[-1] and "mIsAnimationCallback=true" in registrations[-1])
    dispatches = [s for s in rows if "startBackNavigation " in s and "currentFocus=" + window in s]
    return dict(registered=valid, dispatches=len(dispatches))


def classify(events, dispatches, changed):
    if events == CALLBACK and dispatches == 1 and changed:
        return "DELIVERED"
    if not events and dispatches == 0:
        return "NOT_DISPATCHED"
    if not events and dispatches == 1:
        return "DISPATCH_WITHOUT_APP_CALLBACK"
    return "PARTIAL_OR_UNEXPECTED"


def core(name):
    data = base.adb("logcat", "-d", "-v", "brief", "-s", "CoreBackPreview:D", "*:S")
    base.save(name + "-core.txt", data)
    return data


def diagnostics(name):
    # These are supplemental snapshots, not proof of input delivery.
    for suffix, command in (
        ("input", ("shell", "dumpsys", "input")),
        ("systemui", ("shell", "dumpsys", "activity", "service", "com.android.systemui/.SystemUIService")),
    ):
        try:
            data = base.adb(*command)
            base.save(name + "-" + suffix + ".txt", data)
        except (subprocess.SubprocessError, OSError) as exc:
            base.save(name + "-" + suffix + "-error.txt", str(exc))


def trial(block, ordinal, mode):
    prefix = f"b{block}-t{ordinal}-{mode}"
    hide_status, hide_navigation = base.MODES[mode]
    result = dict(block=block, ordinal=ordinal, mode=mode, swipe=list(map(int,base.SWIPE)), valid=False, dispatched_input=False)
    try:
        base.save(prefix + "-launch.txt", base.adb("shell", "am", "start", "-W", "-S", "-n", base.COMPONENT, "--es", "bar_mode", mode))
        time.sleep(3)
        p = base.pid()
        result["pid"] = p
        if hide_status or hide_navigation:
            result["education"] = base.settle_immersive_education(p, hide_status, hide_navigation, prefix + "-education")
        # Preserve two matching windows, PID, bars and app readiness after
        # rotation/recreation. Never infer readiness from a single log message.
        a = base.focus(prefix + "-stable1")
        wa = window_id(a)
        base.verify_bars(a, hide_status, hide_navigation)
        ra = base.right_region(a)
        first = base.logs(p)
        base.save(prefix + "-stable1-log.txt", first)
        baseline = base.messages(first,p)
        need(baseline and all(x == "ready mode=" + mode for x in baseline), "Unready or contaminated baseline")
        diagnostics(prefix + "-before")
        time.sleep(2)
        b = base.focus(prefix + "-stable2")
        wb = window_id(b)
        bars = base.verify_bars(b, hide_status, hide_navigation)
        need(wa == wb and base.pid() == p and base.right_region(b) == ra, "Window/PID/region changed while settling")
        second = base.logs(p)
        base.save(prefix + "-stable2-log.txt", second)
        need(base.messages(second,p) == baseline, "Baseline changed while settling")
        previous = system_counts(core(prefix + "-before"), wb)
        need(previous == dict(registered=True,dispatches=0), "Registration or pre-swipe system dispatch invalid")
        before = base.screen(prefix + "-before.png")
        # Final focused-window/geometry verification immediately before the
        # single injection. There is no fallback key, retry, or coordinate search.
        c = base.focus(prefix + "-dispatch")
        need(window_id(c) == wb and base.pid() == p and base.right_region(c) == ra and base.verify_bars(c,hide_status,hide_navigation) == bars, "Dispatch precondition changed")
        need(base.messages(base.logs(p),p) == baseline, "Pre-swipe callbacks changed")
        result.update(window=wb, ready_records=len(baseline), bars=bars, right_region=ra)
        started = time.monotonic_ns()
        base.adb("shell", "input", "touchscreen", "swipe", *base.SWIPE)
        result.update(dispatched_input=True, injection_elapsed_ms=round((time.monotonic_ns()-started)/1e6,3))
        time.sleep(2)
        after_log = base.logs(p)
        base.save(prefix + "-after-log.txt", after_log)
        msgs = base.messages(after_log,p)
        need(msgs[:len(baseline)] == baseline, "Baseline log lost")
        events = msgs[len(baseline):]
        after = base.screen(prefix + "-after.png")
        d = base.focus(prefix + "-after")
        need(window_id(d) == wb and base.pid() == p, "Focus/PID changed after gesture")
        observed_bars = {}
        for kind in ("statusBars","navigationBars"):
            values = set(re.findall(r"type=" + kind + r"\b[^\n]*?visible=(true|false)\b",d))
            need(len(values) == 1, "Ambiguous post-swipe bar visibility")
            observed_bars[kind] = next(iter(values))
        post = system_counts(core(prefix + "-after"), wb)
        diagnostics(prefix + "-after")
        need(post["registered"], "Callback no longer registered")
        result.update(valid=True, events=events, system_dispatches=post["dispatches"],
                      bars_after=observed_bars, screenshots={"before":before,"after":after},
                      delivery=classify(events,post["dispatches"],before != after))
    except (RuntimeError, subprocess.SubprocessError, OSError, ValueError) as exc:
        result.update(error=str(exc),delivery="INVALID")
    base.save(prefix + "-receipt.json", json.dumps(result,indent=2)+"\n")
    return result


def summarize(rows):
    states = {mode: [r["delivery"] for r in rows if r["mode"] == mode] for mode in base.MODES}
    unique_pids = len({r.get("pid") for r in rows}) == 8 and all(r.get("pid") for r in rows)
    complete = len(rows) == 8 and unique_pids and all(len(v)==2 for v in states.values()) and all(r["valid"] for r in rows)
    normal_reproducible = states["normal"] == ["DELIVERED","DELIVERED"]
    return dict(schema=1, scope="counterbalanced native emulator diagnostic only",
                game_certified=False,hardware_certified=False,game_installed=False,
                complete=bool(complete),normal_reproducible=normal_reproducible,
                repeatable_modes=[m for m,v in states.items() if len(v)==2 and v[0]==v[1] and v[0]!="INVALID"],
                delivery_by_mode=states,trials=rows)


def self_test():
    base.self_test()
    w = "Window{abc u0 " + COMPONENT + "}"
    other = w.replace("{abc ","{def ")
    a = "D/CoreBackPreview( 586): " + w + ": Setting back callback OnBackInvokedCallbackInfo{mPriority=0, mIsAnimationCallback=true}"
    b = "D/CoreBackPreview( 586): startBackNavigation currentFocus=" + w
    foreign = b.replace(w,other)
    need(system_counts(a+"\n"+foreign,w) == dict(registered=True,dispatches=0),"Foreign window counted")
    need(system_counts(a+"\n"+b,w) == dict(registered=True,dispatches=1),"Exact window dispatch missing")
    need(not system_counts(a.replace("mPriority=0","mPriority=-1"),w)["registered"],"Default callback accepted")
    need(classify(CALLBACK,1,True)=="DELIVERED","Positive classification")
    need(classify(CALLBACK,0,True)=="PARTIAL_OR_UNEXPECTED","Missing system dispatch accepted")
    need(classify(CALLBACK,1,False)=="PARTIAL_OR_UNEXPECTED","No visual receipt accepted")
    need(classify([],0,True)=="NOT_DISPATCHED","Pixel change accepted as Back")
    need(classify([],1,False)=="DISPATCH_WITHOUT_APP_CALLBACK","Dispatch without callback misclassified")
    rows=[dict(mode=m,pid=str(i+1),valid=True,delivery="DELIVERED") for i,m in enumerate(ORDERS[0]+ORDERS[1])]
    need(summarize(rows)["complete"] and summarize(rows)["normal_reproducible"],"Complete fixture")
    rows[0]["delivery"]="NOT_DISPATCHED"
    need(not summarize(rows)["normal_reproducible"],"Unstable normal promoted")
    rows[0]["pid"]=rows[1]["pid"]
    need(not summarize(rows)["complete"],"PID reuse accepted")
    print("PASS counterbalanced classification and exact-window fixtures")


def main():
    self_test()
    base.ROOT.mkdir(exist_ok=True)
    for key, value in (("ro.kernel.qemu","1"),("ro.build.version.sdk","36")):
        need(base.adb("shell","getprop",key).strip()==value,"Wrong emulator profile")
    need(base.adb("shell","settings","get","secure","navigation_mode").strip()=="2","Gesture navigation required")
    base.save("device.txt",base.adb("shell","getprop","ro.product.cpu.abilist")+base.adb("shell","getconf","PAGE_SIZE"))
    need("package:"+base.PACKAGE not in base.adb("shell","pm","list","packages",base.PACKAGE).splitlines(),"Lab already installed")
    install=base.adb("install","lab/control.apk")
    base.save("install.txt",install)
    need("Success" in install.splitlines(),"Install failed")
    rows=[]
    for block,order in enumerate(ORDERS,1):
        for ordinal,mode in enumerate(order,1):
            rows.append(trial(block,ordinal,mode))
    result=summarize(rows)
    base.save("result.json",json.dumps(result,indent=2)+"\n")
    print(json.dumps(result,indent=2))
    # Diagnostic validity is distinct from delivery. No green result unless
    # both normal controls delivered and every trial is unambiguous.
    return 0 if result["complete"] and result["normal_reproducible"] and all(r["delivery"] in ("DELIVERED","NOT_DISPATCHED") for r in rows) else 1


if __name__=="__main__":
    raise SystemExit(main())
