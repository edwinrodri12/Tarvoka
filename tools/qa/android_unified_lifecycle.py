"""Exact API36 unified APK: three turns, manual slot, repeated hot resume.

All control templates come from actual archived screenshots, not generated
coordinates. A changed template aborts before the action; never retry or use
Back as fallback. This is a disposable emulator test, not hardware approval.
"""
import hashlib
import io
import json
import re
import subprocess
import sys
import time
import zipfile
from pathlib import Path
from PIL import Image,ImageChops
import android_active_battle_lifecycle as qa
import android_nav_visible_guard as nav
from android_pending_back_action import require_foreground

APK="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
REF="1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5"
HISTORY="343b2bdcf5d31c4c7b2200ee583f7958243a2f101e089cf68f90a55ccd0469c3"
COMMAND="c52e388d0538f452ddf61353b38d7c2367abf5f36acb32a3f995ce33197eb1da"
P="pending_orders/android/"
# Rectangles in actual 2280x1080 archived rasters; points strictly inside.
HOME=([2096,76],(1920,10,2270,145))
FOOT=(10,870,2270,1000)
END=([2106,942],(1950,885,2262,1000))
MENU=([2216,60],(2170,15,2257,102))
SAVE=([629,625],(60,585,1196,665))
RESUME=([629,363],(60,320,1196,408))
DURATIONS=(3,15,45)
ACTIONS=("home","end_initial","menu_after_first","save","resume","end_after_first","home_relaunch","end_relaunch")


def sha(b):return hashlib.sha256(b).hexdigest()


