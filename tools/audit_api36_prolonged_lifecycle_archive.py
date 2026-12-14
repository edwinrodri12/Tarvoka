"""Independent replay of the exact prolonged Android API 36 lifecycle archive.

Validate the archived evidence, not merely the CI exit status. This is a
sampled emulator result, not continuous recovery or physical certification.
"""
import hashlib
import io
import json
import re
import sys
import zipfile
from pathlib import Path
from PIL import Image, ImageChops

APK = "dcd49834c2f9d08790fe3734bb8c5452e7f119ecac915f2b6e1fa9945e406c76"
REF = "1f244a0e790bed5bdb35c74e99b5100269e8cba9d89425804efdf92504d290d5"
SOURCE = "d1424add7fed7a0fb797458dbc6b39fd85157a3f"
PROLONGED = "7265fa099149479d59bb4ca58ec70a3a858dc7f47395c93a52dfc8cf6e4b7bfd"
NORMAL = "c52e388d0538f452ddf61353b38d7c2367abf5f36acb32a3f995ce33197eb1da"
ACTIONS = ("home","end_initial","menu_after_first","save","resume",
           "end_after_first","home_relaunch","end_relaunch")
FRAMES = ("launch","battle-initial","battle-first","command","battle-saved",
          "battle-resumed-1","battle-resumed-2","battle-resumed-3",
          "battle-second","cold-home","battle-cold","battle-third")
SAVES = {"first-auto","first-manual","second-auto","third-auto"}
CHECKPOINTS = {f"cycle-{i}-{slot}" for i in (1,2,3) for slot in ("auto","manual")}
CHECKPOINTS |= {"second-manual","cold-auto","cold-manual","third-manual"}
P = "android/"


