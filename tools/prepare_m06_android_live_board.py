"""Reuse the exact M03 Android input harness for the M06 receipt protocol.

The generated files are disposable QA resources, not production app code.
No test calls the order or animation methods directly.
"""
import argparse
import re
import subprocess
import tempfile
from pathlib import Path

def substitute(text, old, new):
    if text.count(old)!=1:
        raise ValueError("expected one exact template anchor: "+old)
    return text.replace(old,new)

def revision(source):
    matches=re.findall(r'const REVISION: String = "([0-9]+\.[0-9]+\.[0-9]+)"',source)
    if len(matches)!=1:
        raise ValueError("expected exactly one canonical M06 revision")
    return matches[0]

def prepare(out, receipt):
    rev=revision(Path("scripts/ui/M06SubmarineV1.gd").read_text())
    gd=Path("tests/android_m03_live_board/runner.gd").read_text()
    gd=substitute(gd,'const Bridge=preload("res://scripts/ui/M03BattleReceiptsV1.gd")','const Bridge=preload("res://scripts/ui/M06BattleActionsV1.gd")')
    gd=substitute(gd,'return scene().get_node_or_null(Bridge.DRIVER)','return scene().get_node_or_null("M06_AccionesBatalla")')
    gd=substitute(gd,'func snapshot()->Dictionary:', '''func channel_count(driver:Node,channel:String)->int:
    if driver==null:
        return -1
    var kind:String={"_moves":"move","_attacks":"attack","_wrecks":"sink"}[channel]
    var count:int=0
    for entry in driver.get("_effects"):
        if entry["kind"]==kind:
            count+=1
    return count

func snapshot()->Dictionary:''')
    for channel in ("_moves","_attacks","_wrecks"):
        gd=substitute(gd,'d.get("'+channel+'").size() if d!=null else -1','channel_count(d,"'+channel+'")')
    gd=substitute(gd,'d!=null and d.get(kind).is_empty()','d!=null and channel_count(d,kind)==0')
    gd=substitute(gd,'ship.get_node("Estela")','ship.get_node("WaterFX/Wake")')
    gd=substitute(gd,'const EXPECTED_REVISION:="CANONICAL_REVISION"','const EXPECTED_REVISION:="'+rev+'"')
    gd=substitute(gd,'var cancel_count:int=0','var cancel_count:int=0\nvar commits:int=0')
    gd=substitute(gd,'    board.set("require_order_confirmation",true)','    board.set("require_order_confirmation",true)\n    board.connect("tactical_action_committed",func(_event:Dictionary):commits+=1)')
    gd=substitute(gd,'"baseline":board.get("state")==baseline','"commits":commits,"baseline":board.get("state")==baseline')
    gd=substitute(gd,'        var row:Dictionary=touches.back()["after"]','        var row:Dictionary=touches.back()["after"]\n        check(int(row["commits"])==(0 if i<4 else (1 if i<6 else 2)),"exact number of committed orders")')
    if gd.count('"corvette"')!=3:
        raise ValueError("fixture role count changed")
    gd=gd.replace('"corvette"','"submarine"').replace("M03","M06").replace("m03","m06")
    if 'Bridge.DRIVER' in gd or 'get_node("Estela")' in gd or "CANONICAL_REVISION" in gd:
        raise ValueError("unconverted runner anchor")
    for method in ('tap_battle_cell','_confirm_3d_order','_cancel_3d_order','advance','_process'):
        if re.search(r'\.'+re.escape(method)+r'\s*\(',gd) or re.search(r'\.call\("'+re.escape(method)+r'"',gd):
            raise ValueError("direct test action forbidden: "+method)
    scene=Path("tests/android_m03_live_board/runner.tscn").read_text().replace("M03","M06").replace("m03","m06")
    scene=substitute(scene,"res://tests/android_m06_live_board/runner.gd","res://qa_android_m06_live_board/runner.gd")
    shell=Path("tools/qa/m03_android_live_board.sh").read_text().replace("M03","M06").replace("m03","m06")
    shell=substitute(shell,"python3 -B tools/verify_m06_android_live_board.py",'PYTHONPATH=tools python3 -B qa_android_m06_live_board/verify.py')
    verify=Path("tools/verify_m03_android_live_board.py").read_text()
    verify=substitute(verify,'r"[0-9]+\.[0-9]+"','r"[0-9]+\.[0-9]+\.[0-9]+"')
    verify=substitute(verify,'        state=row["after"]','        state=row["after"]\n        need(state["commits"]==(0 if i<4 else (1 if i<6 else 2)),"exact native order count")')
    verify=substitute(verify,'final["combat"] is True','final["commits"]==2 and final["combat"] is True')
    verify=verify.replace('revision="1.39"','revision="'+rev+'"').replace('default="1.39"','default="'+rev+'"').replace("M03","M06")
    # The unchanged cross-proof PNG decoder is intentionally shared.
    compile(verify,"verify.py","exec")
    out.mkdir(parents=True,exist_ok=True)
    for path,contents in (("runner.gd",gd),("runner.tscn",scene),("host.sh",shell),("verify.py",verify)):
        (out/path).write_text(contents)
    subprocess.run(["bash","-n",str(out/"host.sh")],check=True)
    receipt.parent.mkdir(parents=True,exist_ok=True)
    receipt.write_text(rev+"\n")
    return rev

def self_test():
    with tempfile.TemporaryDirectory() as tmp:
        p=Path(tmp)
        rev=prepare(p/"generated",p/"revision.txt")
        assert rev==(p/"revision.txt").read_text().strip()
        assert 'M06_AccionesBatalla' in (p/"generated/runner.gd").read_text()
        assert 'com.edwinrodri12.tarvoka.m06liveboardqa' in (p/"generated/host.sh").read_text()
        assert 'exact native order count' in (p/"generated/verify.py").read_text()
    for bad in ("", 'const REVISION: String = "1.5.8"\nconst REVISION: String = "1.5.9"'):
        try:
            revision(bad)
        except ValueError:
            pass
        else:
            raise AssertionError("invalid revision accepted")
    try:
        substitute("ab ab","ab","c")
    except ValueError:
        pass
    else:
        raise AssertionError("ambiguous template anchor accepted")
    print("PASS exact M06 Android harness staging")

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out",type=Path,nargs="?")
    parser.add_argument("receipt",type=Path,nargs="?")
    parser.add_argument("--self-test",action="store_true")
    args=parser.parse_args()
    if args.self_test:
        self_test()
    else:
        if args.out is None or args.receipt is None:
            parser.error("out and receipt required")
        print("Prepared exact authored M06 revision",prepare(args.out,args.receipt))
