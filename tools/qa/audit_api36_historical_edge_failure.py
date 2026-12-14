#!/usr/bin/env python3
"""Replay a specific failed Android 36 game gesture without rerunning the game.

A successful audit means the failure evidence is internally consistent.
It does NOT turn the failed runtime into a PASS, prove a cause, or certify
hardware. The original producer stops before the post-cancel save checkpoint.
"""
import argparse
import hashlib
import io
import json
import re
import stat
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

from PIL import Image
import android_active_battle_lifecycle as qa
import android_pending_order_trial as trial
import android_pending_back_action as back
import android_battle_focus as focus
import android_battle_startup as startup
from audit_android_active_battle import verified_trace, expect_frame_focus

SOURCE = "de497a6266027be60e29aaee766c40cb16189fda"
HARNESS = "c0c55b0e0e64b8c6830d268a2b2ce6d34d1895da"
RUNTIME_SHA = "15528a938f149f99ebb985dde3fa003a4d70a0cc77fdbe893989e89743664c42"
BUILD_SHA = "bb9a37733197ce8b7a228c13d66d9bfc7aac3227fa76beab80dbe2ea2a02f0bf"
APK_SHA = "d8c536e94e56bbd713f10607e30d6cd9b424c119954f2cab6bf032c347d598de"
APK_NAME = "TARVOKA-playable-emulator-qa.apk"
ACTIONS = ("home","end_initial","select_a","preview_a","cancel_a")
CHECKPOINTS = ("baseline-stable","selected-a","preview-a")
FRAMES = {"launch":(None,False),"battle-initial":("launch",True),
          "battle-baseline":(None,False),"battle-preview-a":(None,False)}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def digest(path):
    return sha(path.read_bytes())


def read(path):
    return path.read_text(encoding="utf-8").strip()


def obj(path):
    def unique(items):
        out={}
        for key,val in items:
            require(key not in out,"Duplicate JSON key")
            out[key]=val
        return out
    return json.loads(path.read_bytes(),object_pairs_hook=unique)


def safe_name(name):
    p=PurePosixPath(name)
    require(name and not name.startswith("/") and "\\" not in name and
            not re.match(r"^[A-Za-z]:",name) and
            all(k not in ("",".","..") for k in name.rstrip("/").split("/")) and
            p.as_posix()==name.rstrip("/"),"Unsafe ZIP path")
    return p


def unpack(path, expected, target):
    require(path.stat().st_size <= 160*1024*1024,"Archive too large")
    raw=path.read_bytes()
    require(sha(raw)==expected,"External ZIP SHA256 mismatch")
    seen=set()
    count=total=0
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        for entry in z.infolist():
            p=safe_name(entry.filename)
            require(p.as_posix() not in seen,"Duplicate ZIP entry")
            seen.add(p.as_posix())
            require(not stat.S_ISLNK(entry.external_attr>>16) and not entry.flag_bits&1,
                    "Unsupported ZIP member")
            total+=entry.file_size
            require(entry.file_size<=128*1024*1024 and total<=512*1024*1024,
                    "Archive expansion bound")
            dest=target.joinpath(*p.parts)
            if entry.is_dir():
                dest.mkdir(parents=True,exist_ok=True)
            else:
                dest.parent.mkdir(parents=True,exist_ok=True)
                # z.read checks CRC; exclusive create also rejects path collisions.
                with dest.open("xb") as f:
                    f.write(z.read(entry))
                count+=1
    require(count>0,"Empty archive")
    return count


def one_manifest(path, digest_value, filename):
    require(read(path).split()==[digest_value,filename],"Artifact member digest mismatch: "+filename)


def harness_manifest(path, checkout):
    required={"tools/qa/android_pending_back_action.py","tools/qa/android_pending_order_trial.py",
              "tools/qa/audit_android_pending_order.py","tools/qa/test_android_pending_back_action.py"}
    found={}
    for line in read(path).splitlines():
        match=re.fullmatch(r"([a-f0-9]{64}) [ *](.+)",line)
        require(match is not None,"Malformed harness manifest")
        value,name=match.groups()
        require(name in required and name not in found,"Unexpected harness path")
        require(digest(checkout/name)==value,"Historical harness digest mismatch")
        found[name]=value
    require(set(found)==required,"Missing harness source")
    return found