def need(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def archive(path, pin):
    raw = Path(path).read_bytes()
    need(sha(raw) == pin, "Archive SHA mismatch")
    z = zipfile.ZipFile(io.BytesIO(raw))
    need(len(z.namelist()) == len(set(z.namelist())) and z.testzip() is None,
         "Archive inventory/CRC mismatch")
    return z


def receipt(z, name):
    return json.loads(z.read(P + name + ".json"))


def image(raw):
    with Image.open(io.BytesIO(raw)) as im:
        need(im.format == "PNG" and im.size == (2280,1080), "Unexpected raster")
        im.load()
        return im.convert("RGB")


def audit_receipt(z, normal, r):
    need(r["status"] == "PASS" and r["apk_sha256"] == APK
         and r["reference_sha256"] == REF, "Wrong APK or receipt")
    need(not r["hardware_certified"] and not r["production_approved"],
         "Scope changed")
    need(z.read("source_commit.txt").decode().strip() == SOURCE
         and normal.read("source_commit.txt").decode().strip() == SOURCE, "Source mismatch")
    n = receipt(normal,"active-battle-receipt")
    need(n["status"] == "PASS" and n["apk_sha256"] == APK, "Wrong normal reference")
    original, cold = r["original_pid"], r["cold_pid"]
    need(str(original).isdigit() and str(cold).isdigit() and original != cold, "PID mismatch")
    need(tuple(r["actions"]) == ACTIONS and tuple(r["frames"]) == FRAMES, "Sequence mismatch")
    need(set(r["saves"]) == SAVES and set(r["checkpoints"]) == CHECKPOINTS, "Save inventory mismatch")
    for key in SAVES:
        raw = z.read(P+key+".json")
        need(sha(raw) == r["saves"][key] and raw == normal.read(P+key+".json"),
             "Actual save differs: "+key)
    for key in CHECKPOINTS:
        expected = "second-auto" if key == "cold-auto" else "first-auto" if key.endswith("-auto") else "first-manual"
        raw = z.read(P+key+".json")
        need(sha(raw) == r["checkpoints"][key] and raw == z.read(P+expected+".json"),
             "Checkpoint differs: "+key)
    for idx,(key,a) in enumerate(r["actions"].items()):
        need(a["attempted"] and a["completed"] and a["pid"] == (original if idx < 6 else cold),
             "Action PID or completion mismatch: "+key)
        for suffix,row in (("before",a),("dispatch",a["dispatch"])):
            raw = z.read(P+key+"-"+suffix+".png")
            need(row["exact_template"] and sha(raw) == row["actual_frame_sha256"], "Action raster mismatch")
            im = image(raw); l,t,right,b = row["box"]; x,y = row["physical"]
            need(l+8 <= x <= right-8 and t+8 <= y <= b-8 and b <= 1006
                 and row["clearance_px"] == 1014-b, "Action clearance mismatch")
            need(sha(im.crop((l,t,right,b)).tobytes()) == row["template_rgb_sha256"], "Template mismatch")
        need(a["physical"] == a["dispatch"]["physical"] and a["box"] == a["dispatch"]["box"]
             and a["template_rgb_sha256"] == a["dispatch"]["template_rgb_sha256"], "Dispatch changed")
    for idx,(stage,f) in enumerate(r["frames"].items()):
        expected_pid = original if idx < 9 else cold
        raw = z.read(P+stage+".png")
        need(f["pid"] == expected_pid and f["sha256"] == sha(raw), "Accepted frame mismatch")
        trace = receipt(z,stage+"-trace")
        need(len(trace)>=2 and all(t["status"]=="READY" for t in trace[-2:]), "Missing two READY samples")
        for t in trace:
            sample = z.read(P+t["file"])
            need(t["pid"]==expected_pid and sha(sample)==t["capture_sha256"], "Trace capture mismatch")
            if t["status"]=="READY":
                need(image(sample).getextrema()!=((0,0),(0,0),(0,0)), "Black READY frame")
        need(trace[-1]["capture_sha256"] == sha(raw), "Accepted frame not final trace")
    need([c["background_seconds"] for c in r["cycles"]] == [3,15,45], "Wrong durations")
    baseline = z.read(P+"battle-saved.png")
    cycles = []
    for idx,c in enumerate(r["cycles"],1):
        key=f"cycle-{idx}"; raw=z.read(P+f"battle-resumed-{idx}.png")
        need(c["index"]==idx and c["pid"]==original and c["status"]=="PASS"
             and c["frame_sha256"]==sha(raw), "Cycle receipt mismatch")
        for side in ("before","after"):
            surface=z.read(P+key+"-"+side+"-surface.txt")
            need(bool(surface) and sha(surface)==c[side+"_surface_sha256"], "Surface dump mismatch")
        need(c["frame_byte_identical"] == (raw==baseline), "Frame equality claim mismatch")
        cycles.append({"seconds":c["background_seconds"],"png_identical":raw==baseline,
                       "rgb_delta_bbox":ImageChops.difference(image(raw),image(baseline)).getbbox()})
    events=z.read(P+"events.txt").decode()
    need(not any("com.edwinrodri12.tarvoka.playableqa" in l and re.search(r"am_crash|am_anr",l)
                 for l in events.splitlines()), "Crash or ANR")
    log=z.read(P+"final-logcat.txt").decode()
    need(not re.search(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION",log), "Runtime error")
    need(bool(z.read(P+"final-threadtime.txt")), "Missing detailed log")
    return {"scope":"exact archived emulator lifecycle; not continuous or physical certification",
            "apk_sha256":APK,"original_pid":original,"cold_pid":cold,
            "archive_entries":len(z.namelist()),"actions":len(ACTIONS),"accepted_frames":len(FRAMES),
            "saves_equal_normal":len(SAVES),"checkpoints":len(CHECKPOINTS),"cycles":cycles,
            "hardware_certified":False,"production_approved":False}


def audit(prolonged, normal):
    with archive(prolonged,PROLONGED) as z, archive(normal,NORMAL) as n:
        return audit_receipt(z,n,receipt(z,"unified-lifecycle-receipt"))


if __name__=="__main__":
    print(json.dumps(audit(*sys.argv[1:]),indent=2))
