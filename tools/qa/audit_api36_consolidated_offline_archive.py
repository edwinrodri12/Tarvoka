#!/usr/bin/env python3
"""Read-only independent replay of paired connected/offline actual game APKs."""
import argparse
import copy
import json
import re
import shutil
import subprocess
import tempfile
from pathlib import Path

import audit_api36_consolidated_safe_archive as connected
import android_pending_offline_proof as network
from android_battle_network import validate as validate_network
import android_safe_hud_phase_proof as phases
from audit_android_safe_hud_runtime import audit as audit_hud
from audit_android_pending_order import audit as audit_game
import android_nav_visible_guard as nav

OFFLINE_COMMIT="e58a7dcfffaea7fead4602fff287450ae94301b8"
OFFLINE_PIN=(16798626976,"954aaa16a68e42f52f000140943fad8f4f304abbc9aece0c5252bd2e43815a51")
require=connected.require
sha=connected.sha
obj=connected.obj
read=connected.read


def exact_harness(build,run,checkout):
    for name in ("source_commit.txt","main-source.sha256","apk.sha256",
                 "pending-reference.sha256","pending-reference.json"):
        require((build/name).read_bytes()==(run/name).read_bytes(),"Offline source receipt mismatch: "+name)
    require(read(run/"source_commit.txt")==connected.COMMIT and
            read(run/"harness_commit.txt")==OFFLINE_COMMIT,"Wrong offline source/harness commit")
    expected=connected.HARNESS|{"tools/qa/android_pending_offline_proof.py"}
    seen=set()
    for line in read(run/"harness.sha256").splitlines():
        m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
        require(m is not None,"Malformed offline harness digest")
        value,path=m.groups()
        require(path in expected and path not in seen,"Unexpected harness path")
        raw=subprocess.check_output(["git","show",OFFLINE_COMMIT+":"+path],cwd=checkout)
        require(sha(raw)==value,"Offline harness source mismatch: "+path)
        # Only the opt-in trial and the copied network recorder differ.
        if not path.endswith("android_pending_order_trial.py"):
            require(raw==(checkout/path).read_bytes(),"Current replay differs from original harness: "+path)
        seen.add(path)
    require(seen==expected,"Incomplete offline harness inventory")
    return len(seen)


def strict_network(root,receipt):
    result=network.audit(root,receipt)
    folder=root/"offline-network"
    files=sorted(folder.glob("preflight-reject-*.json"))
    require(len(files)<=29 and [p.name for p in files]==
            [f"preflight-reject-{i:02d}.json" for i in range(1,len(files)+1)],
            "Invalid preflight rejection sequence")
    for p in files:
        try:validate_network(obj(p))
        except ValueError:pass
        else:raise ValueError("Preflight rejection contains valid offline state")
    # Reject duplicate JSON keys and malformed types independently from
    # original parser, and bind each raw sample to the receipt.
    for stage in network.STAGES:
        p=folder/(stage+".json")
        validate_network(obj(p))
        require(sha(p.read_bytes())==receipt["snapshots"][stage],"Raw network digest mismatch")
    return {**result,"preflight_rejections":len(files)}


def mutations(root,receipt):
    passed=[]
    with tempfile.TemporaryDirectory() as tmp:
        dest=Path(tmp)
        shutil.copytree(root/"offline-network",dest/"offline-network")
        folder=dest/"offline-network"
        stage="before-tap-confirm_a"
        p=folder/(stage+".json")
        original=p.read_bytes()
        data=obj(p)
        def reject(label,r,reason):
            try:strict_network(dest,r)
            except ValueError as e:
                require(reason in str(e),"Unexpected rejection for "+label+": "+str(e))
                passed.append(label)
            else:raise ValueError("Accepted mutation "+label)
        def alter(label,change,reason):
            altered=copy.deepcopy(data);altered.update(change)
            p.write_text(json.dumps(altered))
            r=copy.deepcopy(receipt);r["snapshots"][stage]=sha(p.read_bytes())
            reject(label,r,reason)
            p.write_bytes(original)
        alter("wifi_enabled_rehashed",{"wifi":"1"},"Wi-Fi not disabled")
        alter("airplane_disabled_rehashed",{"airplane":"disabled"},"Airplane mode not enabled")
        alter("active_default_network_rehashed",{"connectivity":"Active default network: 100"},"not uniquely absent")
        alter("ambiguous_default_network_rehashed",{"connectivity":data["connectivity"]+"\nActive default network: none"},"not uniquely absent")
        p.write_bytes(original+b"\n")
        reject("changed_raw_bytes",receipt,"digest mismatch")
        p.write_bytes(original)
        p.unlink()
        reject("missing_action_boundary",receipt,"Unexpected offline pending files")
        p.write_bytes(original)
        r=copy.deepcopy(receipt)
        r["snapshots"]={k:r["snapshots"][k] for k in reversed(network.STAGES)}
        reject("reordered_boundaries",r,"order/inventory")
        p2=folder/"preflight-reject-99.json"
        p2.write_bytes(original)
        reject("forged_preflight_record",receipt,"preflight rejection sequence")
        p2.unlink()
        # Restoration must reproduce the real archived receipt.
        require(strict_network(dest,receipt)==strict_network(root,receipt),"Mutation restoration mismatch")
    return passed