def checked(path,pin,count):
    raw=Path(path).read_bytes();qa.require(sha(raw)==pin,"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw));qa.require(len(z.namelist())==len(set(z.namelist()))==count and z.testzip() is None,"Archive inventory/CRC mismatch")
    return z


def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        qa.require(im.format=="PNG" and im.size==(2280,1080),"Unexpected screenshot geometry")
        return im.convert("RGB")


def templates(history,command):
    with checked(history,HISTORY,304) as h,checked(command,COMMAND,207) as c:
        r=json.loads(h.read(P+"pending-order-receipt.json"))
        qa.require(r["apk_sha256"]==APK and r["status"]=="PASS","Wrong unified reference")
        proof=json.loads(c.read("android/active-battle-receipt.json"))
        qa.require(proof["apk_sha256"]==APK and proof["status"]=="PASS" and proof["network"]["mode"]=="normal","Wrong same-APK command reference")
        qa.require(c.read("source_commit.txt").decode().strip()=="d1424add7fed7a0fb797458dbc6b39fd85157a3f","Wrong command source")
        result={}
        for name,(point,box),raw in (
            ("home",HOME,h.read(P+"launch.png")),
            ("end",END,h.read(P+"end_initial-before.png")),
            ("menu",MENU,h.read(P+"battle-baseline.png")),
            ("save",SAVE,c.read("android/save-before-tap.png")),
            ("resume",RESUME,c.read("android/resume-before-tap.png"))):
            im=image(raw);result[name]=(point,box,im.crop(box).tobytes(),sha(raw))
        result["footer"]=image(h.read(P+"launch.png")).crop(FOOT).tobytes()
        for n in ("save","resume"):
            action=json.loads(c.read("android/"+n+"-tap.json"))
            qa.require(action["physical"]==result[n][0],"Same-APK action/template mismatch")
        return result


def guard_frame(raw,name,templates,top):
    qa.require(top==1014,"Unexpected visible navigation rectangle")
    key="home" if name.startswith("home") else "end" if name.startswith("end") else "menu" if name=="menu_after_first" else name
    point,box,pixels,reference_hash=templates[key]
    im=image(raw)
    l,t,r,b=box;x,y=point
    qa.require(l+8<=x<=r-8 and t+8<=y<=b-8 and b<=top-8,"Control template intersects navigation bar")
    qa.require(im.crop(box).tobytes()==pixels,"Archived control raster differs; no input: "+name)
    if key=="home":
        qa.require(im.crop(FOOT).tobytes()==templates["footer"],"Unified home footer differs; no input")
    return dict(control=name,physical=point,box=list(box),template_rgb_sha256=sha(pixels),
                reference_frame_sha256=reference_hash,actual_frame_sha256=sha(raw),
                clearance_px=top-b,exact_template=True)


def run(apk,reference,history,command,out):
    qa.require(sha(apk.read_bytes())==APK and sha(reference.read_bytes())==REF,"Wrong exact APK/reference")
    ref=qa.load_reference(reference);expected=templates(history,command)
    qa.require(not out.exists(),"Refusing existing evidence directory");out.mkdir(parents=True)
    receipt=dict(schema=1,scope="exact unified APK multi-turn/manual save and three sampled hot resumes",
                 apk_sha256=APK,reference_sha256=REF,status="INCOMPLETE",actions={},frames={},cycles=[],
                 saves={},checkpoints={},hardware_certified=False,production_approved=False)
    def persist():
        (out/"unified-lifecycle-receipt.json").write_text(json.dumps(receipt,indent=2)+"\n")
    def record(name,args):
        raw=qa.adb(*args,timeout=45);(out/name).write_bytes(raw);return sha(raw)
    try:
        qemu=[qa.string("shell","getprop",p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
        sdk=qa.string("shell","getprop","ro.build.version.sdk")
        abis=qa.string("shell","getprop","ro.product.cpu.abilist")
        mode=qa.string("shell","settings","get","secure","navigation_mode")
        qa.require("1" in qemu and sdk=="36" and "x86_64" in abis.split(",") and mode=="2","Wrong isolated emulator")
        qa.require("package:"+qa.PKG not in qa.string("shell","pm","list","packages",qa.PKG).splitlines(),"Existing package")
        (out/"device.json").write_text(json.dumps(dict(qemu=qemu,sdk=sdk,abis=abis,navigation_mode=mode)))
        installed=qa.string("install","--no-incremental","--no-streaming",str(apk))
        (out/"install.txt").write_text(installed);qa.require("Success" in installed.splitlines(),"Install failed")
        component=qa.string("shell","cmd","package","resolve-activity","--brief","-a","android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",qa.PKG).splitlines()[-1]
        qa.require(component==qa.PKG+"/com.godot.game.GodotApp","Wrong launcher")
        qa.adb("logcat","-c")
        receipt["startup_sha256"]=qa.startup_proof.settle_install(out,qa.PKG,qa.adb,qa.string,time.sleep,"36")
        def launch(stage):
            raw=qa.string("shell","am","start","-W","-n",component)
            (out/(stage+"-launch.txt")).write_text(raw)
            qa.require("Status: ok" in raw.splitlines(),"Launch failed")
            time.sleep(3);return qa.pid()
        def focus(pid,name,point=None):
            f=qa.focus(pid,out/name);require_foreground(f,component)
            b=nav.bars(f["windows"]) if point is None else nav.check(f["windows"],{"physical":point})
            qa.require(b["navigationBars"]["rect"]==[0,1014,2280,1080],"Unexpected bar geometry")
            return b
        def frame(stage,pid,prior=None,changed=False):
            path=qa.await_frame(out,stage,pid,prior,changed)
            focus(pid,"focus-"+stage+"-verified.json")
            receipt["frames"][stage]=dict(pid=pid,sha256=sha(path.read_bytes()))
            persist();return path
        def tap(name,pid):
            qa.require(name==ACTIONS[len(receipt["actions"])],"Unexpected action sequence")
            focus(pid,"focus-"+name+"-before.json")
            raw=qa.adb("exec-out","screencap","-p")
            (out/(name+"-before.png")).write_bytes(raw)
            row=guard_frame(raw,name,expected,1014)
            point=row["physical"]
            focus(pid,"focus-"+name+"-dispatch.json",point)
            current=qa.adb("exec-out","screencap","-p")
            (out/(name+"-dispatch.png")).write_bytes(current)
            row["dispatch"]=guard_frame(current,name,expected,1014)
            qa.require(qa.pid()==pid,"PID changed before dispatch")
            receipt["actions"][name]=dict(row,pid=pid,attempted=True,completed=False)
            persist()
            qa.adb("shell","input","touchscreen","tap",*map(str,point))
            time.sleep(2)
            (out/(name+"-after.png")).write_bytes(qa.adb("exec-out","screencap","-p"))
            focus(pid,"focus-"+name+"-after.json",point)
            receipt["actions"][name]["completed"]=True;persist()
        def save(slot,state,name):
            raw=qa.wait_save(slot,state,out,name);receipt["saves"][name]=sha(raw);persist();return raw
        def preserve(slot,data,name):
            raw=qa.snapshot(slot);qa.require(raw==data,"Save bytes changed: "+name)
            (out/(name+".json")).write_bytes(raw);receipt["checkpoints"][name]=sha(raw);persist()
        original=launch("initial");receipt["original_pid"]=original;persist()
        home=frame("launch",original)
        tap("home",original);frame("battle-initial",original,home,True)
        tap("end_initial",original);first=save(qa.AUTO,ref["after_first"],"first-auto")
        battle=frame("battle-first",original,home,True)
        tap("menu_after_first",original);frame("command",original,battle,True)
        tap("save",original);manual=save(qa.MANUAL,ref["after_first"],"first-manual")
        tap("resume",original);battle=frame("battle-saved",original,home,True)
        for i,duration in enumerate(DURATIONS,1):
            name=f"cycle-{i}"
            row=dict(index=i,background_seconds=duration,pid=original,status="INCOMPLETE")
            receipt["cycles"].append(row);persist()
            row["before_surface_sha256"]=record(name+"-before-surface.txt",("shell","dumpsys","SurfaceFlinger"))
            qa.adb("shell","input","keyevent","KEYCODE_HOME")
            time.sleep(duration)
            activity=qa.string("shell","dumpsys","activity","activities")
            (out/(name+"-background.txt")).write_text(activity);qa.background_component(activity)
            qa.require(qa.pid()==original,"Background killed process")
            qa.require(launch(name+"-resume")==original,"Resume restarted process")
            row["after_surface_sha256"]=record(name+"-after-surface.txt",("shell","dumpsys","SurfaceFlinger"))
            restored=frame("battle-resumed-"+str(i),original,battle)
            preserve(qa.AUTO,first,name+"-auto");preserve(qa.MANUAL,manual,name+"-manual")
            row.update(status="PASS",frame_sha256=sha(restored.read_bytes()),frame_byte_identical=restored.read_bytes()==battle.read_bytes());persist()
        tap("end_after_first",original);second=save(qa.AUTO,ref["after_second"],"second-auto")
        preserve(qa.MANUAL,manual,"second-manual");frame("battle-second",original,home,True)
        qa.adb("shell","am","force-stop",qa.PKG);qa.confirm_stopped(out)
        cold=launch("cold");qa.require(cold!=original,"Cold process retained PID");receipt["cold_pid"]=cold
        cold_home=frame("cold-home",cold,home)
        preserve(qa.AUTO,second,"cold-auto");preserve(qa.MANUAL,manual,"cold-manual")
        tap("home_relaunch",cold);frame("battle-cold",cold,cold_home,True)
        tap("end_relaunch",cold);save(qa.AUTO,ref["after_third"],"third-auto")
        preserve(qa.MANUAL,manual,"third-manual");frame("battle-third",cold,cold_home,True)
        focus(cold,"focus-final.json")
        events=qa.string("logcat","-d","-b","events","-v","brief");(out/"events.txt").write_text(events)
        qa.require(not any(qa.PKG in l and re.search(r"am_crash|am_anr",l) for l in events.splitlines()),"Crash or ANR")
        log=qa.string("logcat","-d","-v","brief");(out/"final-logcat.txt").write_text(log)
        qa.require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",log),"Runtime error")
        qa.require(qa.pid()==cold and len(receipt["actions"])==8 and len(receipt["checkpoints"])==10,"Incomplete lifecycle")
        receipt["status"]="PASS"
    except (ValueError,OSError,RuntimeError,subprocess.SubprocessError,KeyError,TypeError) as exc:
        receipt.update(status="FAIL",error=str(exc));raise
    finally:
        for filename,args in (("final-logcat.txt",("logcat","-d","-v","brief")),("final-threadtime.txt",("logcat","-d","-v","threadtime")),("final-surface.txt",("shell","dumpsys","SurfaceFlinger"))):
            if not (out/filename).exists():
                try:record(filename,args)
                except (OSError,subprocess.SubprocessError):pass
        persist()


if __name__=="__main__":
    if len(sys.argv)!=6:raise SystemExit("Usage: android_unified_lifecycle.py APK REF HISTORY.zip COMMAND.zip OUT")
    run(*map(Path,sys.argv[1:]))