def window(sample):
    rows=re.findall(r"(?m)^\s*mCurrentFocus=(.*)$",sample["windows"])
    require(len(rows)==1 and rows[0].startswith("Window{"),"Ambiguous focused window")
    return rows[0]


def bar_visibility(dump):
    states={}
    for kind in ("statusBars","navigationBars"):
        values=set(re.findall(r"type="+kind+r"\b[^\n]*?visible=(true|false)\b",dump))
        require(len(values)==1,"Missing or ambiguous bar visibility: "+kind)
        states[kind]=next(iter(values))=="true"
    return states


def pixels(path):
    with Image.open(path) as im:
        require(im.format=="PNG" and im.size==(2280,1080),"Unexpected capture format")
        im.load()
        return sha(im.convert("RGBA").tobytes())


def callback_failure(before,after,final,pid):
    tags=lambda s:[line for line in s.splitlines() if "TARVOKA_BACK_BRIDGE" in line]
    pre,post,terminal=map(tags,(before,after,final))
    require(not pre,"Callback appeared before swipe")
    # Refuse to re-label a genuinely delivered callback as historical failure.
    try:
        back.verify_edge_callback(after,pid)
    except ValueError:
        pass
    else:
        raise ValueError("Successful callback cannot be classified as historical failure")
    exact=re.compile(r"I/TARVOKA_BACK_BRIDGE\s*\(\s*"+pid+r"\): committed")
    return {"pre_swipe_bridge_records":len(pre),"post_swipe_bridge_records":len(post),
            "terminal_bridge_records":len(terminal),
            "post_swipe_original_commits":sum(bool(exact.fullmatch(x)) for x in post),
            "terminal_original_commits":sum(bool(exact.fullmatch(x)) for x in terminal),
            "classification":"NO_BRIDGE_RECORD" if not post else "AMBIGUOUS_OR_INVALID_BRIDGE_RECORD"}


def terminal_system(log,focused):
    # Historical archive did not separately capture pre-swipe system logs.
    # These terminal observations are descriptive; no chronological/causal proof.
    rows=[l for l in log.splitlines() if re.search(r"^[VDIWEAF]/CoreBackPreview\s*\(\s*\d+\):",l)]
    regs=[l for l in rows if focused+": Setting back callback " in l]
    dispatch=[l for l in rows if "startBackNavigation " in l and "currentFocus="+focused in l]
    return {"core_records":len(rows),"exact_window_registration_records":len(regs),
            "exact_window_dispatch_records":len(dispatch),
            "pre_swipe_system_log_available":False,"causal_delivery_proven":False}


