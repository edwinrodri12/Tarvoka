#!/usr/bin/env python3
"""Real Android trial on the exact certified APK; no writes to app storage."""
import argparse
import hashlib
import json
import math
import re
import subprocess
import time
from pathlib import Path

from PIL import Image
import android_active_battle_lifecycle as qa
import android_battle_startup as startup_proof
import android_battle_focus as focus_proof
import android_nav_visible_guard as nav_visible
import android_pending_back_action as back_action
import android_safe_hud_phase_proof as safe_phase
import android_pending_offline_proof as offline_proof

POINTS = ("home","end_initial","select_a","preview_a","cancel_a","restage_a",
          "confirm_a","select_b","preview_b","home_cold","unselected_b_dest",
          "select_b_cold","restage_b","confirm_b")
# Independent measurements from actual battle-first.png, artifact 16654577823.
ANCHORS = {"select_a": (924.5,270.5), "select_b": (600.5,432),
           "preview_a": (1032.5,324.5), "preview_b": (708.5,486)}
STATES = ("baseline","after_a","after_b")


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def load_reference(path):
    ref=json.loads(path.read_text())
    qa.require(ref["schema"]==1 and ref["canvas"]==[1520,720] and ref["physical"]==[2280,1080],
               "Reference geometry mismatch")
    qa.require(set(ref["points"])==set(POINTS),"Missing touch controls")
    for name,p in ref["points"].items():
        qa.require(isinstance(p,list) and len(p)==2 and
                   all(type(v) in (float,int) and 0<v<1 for v in p),"Invalid point "+name)
    for name,anchor in ANCHORS.items():
        p=ref["points"][name]
        qa.require(math.dist((2280*p[0],1080*p[1]),anchor)<70,
                   "Reference differs from real Android map anchor: "+name)
    before,a,b=(ref[k] for k in STATES)
    def units(s): return {u["id"]:u for u in s["units"]}
    u0,u1,u2=map(units,(before,a,b))
    qa.require(all(s["version"]==1 and s["faction"]==0 and s["winner"]==-1 for s in (before,a,b)),
               "Not active human-turn states")
    qa.require(set(u0)==set(u1)==set(u2)=={"A","B","X","Y"},"Unexpected training roster")
    qa.require(all(len(s["units"])==4 and set(s)=={"version","faction","winner","units","terrain"}
                   for s in (before,a,b)), "Unexpected classic training state shape")
    qa.require(before["terrain"]==a["terrain"]==b["terrain"], "Unexpected terrain change")
    qa.require(u0["A"]["pos"]==[1,2] and u1["A"]["pos"]==[2,2] and u1["A"]["moved"] is True
               and u0["B"]["pos"]==[1,5] and u2["B"]["pos"]==[2,5] and u2["B"]["moved"] is True,
               "Reference lacks both legal moves")
    qa.require(all(u0[k]==u1[k] for k in ("B","X","Y")) and
               all(u1[k]==u2[k] for k in ("A","X","Y")),"Unexpected extra unit action")
    def without_move(unit):
        return {k:v for k,v in unit.items() if k not in ("pos","moved")}
    qa.require(not u0["A"].get("moved",False) and not u0["B"].get("moved",False)
               and without_move(u0["A"])==without_move(u1["A"])
               and without_move(u1["B"])==without_move(u2["B"]),
               "Movement modified other unit attributes")
    return ref


def validate_listing(raw):
    names=raw.splitlines()
    qa.require(qa.AUTO in names,"Missing autosave in app file listing")
    qa.require(not any(name in names for name in (qa.MANUAL,qa.MANUAL+".bak",qa.MANUAL+".tmp")),
               "Unexpected manual save created")


def manual_absent(out,name):
    raw=qa.string("shell","run-as",qa.PKG,"ls","-1","files")
    (out/(name+"-files.txt")).write_text(raw+"\n")
    validate_listing(raw)


def unchanged(out,name,expected):
    raw=qa.snapshot(qa.AUTO)
    (out/(name+".json")).write_bytes(raw)
    qa.require(raw==expected,"Uncommitted order changed autosave: "+name)
    manual_absent(out,name)
    return sha(raw)


def validate_startup(evidence,expected_sdk='33'):
    startup_proof.validate_startup(evidence,qa.PKG,expected_sdk)


