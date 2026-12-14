"""One exact safe-content APK, one measured home action, no tactical input.

Preserve calibration evidence even when the active-battle resume fails.
The home pixels must match the independently archived corrected menu before
any input; never reuse the historical tactical coordinates or retry the tap.
"""
import hashlib
import io
import json
import re
import subprocess
import sys
import time
from pathlib import Path

from PIL import Image
import android_active_battle_lifecycle as qa
import android_safe_content_probe as probe
import android_nav_visible_guard as guard
from android_pending_back_action import require_foreground,background_component

APK="5aa7a4eca162be5322f98d6f0194d4176855f1f2356ddb7d6af6c497051730e3"
REFERENCE="1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5"
HOME_RGB="0a1ff292d1e799f047b11517f88a1d87c7d25b62bf4e955d1d64f96edae8ae91"
POINT=[2107,72]
BBOX=[1954,19,2261,125]


def sha(b):return hashlib.sha256(b).hexdigest()


def home_anchor(raw,bar_top,point):
    with Image.open(io.BytesIO(raw)) as im:
        qa.require(im.format=="PNG" and im.size==(2280,1080),"Wrong home capture geometry")
        rgb=sha(im.convert("RGB").tobytes())
    qa.require(rgb==HOME_RGB,"Home pixels differ from exact corrected reference; no input")
    qa.require(point==POINT and bar_top==1014,"Unexpected anchor/bar geometry")
    l,t,r,b=BBOX;x,y=point
    qa.require(l+8<=x<=r-8 and t+8<=y<=b-8 and y<=bar_top-8,"Anchor outside complete outline")
    return {"rgb_sha256":rgb,"png_sha256":sha(raw),"outline_bbox":BBOX,"physical":point,
            "outline_clearance_px":min(x-l,r-x,y-t,b-y)}



def wait_home(out,pid,component,*,capture=probe.shot,clock=time.monotonic,sleep=time.sleep):
    """Two consecutive exact menu frames; splash is not ready, no input here."""
    deadline=clock()+120
    trace=[];streak=0
    for attempt in range(1,26):
        if clock()>=deadline:break
        name=f"home-attempt-{attempt:02d}"
        sample=capture(out,name,pid,component)
        raw=(out/(name+".png")).read_bytes()
        qa.require(sample["pid"]==pid and sample["png_sha256"]==sha(raw),"Home capture receipt mismatch")
        top=sample["bars"]["navigationBars"]["rect"][1]
        qa.require(top==1014,"Home bar geometry changed")
        try:
            anchor=home_anchor(raw,top,POINT)
        except ValueError as exc:
            if str(exc)!="Home pixels differ from exact corrected reference; no input":raise
            streak=0
            row=dict(name=name,pid=pid,png_sha256=sha(raw),status="REJECT",reason=str(exc))
        else:
            streak+=1
            row=dict(name=name,pid=pid,png_sha256=sha(raw),status="READY",anchor=anchor)
        trace.append(row)
        (out/"home-readiness-trace.json").write_text(json.dumps(trace,indent=2)+"\n")
        if streak==2:
            # Preserve the exact source capture and all its corresponding receipts.
            for suffix in (".png","-focus.json","-focus-after.json","-process-log.txt"):
                (out/("home"+suffix)).write_bytes((out/(name+suffix)).read_bytes())
            return sample
        sleep(3)
    raise ValueError("Exact corrected home never ready twice; no input")


def saves(out,name):
    listing=qa.string("shell","run-as",qa.PKG,"ls","-1","files")
    (out/(name+"-files.txt")).write_text(listing+"\n")
    names=listing.splitlines()
    result={}
    for slot in (qa.AUTO,qa.MANUAL):
        for member in (slot,slot+".bak",slot+".tmp"):
            if member in names:
                data=qa.adb("exec-out","run-as",qa.PKG,"cat","files/"+member)
                qa.require(0<len(data)<=262144,"Invalid slot size")
                (out/(name+"-"+member)).write_bytes(data)
                result[member]=sha(data)
    return result


def diagnostics(out,name):
    """Supplemental actual SurfaceFlinger/window/input receipts, no writes."""
    for suffix,args in (("surface",("shell","dumpsys","SurfaceFlinger")),
                        ("windows",("shell","dumpsys","window","windows")),
                        ("input",("shell","dumpsys","input"))):
        try:
            raw=qa.adb(*args,timeout=45)
            (out/(name+"-"+suffix+".txt")).write_bytes(raw)
        except (OSError,subprocess.SubprocessError) as exc:
            (out/(name+"-"+suffix+"-error.txt")).write_text(str(exc))