def audit(runtime,build,checkout,original):
    evidence=runtime/"pending_orders"
    device_dir=runtime/"api36-device"
    root=evidence/"android"
    require(read(evidence/"source_commit.txt")==read(build/"source_commit.txt")==SOURCE,
            "Original game source mismatch")
    require(read(evidence/"harness_commit.txt")==HARNESS,"Harness commit mismatch")
    harness=harness_manifest(evidence/"harness.sha256",checkout)
    for name in ("source_commit.txt","main-source.sha256","apk.sha256",
                 "pending-reference.sha256","pending-reference.json"):
        require((evidence/name).read_bytes()==(build/name).read_bytes(),
                "Shared source/asset mismatch: "+name)
    require(digest(build/APK_NAME)==APK_SHA,"Wrong historical APK")
    one_manifest(build/"apk.sha256",APK_SHA,APK_NAME)
    ref_sha=digest(build/"pending-reference.json")
    one_manifest(build/"pending-reference.sha256",ref_sha,"pending-reference.json")
    # Compare against a fresh computation on the original exact Git checkout.
    import subprocess
    subprocess.run(["python3",str(original/"tools/qa/android_source_manifest.py"),
                    "verify",str(build/"main-source.sha256"),"--root",str(original)],check=True,stdout=sys.stderr)
    ref=trial.load_reference(evidence/"pending-reference.json")
    require(read(device_dir/"sdk.txt")=="36" and read(device_dir/"navigation-mode.txt")=="2" and
            "x86_64" in read(device_dir/"abi.txt").split(",") and
            read(device_dir/"page-size.txt") in ("4096","16384"),"Unexpected device profile")
    device=obj(root/"device.json")
    require("1" in device["qemu"] and "x86_64" in device["abis"].split(",") and
            device["sdk"]=="36" and device["navigation_mode"]=="2" and
            "package:"+qa.PKG not in device["initial_packages"].splitlines(),
            "Emulator isolation mismatch")
    require("Success" in read(root/"install.txt").splitlines(),"Install failed")
    component=read(root/"launcher.txt")
    pid=read(root/"initial-pid.txt")
    require(component.startswith(qa.PKG+"/") and re.fullmatch(r"[1-9][0-9]*",pid) and
            "Status: ok" in read(root/"initial-launch.txt").splitlines(),"Initial launch mismatch")
    require(not (root/"startup-broadcast-failure.json").exists(),"Startup failed")
    startup.validate_startup(obj(root/"startup-preflight.json"),qa.PKG,"36")
    require({p.name for p in root.glob("*-trace.json")}=={s+"-trace.json" for s in FRAMES},
            "Unexpected frame-stage inventory")
    expected_focus={}
    frames={}
    for stage,(prior,changed) in FRAMES.items():
        frames[stage]=verified_trace(root,stage,pid,root/(prior+".png") if prior else None,
                                     changed,require_hashes=True)
        expect_frame_focus(expected_focus,root,stage,frames[stage]["samples"],pid,require_after=True)
    require({p.name for p in root.glob("*-tap.json")}=={s+"-tap.json" for s in ACTIONS},
            "Unexpected action inventory")
    for name in ACTIONS:
        expected=back.action_record(name,ref["points"][name],pid,True,edge=True)
        expected["captures"]=back.capture_receipt(root,name)
        require(obj(root/(name+"-tap.json"))==expected,"Action receipt mismatch: "+name)
        for phase in ("before","dispatch","after"):
            filename=f"focus-tap-{name}-{phase}.json"
            expected_focus[filename]=pid
            back.require_foreground(obj(root/filename),component)
        for phase in ("before","after"):
            pixels(root/(name+"-"+phase+".png"))
    # No original successful focus receipt exists; pin external ZIP and replay
    # exact focus inventory derived from the actual completed frame/action prefix.
    focus_count=focus.audit(root,focus.manifest(root),expected_focus,qa.PKG)
    baseline=(root/"baseline.json").read_bytes()
    require(json.loads(baseline)==ref["baseline"],"Wrong actual baseline save")
    require({p.name for p in root.glob("*-files.txt")}=={s+"-files.txt" for s in CHECKPOINTS},
            "Unexpected saved checkpoint inventory")
    for checkpoint in CHECKPOINTS:
        require((root/(checkpoint+".json")).read_bytes()==baseline,"Pre-swipe autosave changed")
        trial.validate_listing(read(root/(checkpoint+"-files.txt")))
    # A failed early guard cannot certify post-cancel persistence or cold restart.
    for forbidden in ("cancel-a.json","restage_a-tap.json","after_a.json","after_b.json",
                      "pending-order-receipt.json","resume-pid.txt","cold-pid.txt"):
        require(not (root/forbidden).exists(),"Unexpected continuation after failure")
    phase_samples={p:obj(root/f"focus-tap-cancel_a-{p}.json") for p in ("before","dispatch","after")}
    bar_states={p:bar_visibility(s["windows"]) for p,s in phase_samples.items()}
    region=back.verify_right_edge_region(phase_samples["dispatch"]["windows"])
    windows={p:window(s) for p,s in phase_samples.items()}
    before=read(root/"edge-before-log.txt")
    after=read(root/"edge-after-log.txt")
    final=read(root/"final-logcat.txt")
    failure=callback_failure(before,after,final,pid)
    pixel_hashes={p:pixels(root/("cancel_a-"+p+".png")) for p in ("before","after")}
    return {"audit_status":"PASS","runtime_status":"FAILED_EARLY_CALLBACK_GUARD",
            "runtime_run":49217521672,"runtime_artifact":16719299960,
            "runtime_sha256":RUNTIME_SHA,"original_build_artifact":16717616937,
            "original_build_sha256":BUILD_SHA,"apk_sha256":APK_SHA,
            "reference_sha256":ref_sha,"source_commit":SOURCE,"harness_commit":HARNESS,
            "harness_hashes":len(harness),"frame_stages":frames,"focus_samples":focus_count,
            "action_prefix":list(ACTIONS),"pre_swipe_save_checkpoints":len(CHECKPOINTS),
            "baseline_sha256":sha(baseline),"post_swipe_save_certified":False,
            "same_sampled_window":len(set(windows.values()))==1,"pid":pid,
            "bars_by_phase":bar_states,"right_gesture_region":region,
            "callback":failure,"terminal_system_observation":terminal_system(final,windows["dispatch"]),
            "pixel_sha256":pixel_hashes,"decoded_pixel_change":pixel_hashes["before"]!=pixel_hashes["after"],
            "game_certified":False,"hardware_certified":False,"cause_proven":False}


