#!/usr/bin/env python3
"""Strict reference-normalized DEX delta for the tested AndroidX Back bridge.

Reuse the existing bounded DEX035 parser. Compare all existing declarations,
instruction sequences and exception handlers; compare the launcher/callback
to both stock and emulator-tested exact code. Does not certify annotations,
static values, debug metadata, JNI, predictive gesture or physical runtime.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import struct
import zipfile
from audit_android_dex_delta import parse, need

APP=b"Lcom/godot/game/GodotApp;"
CALLBACK=b"Lcom/godot/game/GodotApp$1;"
CREATE=(APP,b"onCreate",(b"V",(b"Landroid/os/Bundle;",)))
ACCESS=(APP,b"access$001",(b"V",(APP,)))
CTOR=(CALLBACK,b"<init>",(b"V",(APP,b"Z")))
HANDLE=(CALLBACK,b"handleOnBackPressed",(b"V",()))
FIELD=(CALLBACK,b"this$0",APP)
ADDED_METHODS={ACCESS,CTOR,HANDLE}
DECL={"classes":{CALLBACK},"field_defs":{FIELD},"method_defs":ADDED_METHODS,"code":ADDED_METHODS}
IDS=("strings","types","protos","fields","methods")
X86_OLD_MARKER=b'~~~{"Lcom/godot/game/GodotApp;":"919f55fb"}'
X86_NEW_MARKER=b'~~~{"Lcom/godot/game/GodotApp$1;":"fb3b68e4","Lcom/godot/game/GodotApp;":"f4e11e34"}'
X86_ONLY_STRINGS={b"arg0",b"x0",X86_NEW_MARKER}
OLD_X86="0d740a1e47688f71c273ff2403644180a893a341aa4069ab8456350df07c8d70"
NEW_X86="d8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de"
OLD_ARM="4ac73d924bdd8288aff5a05fc76c3cb8e6a54a76b30262149a8ed9f7a8944a8e"

def digest(data):return hashlib.sha256(data).hexdigest()

def load(path,pin,arm):
    need(re.fullmatch(r"[a-f0-9]{64}",pin) is not None,"Invalid immutable package pin")
    data=path.read_bytes()
    need(digest(data)==pin,"Wrong pinned package: "+path.name)
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and z.testzip() is None,"Invalid package")
        actual=sorted(n for n in names if n.endswith(".dex"))
        expected=["base/dex/classes.dex"] if arm else ["classes.dex","classes2.dex","classes3.dex"]
        need(actual==expected,"Unexpected DEX inventory: "+repr(actual))
        return {n:z.read(n) for n in actual}

def delta(old,new,allowed_added,allowed_changed,label):
    removed=set(old)-set(new);added=set(new)-set(old)
    changed={k for k in set(old)&set(new) if isinstance(old,dict) and old[k]!=new[k]}
    need(not removed and added==allowed_added and changed==allowed_changed,
         "Unexpected "+label+" delta "+repr({"removed":list(removed)[:4],"added":list(added)[:4],"changed":list(changed)[:4]}))
    return {"before":len(old),"after":len(new),"removed":0,"added":len(added),"changed_common":len(changed)}

def owner(k):
    return k if isinstance(k,bytes) else k[0]

def launcher_subset(rows):
    return {k:{n:v for n,v in rows[k].items() if owner(n) in (APP,CALLBACK)}
            for k in DECL}

def create_flow(code):
    """Validate the exact straight-line registration and API33 branch.

    D8 reuses the dead Bundle parameter register in the release build.
    Track value roles through the observed 26 code units; no general
    register renaming, opcode substitution, or branch tolerance.
    """
    reg,ins,outs,rows,catches=code
    need(reg in (4,5) and ins==2 and outs==3 and not catches and len(rows)==12,
         "Unexpected onCreate layout")
    a,b=reg-2,reg-1
    sdk,limit,dispatcher,callback,enabled=(0,1,0,1,2) if reg==5 else (3,0,3,0,1)
    activity=b"Lorg/godotengine/godot/GodotActivity;"
    splash=(b"Landroidx/core/splashscreen/SplashScreen;",b"installSplashScreen",(b"Landroidx/core/splashscreen/SplashScreen;",(b"Landroid/app/Activity;",)))
    super_create=(activity,b"onCreate",(b"V",(b"Landroid/os/Bundle;",)))
    get=(APP,b"getOnBackPressedDispatcher",(b"Landroidx/activity/OnBackPressedDispatcher;",()))
    add=(b"Landroidx/activity/OnBackPressedDispatcher;",b"addCallback",(b"V",(b"Landroidx/lifecycle/LifecycleOwner;",b"Landroidx/activity/OnBackPressedCallback;")))
    expected=(
        (0x1071,("methods",splash),a),
        (0x206f,("methods",super_create),a|(b<<4)),
        (0x60|(sdk<<8),("fields",(b"Landroid/os/Build$VERSION;",b"SDK_INT",b"I"))),
        (0x13|(limit<<8),33),
        (0x34|(sdk<<8)|(limit<<12),15),
        (0x106e,("methods",get),a),
        (0x0c|(dispatcher<<8),),
        (0x22|(callback<<8),("types",CALLBACK)),
        (0x1012|(enabled<<8),),
        (0x3070,("methods",CTOR),callback|(a<<4)|(enabled<<8)),
        (0x306e,("methods",add),dispatcher|(a<<4)|(callback<<8)),
        (0x000e,),
    )
    need(rows==expected,"Unexpected onCreate control flow, registers, references or constants")
    return ("super-create","SDK_INT>=33","lifecycle-bound enabled callback","return")

def launcher_matches(a,b,modern):
    x,y=launcher_subset(a),launcher_subset(b)
    if modern:
        x["code"][CREATE]=create_flow(x["code"][CREATE])
        y["code"][CREATE]=create_flow(y["code"][CREATE])
    return x==y


def compare(old_arm,new_arm,old_x86,new_x86):
    need(set(old_arm)==set(new_arm)==set(old_x86)==set(new_x86)==set(IDS)|set(DECL),"Unexpected parser schema")
    need(launcher_matches(old_arm,old_x86,False),"Stock launcher differs from x86 control")
    need(launcher_matches(new_arm,new_x86,True),"ARM64 launcher/callback differs from tested x86 code")
    report={}
    # The x86 compiler used a separate application DEX. New symbolic IDs
    # already present in the release DEX are not additions.
    for k in IDS:
        removed=set(old_x86[k])-set(new_x86[k])
        added=set(new_x86[k])-set(old_x86[k])
        need(removed==({X86_OLD_MARKER} if k=="strings" else set()),"Unexpected removed x86 ID: "+k)
        if k=="strings":
            need(X86_ONLY_STRINGS<=added and not (X86_ONLY_STRINGS&set(new_arm[k])),
                 "Unexpected compiler/debug string inventory")
            added-=X86_ONLY_STRINGS
        additions=added-set(old_arm[k])
        report[k]=delta(old_arm[k],new_arm[k],additions,set(),"ARM64 "+k)
    for k,added in DECL.items():
        changed={CREATE} if k=="code" else set()
        delta(old_x86[k],new_x86[k],added,changed,"x86 "+k)
        report[k]=delta(old_arm[k],new_arm[k],added,changed,"ARM64 "+k)
    # Explicit identity checks in addition to exact equivalence.
    need(new_arm["classes"][CALLBACK][:3]==(0,b"Landroidx/activity/OnBackPressedCallback;",()),"Unexpected callback superclass or flags")
    need(new_arm["field_defs"][FIELD]==4112,"Unexpected captured activity field")
    need(new_arm["method_defs"][HANDLE]==1 and new_arm["method_defs"][ACCESS]==4104,"Unexpected callback method flags")
    return {"scope":"DEX035_reference_normalized_declarations_code_and_catches",
            "inventory":report,"unchanged_existing_code_items":len(old_arm["code"])-1,
            "exact_x86_only_debug_strings":3,"exact_replaced_x86_compiler_marker":True,
            "callback_code_exact_x86_reference":True,"onCreate_control_flow_exact_reference":True,
            "onCreate_register_allocation":{"arm64":new_arm["code"][CREATE][0],"x86":new_x86["code"][CREATE][0]},
            "expected_changed_method":"GodotApp.onCreate","new_methods":["GodotApp.access$001","GodotApp$1.<init>","GodotApp$1.handleOnBackPressed"],
            "runtime_certified":False,"production_approved":False,
            "limits":["Annotations, encoded static values and debug metadata not compared.",
                      "No claim of full DEX verifier, physical execution or predictive gesture behavior."]}

def inspect(old_arm,new_arm,new_pin,old_x86,new_x86):
    a=load(old_arm,OLD_ARM,True);b=load(new_arm,new_pin,True)
    c=load(old_x86,OLD_X86,False);d=load(new_x86,NEW_X86,False)
    need(all(c[k]==d[k] for k in ("classes.dex","classes2.dex")),"Unrelated x86 DEX changed")
    r=compare(parse(a["base/dex/classes.dex"]),parse(b["base/dex/classes.dex"]),
              parse(c["classes3.dex"]),parse(d["classes3.dex"]))
    r["package_sha256"]={"stock_arm":OLD_ARM,"bridge_arm":new_pin,"stock_x86":OLD_X86,"bridge_x86":NEW_X86}
    r["dex_sha256"]={"stock_arm":digest(a["base/dex/classes.dex"]),"bridge_arm":digest(b["base/dex/classes.dex"]),
                    "stock_x86":{k:digest(v) for k,v in c.items()},"bridge_x86":{k:digest(v) for k,v in d.items()}}
    return r

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("old-arm","new-arm","old-x86","new-x86","out"):
        p.add_argument("--"+n,type=Path,required=True)
    p.add_argument("--new-arm-sha256",required=True)
    a=p.parse_args()
    try:
        r=inspect(a.old_arm,a.new_arm,a.new_arm_sha256,a.old_x86,a.new_x86)
        with a.out.open("x",encoding="utf-8") as f:json.dump(r,f,indent=2);f.write("\n")
        print("PASS exact callback code and validated onCreate flow match tested x86; unrelated DEX code unchanged")
    except (OSError,ValueError,IndexError,KeyError,struct.error,zipfile.BadZipFile) as e:p.exit(1,"Back DEX delta blocked: "+str(e)+"\n")
if __name__=="__main__":main()