def settle_install(out,expected_sdk='33'):
    return startup_proof.settle_install(out,qa.PKG,qa.adb,qa.string,time.sleep,expected_sdk)


def run(apk,reference,out,*,cancel_with_back=False,edge=False,expected_sdk="33",safe_layout_proof=False,offline=False,home_visual_reference=None):
    qa.require(type(offline) is bool and (not offline or (edge and cancel_with_back and expected_sdk=="36")),
               "Offline pending trial requires explicit API36 edge mode")
    qa.require(not safe_layout_proof or (edge and cancel_with_back and expected_sdk=="36"),"Safe layout proof requires explicit API36 edge mode")
    qa.require(expected_sdk in ("33","36"),"Invalid expected QA SDK")
    qa.require(not edge or expected_sdk=="36","Edge trial requires exact API36 opt-in")
    action_contract=back_action.contract(len(POINTS),cancel_with_back,edge=edge)
    ref=load_reference(reference)
    home_guard=None
    home_visual=None
    if home_visual_reference is not None:
        qa.require(edge and expected_sdk=="36" and safe_layout_proof,"Safe home proof requires exact API36 safe-layout edge trial")
        import android_safe_home_visual as home_guard
        home_visual=home_guard.reference(home_visual_reference)
    out.mkdir(parents=True,exist_ok=False)
    qemu=[qa.string("shell","getprop",p) for p in ("ro.kernel.qemu","ro.boot.qemu")]
    abis=qa.string("shell","getprop","ro.product.cpu.abilist")
    sdk=qa.string("shell","getprop","ro.build.version.sdk")
    qa.require("1" in qemu and "x86_64" in abis.split(",") and sdk==expected_sdk,"Refusing non-QA emulator")
    packages=qa.string("shell","pm","list","packages",qa.PKG)
    qa.require("package:"+qa.PKG not in packages.splitlines(),"Refusing existing package")
    device=dict(qemu=qemu,abis=abis,sdk=sdk,initial_packages=packages)
    if edge:
        qa.require(sdk=="36","Edge trial requires exact API36")
        device["navigation_mode"]=qa.string("shell","settings","get","secure","navigation_mode")
        qa.require(device["navigation_mode"]=="2","Edge trial requires gestural navigation")
    (out/"device.json").write_text(json.dumps(device))
    network=offline_proof.PendingOffline(out,qa.string,qa.adb,time.sleep) if offline else None
    def net(stage):
        if network is not None: network.check(stage)
    try:
        if network is not None: network.start()
        installed=qa.string("install","--no-incremental","--no-streaming",str(apk))
        qa.require("Success" in installed.splitlines(),"Install failed")
        (out/"install.txt").write_text(installed)
        component=qa.string("shell","cmd","package","resolve-activity","--brief","-a",
                            "android.intent.action.MAIN","-c","android.intent.category.LAUNCHER",qa.PKG).splitlines()[-1]
        qa.require(component.startswith(qa.PKG+"/"),"Launcher mismatch")
        (out/"launcher.txt").write_text(component+"\n")
        if not edge:
            qa.adb("shell","settings","put","secure","immersive_mode_confirmations","confirmed")
        # Edge candidate must expose real system bars without overriding settings.
        qa.adb("logcat","-c")
        startup=settle_install(out,sdk)
        net("after-install-startup")
        def launch(stage):
            net("before-launch-"+stage)
            raw=qa.string("shell","am","start","-W","-n",component)
            (out/(stage+"-launch.txt")).write_text(raw+"\n")
            qa.require("Status: ok" in raw.splitlines(),"Launch failed")
            time.sleep(3)
            result=qa.pid()
            (out/(stage+"-pid.txt")).write_text(result+"\n")
            net("after-launch-"+stage)
            return result
        def capture_safe_phase(name,phase,pid,focus,action):
            if not safe_layout_proof or name not in safe_phase.ACTIONS:
                return
            log=qa.string("logcat","-d","--pid="+pid,"-v","brief")
            safe_phase.capture(out,name,phase,pid,focus,action,log)
        def tap(name,pid):
            net("before-tap-"+name)
            before=qa.focus(pid,out/f"focus-tap-{name}-before.json")
            if cancel_with_back:
                back_action.require_foreground(before,component)
            action=back_action.action_record(name,ref["points"][name],pid,cancel_with_back,edge=edge)
            if edge:
                observed_bars=nav_visible.check(before["windows"],action)
            (out/(name+"-before.png")).write_bytes(qa.adb("exec-out","screencap","-p"))
            with Image.open(out/(name+"-before.png")) as im:
                qa.require(im.size==(2280,1080),"Unexpected tap viewport")
            if home_guard is not None and name in home_guard.NAMES:
                home_guard.capture(out,name,home_visual,(out/(name+"-before.png")).read_bytes(),
                                   observed_bars["navigationBars"]["rect"][1],action["physical"])
            if cancel_with_back:
                dispatch_focus=qa.focus(pid,out/f"focus-tap-{name}-dispatch.json")
                back_action.require_foreground(dispatch_focus,component)
                if edge:
                    qa.require(nav_visible.check(dispatch_focus["windows"],action)==observed_bars,
                               "Visible bar geometry changed before dispatch")
            if edge and name==back_action.CANCEL:
                qa.require(qa.string("shell","settings","get","secure","navigation_mode")=="2","Navigation mode changed")
                region=back_action.edge_precheck(out,pid,dispatch_focus["windows"],qa.string("logcat","-d","--pid="+pid,"-v","brief"))
            if safe_layout_proof:
                capture_safe_phase(name,"dispatch",pid,dispatch_focus,action)
            back_action.dispatch(action,qa.adb,qa.pid)
            time.sleep(2)
            (out/(name+"-after.png")).write_bytes(qa.adb("exec-out","screencap","-p"))
            after=qa.focus(pid,out/f"focus-tap-{name}-after.json")
            if edge:
                qa.require(nav_visible.check(after["windows"],action)==observed_bars,
                           "Visible bar geometry changed after dispatch")
            if safe_layout_proof:
                capture_safe_phase(name,"after",pid,after,action)
            if cancel_with_back:
                back_action.require_foreground(after,component)
                action["captures"]=back_action.capture_receipt(out,name)
            (out/(name+"-tap.json")).write_text(json.dumps(action))
            if edge and name==back_action.CANCEL:
                proof=back_action.edge_aftercheck(out,pid,qa.string("logcat","-d","--pid="+pid,"-v","brief"))
                action["edge_dispatch"]={"region":region,**proof}
                (out/(name+"-tap.json")).write_text(json.dumps(action))
            net("after-tap-"+name)
        def frame(stage,pid,reference=None,changed=False):
            result=qa.await_frame(out,stage,pid,reference,changed)
            net("frame-"+stage)
            return result
        checkpoints={}
        def guard(name,expected):
            checkpoints[name]=unchanged(out,name,expected)
            net("checkpoint-"+name)
        original=launch("initial")
        home=frame("launch",original)
        tap("home",original)
        frame("battle-initial",original,home,True)
        tap("end_initial",original)
        baseline=qa.wait_save(qa.AUTO,ref["baseline"],out,"baseline")
        frame("battle-baseline",original)
        guard("baseline-stable",baseline)
        tap("select_a",original)
        guard("selected-a",baseline)
        tap("preview_a",original)
        frame("battle-preview-a",original)
        guard("preview-a",baseline)
        tap("cancel_a",original)
        guard("cancel-a",baseline)
        tap("restage_a",original)
        pending=frame("battle-restaged-a",original)
        guard("restaged-a",baseline)
        net("before-background")
        qa.adb("shell","input","keyevent","KEYCODE_HOME")
        time.sleep(3)
        activity=qa.string("shell","dumpsys","activity","activities")
        (out/"background-activities.txt").write_text(activity)
        back_action.background_component(activity)
        background_pid=qa.pid()
        (out/"background-pid.txt").write_text(background_pid+"\n")
        net("after-background")
        qa.require(background_pid==original and launch("resume")==original,"Resume restarted game")
        frame("battle-resumed-pending",original,pending)
        guard("resumed-a",baseline)
        # Single tap must commit the already staged move. If the preview
        # disappeared during resume, the on-device autosave cannot match.
        tap("confirm_a",original)
        a=qa.wait_save(qa.AUTO,ref["after_a"],out,"after_a")
        frame("battle-committed-a",original)
        guard("committed-a",a)
        tap("select_b",original)
        guard("selected-b",a)
        tap("preview_b",original)
        frame("battle-preview-b",original)
        guard("preview-b",a)
        net("before-force-stop")
        qa.adb("shell","am","force-stop",qa.PKG)
        stop_evidence=qa.confirm_stopped(out)
        net("after-force-stop")
        guard("stopped-pending-b",a)
        cold=launch("cold")
        qa.require(cold!=original,"Cold PID reused")
        cold_home=frame("cold-home",cold,home)
        guard("cold-home-stable",a)
        tap("home_cold",cold)
        frame("battle-cold",cold,cold_home,True)
        # This tap must NOT confirm the old pending B order.
        tap("unselected_b_dest",cold)
        guard("cold-unselected-destination",a)
        tap("select_b_cold",cold)
        guard("cold-selected-b",a)
        tap("restage_b",cold)
        frame("battle-restaged-b",cold)
        guard("cold-restaged-b",a)
        tap("confirm_b",cold)
        b=qa.wait_save(qa.AUTO,ref["after_b"],out,"after_b")
        frame("battle-committed-b",cold)
        guard("committed-b",b)
        final=qa.focus(cold,out/"focus-final.json")
        back_action.require_foreground(final,component)
        events=qa.string("logcat","-d","-b","events","-v","brief")
        (out/"events.txt").write_text(events)
        qa.require(not any(qa.PKG in l and re.search(r"am_crash|am_anr",l) for l in events.splitlines()),"Crash/ANR")
        log=qa.string("logcat","-d","-v","brief")
        (out/"final-logcat.txt").write_text(log)
        qa.require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",log),"Runtime error")
        qa.require(qa.pid()==cold,"Final pending-order process changed")
        receipt=dict(**action_contract,status="PASS",physical_phone=False,original_pid=original,cold_pid=cold,
                     focus=focus_proof.manifest(out),
                     startup_sha256=startup,
                     apk_sha256=sha(apk.read_bytes()),reference_sha256=sha(reference.read_bytes()),
                     states={k:sha(v) for k,v in zip(STATES,(baseline,a,b))},checkpoints=checkpoints,
                     manual_slot_absent=True,stop_evidence=stop_evidence)
        receipt["terminal_evidence"]=back_action.terminal_receipt(out)
        if edge: receipt["edge_callback_count"]=back_action.verify_edge_callback(log,original)
        if network is not None:
            receipt["offline_network"]=network.finish()
        (out/"pending-order-receipt.json").write_text(json.dumps(receipt,indent=2))
        print("PASS Android pending orders: cancel, same-PID confirmation, cold discard, two moves")
        if edge:
            print("PASS Android pending orders edge swipe: 13 taps, one system edge swipe and one original-PID callback")
        elif cancel_with_back:
            print("PASS Android pending orders native Back: 13 taps and one KEYCODE_BACK")
    finally:
        if not (out/"final-logcat.txt").exists():
            try:
                (out/"final-logcat.txt").write_text(qa.string("logcat","-d","-v","brief"))
            except subprocess.SubprocessError:
                pass


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("apk",type=Path); p.add_argument("reference",type=Path); p.add_argument("out",type=Path)
    mode=p.add_mutually_exclusive_group()
    mode.add_argument("--cancel-with-back",action="store_true",help="Replace only the cancellation touch with KEYCODE_BACK")
    mode.add_argument("--cancel-with-edge",action="store_true",help="One exact system edge swipe on isolated API36 emulator")
    p.add_argument("--expected-sdk",choices=("33","36"),default="33")
    p.add_argument("--safe-layout-proof",action="store_true",help="Require sampled real HUD geometry at tactical action boundaries")
    p.add_argument("--offline",action="store_true",help="Require offline proof at declared boundaries on isolated API36 emulator")
    p.add_argument("--home-visual-reference",type=Path,help="Pinned original home archive for opt-in actual visual gate")
    args=p.parse_args()
    try:
        run(args.apk,args.reference,args.out,cancel_with_back=args.cancel_with_back or args.cancel_with_edge,edge=args.cancel_with_edge,expected_sdk=args.expected_sdk,safe_layout_proof=args.safe_layout_proof,offline=args.offline,home_visual_reference=args.home_visual_reference)
    except (OSError,ValueError,RuntimeError,subprocess.SubprocessError,KeyError,TypeError) as exc:
        p.exit(1,"Pending-order trial failed: "+str(exc)+"\n")


if __name__=="__main__":
    main()
