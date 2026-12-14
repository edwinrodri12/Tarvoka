#!/usr/bin/env python3
"""Audit real native surface snapshot and Godot allocated HUD rectangles."""
import argparse
import json
import math
import re
from pathlib import Path


def require(ok,msg):
    if not ok: raise ValueError(msg)


def valid_rect(value):
    require(isinstance(value,list) and len(value)==4 and
            all(type(x) in (float,int) and math.isfinite(x) for x in value) and
            value[2]>0 and value[3]>0,"Invalid logical rectangle")
    return value


def bounds(rect):
    return [rect[0],rect[1],rect[0]+rect[2],rect[1]+rect[3]]


def contains(outer,inner,tol=.05):
    return all((outer[i]-tol<=inner[i] if i<2 else inner[i]<=outer[i]+tol) for i in range(4))


def parse_snapshot(raw):
    require(isinstance(raw,str) and re.fullmatch(r"1(?:,-?\d+){8}",raw),"Invalid native snapshot")
    a=list(map(int,raw.split(",")[1:]))
    require(all(abs(x)<=100000 for x in a),"Out of range native snapshot")
    surface,safe=a[:4],a[4:]
    require(all(v[2]>v[0] and v[3]>v[1] for v in (surface,safe)),"Invalid physical rectangle")
    return surface,safe


def logical_to_physical(rect,viewport,surface):
    x,y,w,h=valid_rect(viewport)
    l,t,r,b=surface
    bnd=bounds(valid_rect(rect))
    return [(l+(bnd[i]-x)*(r-l)/w if i%2==0 else t+(bnd[i]-y)*(b-t)/h) for i in range(4)]


def audit(root,bar_report):
    receipt=json.loads((root/"pending-order-receipt.json").read_text())
    require(receipt["status"]=="PASS" and receipt["schema"]==7,"Canonical runtime not approved")
    pids={receipt["original_pid"],receipt["cold_pid"]}
    logs=(root/"final-logcat.txt").read_text().splitlines()
    platform={}
    gd={}
    for line in logs:
        m=re.fullmatch(r"I/TARVOKA_SAFE_INSETS\s*\(\s*(\d+)\): (1(?:,-?\d+){8})",line)
        if m:platform.setdefault(m.group(1),set()).add(m.group(2))
        m=re.fullmatch(r"[VDIWEAF]/godot\s*\(\s*(\d+)\): TARVOKA_SAFE_HUD (.+)",line,re.I)
        if m:gd.setdefault(m.group(1),[]).append(json.loads(m.group(2)))
    require(set(gd)==pids and pids<=set(platform),"Missing exact original/cold native or Godot layout receipt")
    nav_top=bar_report["actions"]["end_initial"]["dispatch"]["bars"]["navigationBars"]["rect"][1]
    end_action=json.loads((root/"end_initial-tap.json").read_text())["physical"]
    min_margin=math.inf
    rows=[]
    for pid in sorted(pids):
        for row in gd[pid]:
            require(row["snapshot"] in platform[pid],"Godot layout not bound to native same-PID snapshot")
            surface,safe=parse_snapshot(row["snapshot"])
            require(safe[3]<=nav_top+.05 and safe[0]>=0 and safe[2]<=2280,"Native safe area overlaps sampled navigation bar")
            viewport=valid_rect(row["viewport"])
            clipped=[max(surface[0],safe[0]),max(surface[1],safe[1]),min(surface[2],safe[2]),min(surface[3],safe[3])]
            expected=[clipped[i]+(8 if i<2 else -8) if clipped[i]!=surface[i] else clipped[i] for i in range(4)]
            require(contains(expected,logical_to_physical(row["safe"],viewport,surface)) and
                    contains(logical_to_physical(row["safe"],viewport,surface),expected),"Projected safe area mismatch")
            hud=logical_to_physical(row["hud"],viewport,surface)
            require(contains(expected,hud),"HUD root outside safe bounds")
            controls=row["controls"]
            require({"end_turn_button","menu_button","objective_button"}<=set(controls),"Core control bounds absent")
            physical={}
            for name,rect in controls.items():
                require(valid_rect(rect)[2]>=44 and rect[3]>=44,"Touch target below 44 logical px")
                mapped=logical_to_physical(rect,viewport,surface)
                require(contains(expected,mapped),"Control overlaps safe area: "+name)
                physical[name]=mapped
                min_margin=min(min_margin,nav_top-mapped[3])
            rows.append({"pid":pid,"native_snapshot":row["snapshot"],"surface":surface,"safe":safe,"hud":hud,"controls":physical})
    original=[r for r in rows if r["pid"]==receipt["original_pid"]]
    require(any(contains(r["controls"]["end_turn_button"],[*end_action,*end_action]) for r in original),
            "Original end-turn touch outside measured actual button")
    return {"status":"PASS","scope":"actual sampled shared tactical HUD bounds on API36 emulator",
            "native_layout_receipts":len(rows),"pids":sorted(pids),"minimum_control_distance_to_navigation_px":min_margin,
            "controls":rows,"all_menus_certified":False,"physical_arm64_certified":False,"production_approved":False}


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--root",type=Path,required=True)
    p.add_argument("--bars",type=Path,required=True)
    a=p.parse_args()
    print(json.dumps(audit(a.root,json.loads(a.bars.read_text())),indent=2))