def run(apk,reference,out):
    qa.require(sha(apk.read_bytes())==APK and sha(reference.read_bytes())==REFERENCE,"Wrong exact APK/reference")
    ref=qa.load_reference(reference)
    out.mkdir(parents=True,exist_ok=False)
    result={"schema":1,"scope":"safe-content battle entry and same-process resume calibration only",
            "apk_sha256":APK,"reference_sha256":REFERENCE,"home_actions":0,"tactical_actions":0,
            "battle_entry_pass":False,"battle_resume_pass":False,"gesture_certified":False,
            "tactical_input_certified":False,"full_ui_certified":False,
            "hardware_certified":False,"production_approved":False}
    def persist():
        (out/"battle-entry-receipt.json").write_text(json.dumps(result,indent=2)+"\n")
    try:
        qemu=[qa.string("shell","getprop",p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
        sdk=qa.string("shell","getprop","ro.build.version.sdk")
        abis=qa.string("shell","getprop","ro.product.cpu.abilist")
        mode=qa.string("shell","settings","get","secure","navigation_mode")
        qa.require("1" in qemu and sdk=="36" and "x86_64" in abis.split(",") and mode=="2","Wrong emulator")
        qa.require("package:"+qa.PKG not in qa.string("shell","pm","list","packages",qa.PKG).splitlines(),"Existing package")
        (out/"device.json").write_text(json.dumps(dict(qemu=qemu,sdk=sdk,abis=abis,navigation_mode=mode)))
        installed=qa.string("install","--no-incremental","--no-streaming",str(apk))
        (out/"install.txt").write_text(installed)
        qa.require("Success" in installed.splitlines(),"Install failed")
        component=qa.string("shell","cmd","package","resolve-activity","--brief","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",qa.PKG).splitlines()[-1]
        qa.require(component==qa.PKG+"/com.godot.game.GodotApp","Unexpected component")
        qa.adb("logcat","-c")
        result["startup_sha256"]=qa.startup_proof.settle_install(out,qa.PKG,qa.adb,qa.string,time.sleep,"36")
        def launch(name):
            raw=qa.string("shell","am","start","-W","-n",component)
            (out/(name+"-launch.txt")).write_text(raw)
            qa.require("Status: ok" in raw.splitlines(),"Launch failed")
            time.sleep(12)
            return qa.pid()
        pid=launch("initial");result["pid"]=pid
        home=wait_home(out,pid,component)
        raw=(out/"home.png").read_bytes()
        action=home_anchor(raw,home["bars"]["navigationBars"]["rect"][1],POINT)
        result["home"]=home;result["anchor"]=action
        result["pre_entry_saves"]=saves(out,"pre-entry")
        qa.require(not result["pre_entry_saves"],"Fresh install unexpectedly has a battle slot")
        f=qa.focus(pid,out/"focus-home-dispatch.json")
        require_foreground(f,component)
        qa.require(guard.check(f["windows"],{"physical":POINT})==home["bars"],"Bar geometry changed before tap")
        fresh=qa.adb("exec-out","screencap","-p")
        (out/"home-dispatch.png").write_bytes(fresh)
        home_anchor(fresh,1014,POINT)
        qa.require(qa.pid()==pid,"PID changed before tap")
        # Record attempted input before invoking it; never send another tap.
        result["home_actions"]=1;persist()
        qa.adb("shell","input","touchscreen","tap",*map(str,POINT))
        time.sleep(2)
        result["post_tap"]=probe.shot(out,"post-tap",pid,component)
        qa.require(result["post_tap"]["bars"]==home["bars"],"Bar geometry changed at entry")
        battle=qa.await_frame(out,"battle-initial",pid,out/"home.png",True)
        result["battle_initial"]=probe.shot(out,"battle-calibration",pid,component)
        marks=qa.surface_evidence(out/"battle-calibration.png")
        qa.require_surface("battle-calibration",marks)
        qa.require(qa.difference_fraction(battle,out/"battle-calibration.png")<=.15,"Calibration frame changed surface")
        result["entry_saves"]=saves(out,"battle-entry")
        qa.require(not any(n.startswith(qa.MANUAL) for n in result["entry_saves"]),"Unexpected manual slot")
        if qa.AUTO in result["entry_saves"]:
            raw=(out/("battle-entry-"+qa.AUTO)).read_bytes()
            qa.require(qa.matches(raw,ref["initial"]),"Unexpected initial autosave")
        result["initial_autosave_verified"]=qa.AUTO in result["entry_saves"]
        result["battle_entry_pass"]=True
        result["battle_marks"]=marks
        diagnostics(out,"battle-entry");persist()
        # No tactical actions. Test same-process active-battle resume as a
        # separate result, preserving entry evidence even on a Surface failure.
        qa.adb("shell","input","keyevent","KEYCODE_HOME")
        time.sleep(3)
        background=qa.string("shell","dumpsys","activity","activities")
        (out/"background-activities.txt").write_text(background)
        background_component(background)
        qa.require(qa.pid()==pid and launch("resume")==pid,"Resume changed process")
        resumed=qa.await_frame(out,"battle-resumed",pid,battle)
        result["battle_resumed"]=probe.shot(out,"battle-resumed-calibration",pid,component)
        qa.require_surface("battle-resumed-calibration",qa.surface_evidence(out/"battle-resumed-calibration.png"))
        qa.require(result["battle_resumed"]["bars"]==home["bars"],"Resume bar mismatch")
        result["resume_saves"]=saves(out,"battle-resume")
        qa.require(result["resume_saves"]==result["entry_saves"],"Sampled save slots changed on resume")
        result["resume_frame_sha256"]=sha(resumed.read_bytes())
        result["battle_resume_pass"]=True
        diagnostics(out,"battle-resume")
        log=qa.string("logcat","-d","-v","brief")
        (out/"final-logcat.txt").write_text(log)
        qa.require("TARVOKA_BACK_BRIDGE" not in log,"Unexpected Back callback")
        qa.require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",log),"Runtime error")
        result["status"]="PASS"
    except (ValueError,KeyError,OSError,subprocess.SubprocessError,RuntimeError) as exc:
        result["status"]="FAIL";result["error"]=str(exc)
        raise
    finally:
        if not (out/"final-logcat.txt").exists():
            try:(out/"final-logcat.txt").write_text(qa.string("logcat","-d","-v","brief"))
            except (OSError,subprocess.SubprocessError):pass
        persist()


if __name__=="__main__":
    if len(sys.argv)!=4:raise SystemExit("Usage: android_safe_content_battle_entry.py APK REFERENCE OUTPUT")
    run(*map(Path,sys.argv[1:]))
