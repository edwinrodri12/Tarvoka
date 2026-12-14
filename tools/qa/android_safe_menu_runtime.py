#!/usr/bin/env python3
"""Real sampled Android safe menu navigation, separate from canonical battle QA."""
import argparse
import base64
import hashlib
import json
import re
import time
from pathlib import Path

import android_active_battle_lifecycle as qa
import android_nav_visible_guard as nav
import android_pending_back_action as back
import android_battle_focus as focus_proof
from audit_android_safe_hud_runtime import require,contains,parse_snapshot,logical_to_physical,valid_rect
from android_safe_hud_phase_proof import NATIVE,unique_json

MENU=re.compile(r"[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_MENU (.+)",re.I)
ROUTES=(("home","story","story"),("story","back","home"),
        ("home","skirmish","skirmish"),("skirmish","factions","factions"),
        ("factions","back","skirmish"),("skirmish","back","home"),
        ("home","arsenal","arsenal"),("arsenal","back","home"),
        ("home","saves","saves"),("saves","back","home"),
        ("home","settings","settings"),("settings","back","home"),
        ("home","credits","credits"),("credits","back","home"))
TARGETS={"home":{"story","skirmish","arsenal","saves","settings","credits","continue"},
         "story":{"back"},"skirmish":{"back","factions"},"factions":{"back"},
         "arsenal":{"back"},"saves":{"back"},"settings":{"back"},"credits":{"back"}}


def sha(raw):return hashlib.sha256(raw).hexdigest()


def latest(log,pid):
    native=None;current=None
    for line in log.splitlines():
        n=NATIVE.fullmatch(line);m=MENU.fullmatch(line)
        if n or m:
            require((n or m).group(1)==pid,"Foreign PID in sampled menu log")
        if n:native=n.group(2)
        if m:
            current=unique_json(m.group(2))
            require(current["snapshot"]==native,"Menu receipt not bound to preceding native snapshot")
    require(current is not None and current["snapshot"]==native,"No current same-PID menu receipt")
    return current


def intersection(a,b):
    return [max(a[0],b[0]),max(a[1],b[1]),min(a[2],b[2]),min(a[3],b[3])]


def geometry(row,windows):
    screen=row["screen"]
    require(screen in TARGETS and set(row["controls"])==TARGETS[screen],"Wrong menu target inventory")
    surface,safe=parse_snapshot(row["snapshot"])
    bar=nav.bars(windows)["navigationBars"]["rect"]
    require(0<=surface[0]<surface[2]<=2280 and 0<=surface[1]<surface[3]<=1080 and
            0<=safe[0]<safe[2]<=2280 and 0<=safe[1]<safe[3]<=bar[1],"Menu outside measured system safe area")
    c=intersection(surface,safe)
    expected=[c[i]+(8 if i<2 else -8) if c[i]!=surface[i] else c[i] for i in range(4)]
    require(expected[0]<expected[2] and expected[1]<expected[3],"Empty safe menu bounds")
    viewport=valid_rect(row["viewport"])
    def physical(rect):return logical_to_physical(rect,viewport,surface)
    projected=physical(row["safe"]);root=physical(row["root"])
    require(contains(expected,projected) and contains(projected,expected),"Menu safe projection mismatch")
    require(contains(surface,root) and contains(root,surface),"Opaque menu root not full render surface")
    result={}
    for key,target in row["controls"].items():
        require(set(target)=={"rect","clip","scroll","disabled"} and
                type(target["scroll"]) is bool and type(target["disabled"]) is bool,"Wrong menu control schema")
        rect=valid_rect(target["rect"])
        require(rect[2]>=44 and rect[3]>=44,"Undersized menu button "+key)
        bounds=physical(rect);clip=physical(target["clip"])
        if target["scroll"]:require(contains(expected,clip),"Scroll viewport overlaps system area")
        else:require(contains(expected,bounds),"Fixed menu button overlaps system area")
        hit=intersection(intersection(bounds,clip),expected)
        result[key]={"bounds":bounds,"clip":intersection(clip,expected),"hit":hit,
                     "scroll":target["scroll"],"disabled":target["disabled"]}
    if screen=="home":
        require(type(row["scroll_y"]) is int and row["scroll_y"]>=0,"Invalid home scroll position")
        scroll=physical(row["scroll_rect"])
        require(contains(expected,scroll),"Home scroll viewport unsafe")
    return result