def self_test():
    import unittest
    class Tests(unittest.TestCase):
        def test_paths(self):
            self.assertEqual(str(safe_name("a/b")),"a/b")
            for p in ("../a","/a","a//b","C:/a","a\\b","a/../b"):
                with self.assertRaises(ValueError):
                    safe_name(p)
        def test_bars(self):
            b="type=statusBars visible=false\ntype=navigationBars visible=true"
            self.assertEqual(bar_visibility(b),{"statusBars":False,"navigationBars":True})
            with self.assertRaises(ValueError):
                bar_visibility(b+"\ntype=navigationBars visible=false")
            with self.assertRaises(ValueError):
                bar_visibility("type=statusBars visible=false")
        def test_callback(self):
            line="I/TARVOKA_BACK_BRIDGE( 111): committed"
            self.assertEqual(callback_failure("","","","111")["classification"],"NO_BRIDGE_RECORD")
            self.assertEqual(callback_failure("",line.replace("111","222"),"","111")["classification"],
                             "AMBIGUOUS_OR_INVALID_BRIDGE_RECORD")
            for args in ((line,"",""),("",line,"")):
                with self.assertRaises(ValueError):
                    callback_failure(*args,"111")
        def test_system_exact_window(self):
            w="Window{abc u0 example/.Main}"
            r="D/CoreBackPreview( 12): "+w+": Setting back callback X"
            d="D/CoreBackPreview( 12): startBackNavigation currentFocus="+w
            report=terminal_system(r+"\n"+d+"\n"+d.replace("{abc","{other"),w)
            self.assertEqual(report["exact_window_dispatch_records"],1)
            self.assertFalse(report["causal_delivery_proven"])
    result=unittest.TextTestRunner(verbosity=2).run(unittest.defaultTestLoader.loadTestsFromTestCase(Tests))
    require(result.wasSuccessful(),"Historical failure fixture failed")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--runtime",type=Path)
    parser.add_argument("--build",type=Path)
    parser.add_argument("--original",type=Path)
    parser.add_argument("--checkout",type=Path,default=Path("."))
    parser.add_argument("--self-test",action="store_true")
    args=parser.parse_args()
    if args.self_test:
        self_test()
    if args.runtime and args.build and args.original:
        with tempfile.TemporaryDirectory() as tmp:
            runtime,build=Path(tmp)/"runtime",Path(tmp)/"build"
            n=unpack(args.runtime,RUNTIME_SHA,runtime)
            m=unpack(args.build,BUILD_SHA,build)
            report=audit(runtime,build,args.checkout,args.original)
            report.update(runtime_files=n,build_files=m)
            print(json.dumps(report,indent=2))
    elif not args.self_test:
        parser.error("runtime, build and original checkout required")


if __name__=="__main__":
    main()
