"""Compare connected/offline trials of one immutable unified APK.

The 68 offline checks are sampled, not continuous attestation. Preserve
transient action-frame differences instead of claiming all pixels match.
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

P="pending_orders/android/"
PINS=(("343b2bdcf5d31c4c7b2200ee583f7958243a2f101e089cf68f90a55ccd0469c3",304),
      ("c6ee18f987d1a91d5d15cb429712d98184a708e0f6a413df49576be92da240d8",370))
APK="dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
SOURCE="d1424add7fed7a0fb797458dbc6b39fd85157a3f"
HARNESS="d0f9749fb6f60756fc8460db20b011ef8b903044"
EXPECTED_DELTAS={"end_initial-after.png":([828,201,1452,720],60275)}

def need(ok,message):
    if not ok:raise ValueError(message)

def sha(b):return hashlib.sha256(b).hexdigest()

def archive(path,pin):
    raw=Path(path).read_bytes();need(sha(raw)==pin[0],"Archive SHA mismatch")
    z=zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist())==len(set(z.namelist()))==pin[1] and z.testzip() is None,"Archive CRC/inventory mismatch")
    return z

def obj(z,name):return json.loads(z.read(name))

def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format=="PNG" and im.size==(2280,1080),"Wrong screenshot geometry")
        return im.convert("RGB")

def delta(a,b):
    d=ImageChops.difference(image(a),image(b))
    mask=ImageChops.lighter(ImageChops.lighter(d.getchannel("R"),d.getchannel("G")),d.getchannel("B"))
    return {"bbox":list(d.getbbox()) if d.getbbox() else None,"changed_pixels":2280*1080-mask.histogram()[0]}

def network_sample(raw):
    n=json.loads(raw)
    need(n["airplane"]=="enabled" and n["wifi"]=="0","Offline settings changed")
    need(re.findall(r"(?m)^Active default network: (.*)$",n["connectivity"])==["none"],"Active default network present or ambiguous")
    sections=re.findall(r"(?ms)^Current Networks:\n(.*?)^Status for known UIDs:",n["connectivity"])
    need(len(sections)==1,"Network inventory absent or ambiguous")
    body=sections[0].strip()
    if not body:return "empty"
    # The pre-install snapshot retains one transient, unvalidated Wi-Fi agent
    # with no addresses or routes. Do not call this an empty inventory.
    need(body.count("NetworkAgentInfo{")==1 and re.findall(r"ni\{([^}]+)\}",body)==["WIFI CONNECTING extra: "],"Unexpected network agent")
    need(re.findall(r"LinkAddresses: \[([^]]*)\]",body)==[" "] and re.findall(r"Routes: \[([^]]*)\]",body)==[" "] and "VALIDATED" not in body,"Unexpected network reachability")
    return "connecting_wifi_no_addresses_or_routes"

def audit(connected,offline):
    with archive(connected,PINS[0]) as a,archive(offline,PINS[1]) as b:
        prefix="pending_orders/"
        for name in ("source_commit.txt","main-source.sha256","apk.sha256","pending-reference.json","pending-reference.sha256"):
            need(a.read(prefix+name)==b.read(prefix+name),"Shared build provenance mismatch")
        need(a.read(prefix+"source_commit.txt").decode().strip()==SOURCE and a.read(prefix+"harness_commit.txt").decode().strip()==SOURCE and b.read(prefix+"harness_commit.txt").decode().strip()==HARNESS,"Source/harness mismatch")
        r,s=[obj(z,P+"pending-order-receipt.json") for z in (a,b)]
        for z,v,pids,count in ((a,r,("3785","5955"),115),(b,s,("3780","5365"),111)):
            need(v["status"]=="PASS" and v["schema"]==7 and v["apk_sha256"]==APK and v["edge_callback_count"]==v["back_events"]==1 and v["taps"]==13,"Runtime scope mismatch")
            need((v["original_pid"],v["cold_pid"])==pids and len(v["focus"])==count,"Runtime identity mismatch")
            need(all(sha(z.read(P+n))==h for n,h in v["focus"].items()),"Focus digest mismatch")
            need(all(sha(z.read(P+n))==h for n,h in v["terminal_evidence"].items()),"Terminal digest mismatch")
        need(r["states"]==s["states"] and r["checkpoints"]==s["checkpoints"] and len(s["checkpoints"])==15,"Canonical save receipt mismatch")
        for n,h in {**s["states"],**s["checkpoints"]}.items():
            need(a.read(P+n+".json")==b.read(P+n+".json") and sha(b.read(P+n+".json"))==h,"Save bytes changed")
        snapshots=s["offline_network"]["snapshots"]
        need(s["offline_network"]["mode"]=="offline" and len(snapshots)==68 and "offline_network" not in r,"Offline scope mismatch")
        need({n for n in b.namelist() if n.startswith(P+"offline-network/")}=={P+"offline-network/"+n+".json" for n in snapshots},"Offline inventory mismatch")
        inventory={}
        for n,h in snapshots.items():
            raw=b.read(P+"offline-network/"+n+".json");need(sha(raw)==h,"Offline sample digest mismatch");inventory[n]=network_sample(raw)
        need({n:v for n,v in inventory.items() if v!="empty"}=={"before-install":"connecting_wifi_no_addresses_or_routes"},"Unexpected transition inventory")
        need(obj(b,prefix+"offline-replay.json")=={"mode":"offline","snapshots":68,"continuous_network_attestation":False},"Offline replay scope mismatch")
        frames=[obj(z,prefix+"archive-replay.json")["frames"] for z in (a,b)]
        need(set(frames[0])==set(frames[1]) and len(frames[0])==12,"Accepted frame inventory mismatch")
        hashes={}
        for n in frames[0]:
            raw=a.read(P+n+".png")
            need(raw==b.read(P+n+".png") and sha(raw)==frames[0][n]["sha256"]==frames[1][n]["sha256"],"Accepted frame differs")
            image(raw);hashes[n]=sha(raw)
        phases=[obj(z,prefix+"safe-hud-phase-replay.json") for z in (a,b)]
        need(all(v["status"]=="PASS" and v["phases"]==18 for v in phases) and set(phases[0]["records"])==set(phases[1]["records"]),"Tactical phase inventory mismatch")
        geometries={}
        for n,x in phases[0]["records"].items():
            y=phases[1]["records"][n]
            for z,row in ((a,x),(b,y)):
                need(sha(z.read(P+"safe-action-phases/"+n+".log"))==row["log_sha256"],"Phase log digest mismatch")
                need(sha(z.read(P+"focus-tap-"+n+".json"))==row["focus_sha256"],"Phase focus digest mismatch")
            px,py=[{k:v for k,v in row.items() if k not in ("pid","log_sha256","focus_sha256")} for row in (x,y)]
            need(px==py and abs(px["minimum_margin_px"]-26)<.01,"Tactical geometry changed")
            geometries[n]=px["minimum_margin_px"]
        need(all(obj(z,prefix+"nav-visible-replay.json")["verified_phases"]==42 for z in (a,b)),"Bar phase count mismatch")
        names=[n for n in a.namelist() if n.startswith(P) and n.endswith("-tap.json")]
        need(len(names)==14 and set(names)=={n for n in b.namelist() if n.startswith(P) and n.endswith("-tap.json")},"Action inventory mismatch")
        identical=[];differences={}
        for n in names:
            x,y=[obj(z,n) for z in (a,b)]
            need(all(x.get(k)==y.get(k) for k in ("name","physical","method","swipe")),"Action coordinates changed")
            for ph in ("before","after"):
                name=x["name"]+"-"+ph+".png"
                ar,br=[z.read(P+name) for z in (a,b)]
                need(sha(ar)==x["captures"][ph] and sha(br)==y["captures"][ph],"Action frame digest mismatch")
                if ar==br:identical.append(name)
                else:
                    d=delta(ar,br)
                    need(name in EXPECTED_DELTAS and (d["bbox"],d["changed_pixels"])==EXPECTED_DELTAS[name],"Unexpected transient action raster delta")
                    differences[name]=d
        need(len(identical)==27 and set(differences)==set(EXPECTED_DELTAS),"Transient frame inventory mismatch")
        need(hashes["launch"]==hashes["cold-home"]=="10bdb144b4bc71fe4c55077debcae50755f120c794d1ab1eb748ee2a56dc810e","Unified home raster changed")
        for z in (a,b):
            home=obj(z,prefix+"safe-home-visual-replay.json")
            need(home["home_visual_pass"] and home["home_frames_checked"]==4 and home["apk_sha256"]==APK and not home["production_approved"],"Home visual scope mismatch")
            for name,stage in (("home","launch"),("home_cold","cold-home")):
                gate=obj(z,P+name+"-visual-gate.json")
                need(gate==home["records"][name]["before"] and gate["frame_sha256"]==hashes[stage] and gate["faction_row"]["faction_row_pass"],"Home visual gate mismatch")
                need(gate["footer"]["outline_clearance_px"]==29 and gate["point_visual_margin_px"]==56,"Home visual geometry changed")
        return {"scope":"exact connected/offline paired archived run, same APK","source_commit":SOURCE,"apk_sha256":APK,
                "connected_pids":[r["original_pid"],r["cold_pid"]],"offline_pids":[s["original_pid"],s["cold_pid"]],
                "sampled_offline_boundaries":68,"empty_network_inventory_boundaries":67,"transient_network_inventory":{"before-install":inventory["before-install"]},"continuous_network_attestation":False,"canonical_save_checkpoints_identical":15,
                "accepted_frame_hashes_identical":hashes,"tactical_geometry_phases_identical":geometries,
                "action_frames_identical":sorted(identical),"transient_action_frame_differences":differences,
                "gesture_cancel_pass_both":True,"home_visual_pass":True,"network_causality_certified":False,
                "full_ui_certified":False,"hardware_certified":False,"production_approved":False}

if __name__=="__main__":
    if len(sys.argv)!=3:raise SystemExit("Usage: audit_api36_unified_offline_pair.py CONNECTED.zip OFFLINE.zip")
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