def center(bounds):
    return [round((bounds[0]+bounds[2])/2),round((bounds[1]+bounds[3])/2)]


def swipe(rect,down):
    require(rect[2]-rect[0]>=60 and rect[3]-rect[1]>=120,"Scroll area too small")
    x=round((rect[0]+rect[2])/2);a=round(rect[1]+.25*(rect[3]-rect[1]));b=round(rect[1]+.75*(rect[3]-rect[1]))
    return {"kind":"scroll","points":[x,a,x,b,450] if down else [x,b,x,a,450]}


def next_action(row,windows,target):
    controls=geometry(row,windows)
    c=controls[target]
    require(not c["disabled"],"Menu target disabled: "+target)
    hit=c["hit"]
    if hit[2]-hit[0]>=32 and hit[3]-hit[1]>=32:
        return {"kind":"tap","points":center(hit)}
    require(c["scroll"],"Unreachable fixed menu target")
    return swipe(c["clip"],c["bounds"][1]<c["clip"][1])


def reset_action(row,windows):
    geometry(row,windows)
    require(row["screen"]=="home" and row["scroll_y"]>0,"Unexpected home scroll reset")
    surface,_=parse_snapshot(row["snapshot"])
    return swipe(logical_to_physical(row["scroll_rect"],row["viewport"],surface),True)


def read_log(pid):
    return qa.string("logcat","-d","--pid="+pid,"-v","brief")


def await_row(pid,screen,changed=None,*,timeout=35):
    # Game process creation and am start -W are not scene readiness.
    # The initial frame gate precedes this function; transitions can also
    # be expensive (e.g. Arsenal). Wait by a bounded monotonic deadline.
    require(0<timeout<=120,"Invalid menu readiness timeout")
    deadline=time.monotonic()+timeout
    reason="No samples"
    while time.monotonic()<deadline:
        require(qa.pid()==pid,"Menu PID changed during readiness")
        raw=read_log(pid)
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",raw),"Runtime error during menu readiness")
        try:
            row=latest(raw,pid)
            if row["screen"]==screen and (changed is None or row!=changed):
                return raw,row
            reason="Observed screen "+str(row["screen"])+"; expected changed "+screen
        except (ValueError,KeyError) as exc:reason=str(exc)
        time.sleep(.5)
    raise ValueError("Timed out waiting for actual menu geometry: "+screen+"; "+reason)