def examine(build,online,offline,checkout):
    on=connected.examine(build,online,checkout)
    run=offline/"pending_orders";root=run/"android"
    harness=exact_harness(build,run,checkout)
    device=offline/"api36-device"
    require(read(device/"sdk.txt")=="36" and read(device/"navigation-mode.txt")=="2" and
            "x86_64" in read(device/"abi.txt").split(",") and read(device/"page-size.txt") in ("4096","16384"),"Wrong offline device")
    actual=audit_game(build/connected.APK,build/"pending-reference.json",root,cancel_with_back=True,
                      require_trace=True,expected_sdk="36",edge=True)
    require(actual==obj(run/"archive-replay.json"),"Offline canonical receipt mismatch")
    bar=nav.replay(root)
    require(bar==obj(run/"nav-visible-replay.json"),"Offline bar receipt mismatch")
    hud=audit_hud(root,bar);phase=phases.audit(root)
    require(hud==obj(run/"safe-hud-runtime.json") and phase==obj(run/"safe-hud-phase-replay.json"),"Offline layout receipt mismatch")
    receipt=obj(root/"pending-order-receipt.json")
    online_receipt=obj(online/"pending_orders/android/pending-order-receipt.json")
    require(receipt["states"]==online_receipt["states"] and receipt["checkpoints"]==online_receipt["checkpoints"],
            "Connected/offline state or checkpoint delta")
    require(actual["checkpoints"]==15 and actual["focus_samples"]==111 and actual["taps"]==13 and
            actual["edge_callback_count"]==1 and bar["verified_phases"]==42 and
            hud["native_layout_receipts"]==9 and phase["phases"]==18,"Wrong pinned offline counts")
    proof=strict_network(root,receipt["offline_network"])
    require({k:v for k,v in proof.items() if k!="preflight_rejections"}==obj(run/"offline-replay.json"),
            "Offline network replay mismatch")
    require(proof["snapshots"]==68 and proof["continuous_network_attestation"] is False,"Wrong network scope")
    comparisons={}
    for name,row in phase["records"].items():
        original=on["tactical_phases"]["records"][name]
        for key in ("cancel_visible","native_snapshot","controls","minimum_margin_px"):
            require(row[key]==original[key],"Connected/offline geometry mismatch: "+name+" "+key)
        comparisons[name]=row["minimum_margin_px"]
    tally={"status_hidden_navigation_visible":0,"other_or_ambiguous":0}
    for p in sorted(root.glob("focus-*.json")):
        try:nav.bars(obj(p)["windows"])
        except ValueError:tally["other_or_ambiguous"]+=1
        else:tally["status_hidden_navigation_visible"]+=1
    require(sum(tally.values())==111,"Offline focus inventory mismatch")
    require(actual["frames"]["battle-restaged-a"]["sha256"]==
            actual["frames"]["battle-resumed-pending"]["sha256"],"Offline resumed frame changed")
    top=bar["actions"]["cancel_a"]["dispatch"]["bars"]["navigationBars"]["rect"][1]
    diff=connected.pixel_change(root/"cancel_a-before.png",root/"cancel_a-after.png",top)
    require(diff["changed_pixels"]>0,"No decoded offline cancel change")
    return {"status":"PASS","scope":"paired actual emulator archive replay only",
            "apk_sha256":connected.APK_SHA,"offline_harness_commit":OFFLINE_COMMIT,
            "offline_harness_hashes":harness,"states":receipt["states"],"equal_checkpoints":15,
            "equal_actual_geometry_phases":len(comparisons),"minimum_control_margin_px":min(comparisons.values()),
            "offline_focus":tally,"offline_network":proof,"negative_network_cases":mutations(root,receipt["offline_network"]),
            "offline_terminal_history":connected.terminal_history(root,phase),
            "offline_cancel_decoded_pixels":diff,"offline_resume_frame_identical":True,
            "connected_archive_reverified":True,"offline_runtime":actual,
            "physical_arm64_certified":False,"continuous_ui_certified":False,"production_approved":False}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for role in ("build","runtime","offline"):p.add_argument("--"+role,type=Path,required=True)
    p.add_argument("--checkout",type=Path,default=Path("."))
    a=p.parse_args()
    connected.PINS["offline"]=OFFLINE_PIN
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        counts={role:connected.unpack(getattr(a,role),role,root/role) for role in ("build","runtime","offline")}
        report=examine(root/"build",root/"runtime",root/"offline",a.checkout)
        report["archive_file_counts"]=counts
        print(json.dumps(report,indent=2))

if __name__=="__main__":main()