def await_stable(pid,component,screen,changed=None,*,timeout=45):
    """Two equal valid full-root samples; no input on transient layout."""
    require(0<timeout<=120,"Invalid stable menu timeout")
    deadline=time.monotonic()+timeout
    previous=None;reason="No samples"
    while time.monotonic()<deadline:
        require(qa.pid()==pid,"Menu PID changed during stability wait")
        raw=read_log(pid)
        require(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",raw),"Runtime error during menu stability wait")
        focus=qa.focus(pid)
        back.require_foreground(focus,component)
        try:
            row=latest(raw,pid)
            require(row["screen"]==screen and (changed is None or row!=changed),"Waiting for new "+screen+" geometry")
            geometry(row,focus["windows"])
            key=(row,nav.bars(focus["windows"]))
            if previous==key:
                return raw,row,focus
            previous=key
            reason="One valid sample; waiting for identical second sample"
        except (ValueError,KeyError) as exc:
            previous=None
            reason=str(exc)
        time.sleep(.5)
    raise ValueError("Timed out waiting for stable menu geometry: "+screen+"; "+reason)


def slots():
    listing=qa.string("shell","run-as",qa.PKG,"ls","-1","files").splitlines()
    names=[base+suffix for base in (qa.AUTO,qa.MANUAL,"tarvoka_display_preferences_v1.cfg") for suffix in ("",".bak",".tmp")]
    out={}
    for name in names:
        if name in listing:
            raw=qa.adb("exec-out","run-as",qa.PKG,"cat","files/"+name)
            require(len(raw)<=262144,"Unexpected menu save size")
            out[name]={"sha256":sha(raw),"bytes":base64.b64encode(raw).decode("ascii")}
    return out


def validate_slots(record):
    allowed={base+s for base in (qa.AUTO,qa.MANUAL,"tarvoka_display_preferences_v1.cfg") for s in ("",".bak",".tmp")}
    require(isinstance(record,dict) and set(record)<=allowed,"Unexpected menu slot names")
    for row in record.values():
        require(set(row)=={"sha256","bytes"} and sha(base64.b64decode(row["bytes"],validate=True))==row["sha256"],"Menu save evidence mismatch")


def focus_at(pid,component,path):
    f=qa.focus(pid,path)
    back.require_foreground(f,component)
    return f


def dispatch(action,windows):
    p=action["points"]
    coords=[p] if action["kind"]=="tap" else [p[:2],p[2:4]]
    for point in coords:nav.check(windows,{"physical":point})
    qa.adb("shell","input","tap" if action["kind"]=="tap" else "swipe",*map(str,p))


def record_action(folder,pid,component,screen,target,destination,reset=False):
    folder.mkdir()
    raw,row,before=await_stable(pid,component,screen)
    focus_proof.save(folder/"before-focus.json",before,pid,qa.PKG)
    action=reset_action(row,before["windows"]) if reset else next_action(row,before["windows"],target)
    expected=destination if action["kind"]=="tap" else screen
    (folder/"before.log").write_text(raw+"\n")
    (folder/"before.png").write_bytes(qa.adb("exec-out","screencap","-p"))
    (folder/"action.json").write_text(json.dumps({"screen":screen,"target":target,"destination":expected,**action}))
    # Screenshot capture is not the last authority check. Require the
    # current allocated rectangle and foreground immediately before input.
    dispatch_log,dispatch_row=await_row(pid,screen)
    dispatch_focus=focus_at(pid,component,folder/"dispatch-focus.json")
    (folder/"dispatch.log").write_text(dispatch_log+"\n")
    require(dispatch_row==row,"Menu layout changed before input dispatch")
    require(nav.bars(dispatch_focus["windows"])==nav.bars(before["windows"]),"Menu bars changed before input dispatch")
    require(action==(reset_action(dispatch_row,dispatch_focus["windows"]) if reset else next_action(dispatch_row,dispatch_focus["windows"],target)),"Menu target changed before dispatch")
    require(qa.pid()==pid,"Menu process changed before dispatch")
    dispatch(action,dispatch_focus["windows"])
    time.sleep(1.4)
    raw_after,after_row,after=await_stable(pid,component,expected,row)
    focus_proof.save(folder/"after-focus.json",after,pid,qa.PKG)
    (folder/"after.log").write_text(raw_after+"\n")
    (folder/"after.png").write_bytes(qa.adb("exec-out","screencap","-p"))
    return action["kind"],after_row


def run_routes(root,pid,component):
    folder=root/"safe-menu";folder.mkdir()
    # First geometry must be from the same focused, rendered home
    # process, not an empty log immediately after am start returns.
    raw,row,f=await_stable(pid,component,"home",timeout=120)
    focus_proof.save(folder/"ready-focus.json",f,pid,qa.PKG)
    (folder/"ready.log").write_text(raw+"\n")
    (folder/"slots-before.json").write_text(json.dumps(slots()))
    index=0
    for screen,target,destination in ROUTES:
        for _ in range(5):
            kind,_=record_action(folder/f"{index:02d}",pid,component,screen,target,destination)
            index+=1
            if kind=="tap":break
        else:raise ValueError("Menu target remained clipped: "+target)
    for _ in range(6):
        _,row,_=await_stable(pid,component,"home")
        if row["scroll_y"]==0:break
        record_action(folder/f"{index:02d}",pid,component,"home","reset","home",True);index+=1
    else:raise ValueError("Could not restore home scroll")
    (folder/"slots-after.json").write_text(json.dumps(slots()))
    require(unique_json((folder/"slots-before.json").read_bytes())==unique_json((folder/"slots-after.json").read_bytes()),
            "Menu navigation modified a save or display preference")
    (folder/"routes.json").write_text(json.dumps({"actions":index,"route_taps":len(ROUTES),"pid":pid}))
    print("PASS actual menu navigation through eight opaque screens; same process and unchanged slots")


def capture_entry(root,name,pid,focus,action):
    folder=root/"safe-menu"
    log,row=await_row(pid,"home")
    c=geometry(row,focus["windows"])["continue"]
    x,y=action["physical"]
    require(not c["disabled"] and contains(c["hit"],[x,y,x,y]),"Reference Continue tap outside actual safe button")
    (folder/f"{name}-entry.log").write_text(log+"\n")


def audit(root):
    from PIL import Image,ImageChops
    folder=root/"safe-menu";receipt=unique_json((root/"pending-order-receipt.json").read_bytes())
    require(receipt["schema"]==7 and receipt["status"]=="PASS" and receipt["physical_phone"] is False,
            "Canonical pending runtime not approved")
    manifest=unique_json((folder/"routes.json").read_bytes())
    pid=receipt["original_pid"];component=(root/"launcher.txt").read_text().strip()
    require(pid!=receipt["cold_pid"],"Menu original and cold PID must differ")
    require(manifest["pid"]==pid and manifest["route_taps"]==len(ROUTES) and
            type(manifest["actions"]) is int and 14<=manifest["actions"]<=76,"Wrong menu route manifest")
    expected={f"{i:02d}" for i in range(manifest["actions"])}|{"slots-before.json","slots-after.json","routes.json","home-entry.log","home_cold-entry.log","ready-focus.json","ready.log"}
    require({p.name for p in folder.iterdir()}==expected,"Unexpected menu evidence inventory")
    sb=unique_json((folder/"slots-before.json").read_bytes());sa=unique_json((folder/"slots-after.json").read_bytes())
    validate_slots(sb);validate_slots(sa);require(sb==sa,"Menu slot bytes changed")
    ready_focus=unique_json((folder/"ready-focus.json").read_bytes())
    focus_proof.validate(ready_focus,pid,qa.PKG);back.require_foreground(ready_focus,component)
    ready_log=(folder/"ready.log").read_text()
    ready_row=latest(ready_log,pid)
    require(ready_row["screen"]=="home","Initial readiness not home")
    geometry(ready_row,ready_focus["windows"])
    def hist(log):return [l for l in log.splitlines() if NATIVE.fullmatch(l) or MENU.fullmatch(l)]
    terminal={}
    for line in hist((root/"final-logcat.txt").read_text()):
        match=NATIVE.fullmatch(line) or MENU.fullmatch(line)
        terminal.setdefault(match.group(1),[]).append(line)
    require(set(terminal)=={pid,receipt["cold_pid"]},"Unexpected terminal menu geometry PID")
    def prefix(log,pid):
        seq=hist(log)
        require(seq and seq==terminal[pid][:len(seq)],"Menu log not a prefix of terminal same-PID history")
        return seq
    route=0;scroll_count=0;reset_count=0;previous=prefix(ready_log,pid);minimum=1080
    for i in range(manifest["actions"]):
        d=folder/f"{i:02d}"
        require({p.name for p in d.iterdir()}=={"before-focus.json","dispatch-focus.json","after-focus.json","before.log","dispatch.log","after.log","before.png","after.png","action.json"},"Wrong menu action evidence")
        f1=unique_json((d/"before-focus.json").read_bytes())
        fd=unique_json((d/"dispatch-focus.json").read_bytes())
        f2=unique_json((d/"after-focus.json").read_bytes())
        for f in (f1,fd,f2):focus_proof.validate(f,pid,qa.PKG);back.require_foreground(f,component)
        require(nav.bars(f1["windows"])==nav.bars(fd["windows"])==nav.bars(f2["windows"]),"Menu bar geometry changed across action")
        before=(d/"before.log").read_text();sent=(d/"dispatch.log").read_text();after=(d/"after.log").read_text()
        row=latest(before,pid);dispatched=latest(sent,pid);end=latest(after,pid)
        require(row==dispatched,"Menu layout changed before input dispatch")
        h1,hd,h2=prefix(before,pid),prefix(sent,pid),prefix(after,pid)
        require(hd[:len(h1)]==h1 and h2[:len(hd)]==hd and h1[:len(previous)]==previous,"Nonmonotonic menu log history")
        previous=h2
        require(row!=end,"Menu action did not change geometry/route")
        if route<len(ROUTES):
            screen,target,destination=ROUTES[route]
            require(row["screen"]==screen,"Wrong actual menu route origin")
            action=next_action(row,f1["windows"],target)
            if action["kind"]=="tap":route+=1;scroll_count=0
            else:scroll_count+=1;require(scroll_count<=4,"Too many scroll attempts")
        else:
            screen=destination="home";target="reset";action=reset_action(row,f1["windows"]);reset_count+=1
            require(reset_count<=6,"Too many home resets")
        want=destination if action["kind"]=="tap" else screen
        require(end["screen"]==want,"Wrong actual menu route destination")
        actual=unique_json((d/"action.json").read_bytes())
        require(actual=={"screen":screen,"target":target,"destination":want,**action},"Menu action differs from measured geometry")
        require(action==(reset_action(dispatched,fd["windows"]) if target=="reset" else next_action(dispatched,fd["windows"],target)),"Menu action differs from dispatch geometry")
        geometry(end,f2["windows"])
        p=action["points"]
        for point in ([p] if action["kind"]=="tap" else [p[:2],p[2:4]]):
            for f in (f1,fd,f2):
                bar=nav.check(f["windows"],{"physical":point})["navigationBars"]["rect"]
                minimum=min(minimum,bar[1]-point[1])
        with Image.open(d/"before.png") as a,Image.open(d/"after.png") as b:
            require(a.size==b.size==(2280,1080) and a.format==b.format=="PNG","Invalid menu raster")
            top=nav.bars(f1["windows"])["navigationBars"]["rect"][1]
            require(ImageChops.difference(a.convert("RGB").crop((0,0,2280,top)),b.convert("RGB").crop((0,0,2280,top))).getbbox() is not None,"No decoded menu visual change")
    require(route==len(ROUTES) and end["screen"]=="home" and end["scroll_y"]==0,"Incomplete menu route/reset")
    for name,pid in (("home",receipt["original_pid"]),("home_cold",receipt["cold_pid"])):
        entry=(folder/f"{name}-entry.log").read_text()
        prefix(entry,pid)
        row=latest(entry,pid)
        focus=unique_json((root/f"focus-tap-{name}-dispatch.json").read_bytes())
        action=unique_json((root/f"{name}-tap.json").read_bytes())
        require(row["screen"]=="home" and focus["pid"]==action["pid"]==pid,"Wrong menu entry identity")
        c=geometry(row,focus["windows"])["continue"]
        x,y=action["physical"]
        require(not c["disabled"] and contains(c["hit"],[x,y,x,y]),"Actual Continue tap outside safe button")
    return {"status":"PASS","scope":"sampled actual eight-menu route on disposable emulator","route_taps":route,
            "scroll_actions":manifest["actions"]-route,"home_entries":2,"unchanged_slots":True,
            "verified_focus_phases":3*manifest["actions"],"terminal_log_prefixes_verified":True,
            "minimum_action_margin_px":minimum,"continuous_ui_certified":False,"native_dialogs_certified":False,
            "physical_arm64_certified":False,"production_approved":False}

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("--root",type=Path,required=True)
    print(json.dumps(audit(p.parse_args().root),indent=2))
