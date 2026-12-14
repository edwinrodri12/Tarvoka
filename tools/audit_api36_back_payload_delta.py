#!/usr/bin/env python3
"""Independently replay exact archived Back-composition AAB/APK payloads.

Comparisons are content hashes, not semantic equivalence of regenerated
Godot resources, DEX, baseline profiles, signatures or runtime behavior.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import zipfile
import tempfile
import re
import struct
import audit_android_audio_package as audio_package

from audit_api36_bundle_payload import audit, inventory
from audit_android_release_bundle import universal_asset_parity, PROFILE_PREFIX, PROFILE_NAMES
from prepare_api36_release_back import compare_manifest, PATCHED, verify_back_tree
from prepare_android_api36_lab import checked_entries, need

PINS={
    "previous":{"zip":"618d95eb0bce2ec3de73898a20d7cab0eee8c7d169958855ccb221d5d0b09862",
                "head":"aca0065234e6157bb7e2f3067e2c7e8b034aed56",
                "unsigned":"fee870ce551b2573796b8fcccf027835f487d911393537c8115e3e4f589b09f9",
                "signed":"4ac73d924bdd8288aff5a05fc76c3cb8e6a54a76b30262149a8ed9f7a8944a8e",
                "apk":"a180225939a76e40135ee64d7de0b475634a7a97f33bbcb6c9011a7030c012e2"},
    "back":{"zip":"b54ce65f8aa4412d9431b4a5bad5c171cdcdda8eee2ccc2574cc732d6b44c93f",
            "head":"081de3e744a595692efd05018f44920886e4c38c",
            "unsigned":"674557819acc5e3fb68f5a4987e337ba134e5af8b7da5d38d04b315669258bc9",
            "signed":"0096dfc56c36f69c644a3331d8a919f60c78dfd8f12370755f48eb476d26ca86",
            "apk":"f4bb8d4309e07d7a1450604fdeb661fb7ab3d14f97b1af34808f6b4b08ab6733"}
}
NATIVE={"libgodot_android.so":"c2c8243baf79e1e247c004108f90372317c5e392b9d1414814b58524b3c904d0",
        "libc++_shared.so":"77a34d3f03b17709f3f6473f37cb7795314e51fa3e5e652b5c37d53cfd05c754"}
OUTSIDE={"base/dex/classes.dex","base/manifest/AndroidManifest.xml",*(PROFILE_PREFIX+n for n in PROFILE_NAMES)}
GAME="installTime/assets/"
NAMES={"unsigned":"TARVOKA-api36-release-qa-unsigned.aab","signed":"TARVOKA-api36-release-qa.aab",
       "apk":"TARVOKA-api36-release-qa-universal.apk"}

def sha(data):return hashlib.sha256(data).hexdigest()

def compare(before,after):
    need(set(before)==set(after),"Unexpected AAB path addition or removal")
    changes=sorted(n for n in before if before[n]!=after[n])
    outside={n for n in changes if not n.startswith(GAME)}
    need(outside==OUTSIDE,"Unexpected external payload delta: "+repr(sorted(outside)))
    game=[n for n in after if n.startswith(GAME)]
    return {"paths":len(after),"game_assets":len(game),"game_assets_regenerated":len(changes)-len(outside),
            "game_assets_byte_identical":len(game)-len(changes)+len(outside),
            "changed_non_game":{n:{"previous":before[n],"back":after[n]} for n in sorted(outside)},
            "unchanged_non_game":len(after)-len(game)-len(outside)}


def normalized_sample(data):
    """Only mask the unique validated RSRC internal ID, preserving byte layout."""
    matches=list(re.finditer(rb"local://AudioStreamWAV_[a-z0-9]+\x00",data))
    need(len(matches)==1,"Missing or ambiguous serialized audio resource ID")
    m=matches[0]
    need(m.start()>=4 and struct.unpack_from("<I",data,m.start()-4)[0]==len(m.group()),
         "Invalid serialized audio resource ID length")
    return sha(data[:m.start()]+bytes(len(m.group()))+data[m.end():])


def normalized_import(data):
    """Only mask one remap UID line after the strict import parser succeeds."""
    normalized,count=re.subn(rb'(?m)^uid="uid://[a-z0-9]+"
    """Decode real universal APK and bind all 12 audio remaps/samples to AAB bytes."""
    with tempfile.TemporaryDirectory(prefix="tarvoka-pcm-") as tmp:
        apk_path=Path(tmp)/"universal.apk"
        apk_path.write_bytes(data["apk"])
        verified=audio_package.inspect(apk_path, require_credits=True)
    for key in ("source_wav_head","apk_sha256","archive_entries","clips","scripts",
                "credits_required","project_autoload_verified","main_audio_bridge_path_present"):
        need(verified[key]==archived[key],"Archived audio receipt mismatch: "+key)
    need(verified["runtime_certified"] is False and archived["runtime_certified"] is False,
         "Unexpected audio runtime certification")
    with zipfile.ZipFile(io.BytesIO(data["unsigned"])) as aab, zipfile.ZipFile(io.BytesIO(data["apk"])) as apk:
        expected=set()
        serialized={}
        for name,clip in verified["clips"].items():
            for path in (clip["target"],f"assets/assets/audio/v1/{name}.wav.import"):
                member="installTime/"+path
                need(aab.read(member)==apk.read(path),"AAB/APK audio bytes differ: "+path)
                expected.add(member)
            serialized[name]={"sample":normalized_sample(apk.read(clip["target"])),
                              "import":normalized_import(apk.read(f"assets/assets/audio/v1/{name}.wav.import"))}
        actual={n for n in aab.namelist() if
                (n.startswith("installTime/assets/assets/audio/v1/") and n.endswith(".wav.import")) or
                (n.startswith("installTime/assets/.godot/imported/") and n.endswith(".sample"))}
        need(actual==expected,"Unexpected AAB audio inventory")
    return verified,serialized


def compare_audio(previous,back):
    """Byte-different RSRC containers are permitted only after pinned PCM proof."""
    need(previous["source_wav_head"]==back["source_wav_head"]==audio_package.SOURCE_HEAD,
         "Wrong audio source revision")
    a,b=previous["clips"],back["clips"]
    need(set(a)==set(b)==set(audio_package.EXPECTED),"Audio inventory mismatch")
    regenerated=[]
    for name,(frames,blob) in audio_package.EXPECTED.items():
        before,after=a[name],b[name]
        fields={"target","frames","sample_rate","channels","bits","source_wav_git_blob","pcm_sha256","resource_sha256"}
        need(set(before)==set(after)==fields,"Unexpected audio receipt fields")
        for clip in (before,after):
            need((clip["frames"],clip["source_wav_git_blob"],clip["sample_rate"],clip["channels"],clip["bits"])==
                 (frames,blob,audio_package.RATE,1,16),"Audio format/source mismatch: "+name)
            for key in ("pcm_sha256","resource_sha256"):
                need(len(clip[key])==64 and all(c in "0123456789abcdef" for c in clip[key]),"Invalid audio hash")
        need({k:v for k,v in before.items() if k!="resource_sha256"}==
             {k:v for k,v in after.items() if k!="resource_sha256"},"Audio PCM or metadata changed: "+name)
        if before["resource_sha256"]!=after["resource_sha256"]:
            regenerated.append(name)
    need(len(regenerated)==12,"Unexpected archived regenerated audio count")
    return {"scope":"decoded pinned PCM and exact AAB/universal remap parity only",
            "clips_verified":len(a),"pcm_identical":True,"audio_containers_regenerated":sorted(regenerated),
            "runtime_certified":False}


def read_archive(path,role):
    with path.open("rb") as f:need(hashlib.file_digest(f,"sha256").hexdigest()==PINS[role]["zip"],"Wrong outer archive")
    with zipfile.ZipFile(path) as z:
        checked_entries(z)
        need(z.testzip() is None,"Outer CRC failure")
        need(z.read("source_commit.txt").decode().strip()==PINS[role]["head"],"Wrong build commit")
        data={k:z.read(n) for k,n in NAMES.items()}
        for k,b in data.items():need(sha(b)==PINS[role][k],"Wrong nested "+k+" SHA")
        manifest=z.read("bundle-manifest.xml")
        if role=="back":
            need(sha(z.read("back-bridge.java"))==PATCHED,"Wrong Java bridge")
            verify_back_tree(z.read("apk-manifest.txt").decode())
        for b in data.values():
            with zipfile.ZipFile(io.BytesIO(b)) as inner:
                checked_entries(inner);need(inner.testzip() is None,"Nested CRC failure")
        archived_audio=json.loads(z.read("audio.json"))
    return data,manifest,archived_audio

def inspect(previous,back):
    a,old_manifest,old_audio=read_archive(previous,"previous")
    b,new_manifest,new_audio=read_archive(back,"back")
    compare_manifest(old_manifest,new_manifest)
    with zipfile.ZipFile(io.BytesIO(a["unsigned"])) as old,zipfile.ZipFile(io.BytesIO(b["unsigned"])) as new:
        delta=compare(inventory(old),inventory(new))
    need(delta["paths"]==1439 and delta["game_assets"]==1326 and delta["game_assets_regenerated"]==600,
         "Unexpected exact archived counts")
    previous_audio,previous_serialized=verify_audio(a,old_audio)
    back_audio,back_serialized=verify_audio(b,new_audio)
    audio=compare_audio(previous_audio,back_audio)
    audio["serialized_resource_parity"]=compare_serialization(previous_serialized,back_serialized)
    results={}
    for role,data in (("previous",a),("back",b)):
        streams={k:io.BytesIO(v) for k,v in data.items()}
        result=audit(streams["unsigned"],streams["signed"],streams["apk"],NATIVE)
        parity=universal_asset_parity(streams["unsigned"],streams["apk"])
        need(parity["universal_assets_verified"]==1328 and not parity["ci_receipt_present"],"Wrong universal content")
        need(len(parity["baseline_profile_relocations"])==2,"Unexpected baseline profile relocation")
        results[role]={"payload":result,"universal":parity}
    return {"scope":"exact_archived_back_composition_payload_delta_only","input_pins":PINS,"delta":delta,
            "archive_replay":results,"audio_pcm":audio,"launcher_manifest_only_delta":True,"java_source_sha256":PATCHED,
            "runtime_certified":False,"production_approved":False,
            "limits":["Regenerated resources and baseline profiles are not proven semantically equivalent.",
                      "DEX code comparison and cryptographic signature verification are separate gates."]}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("previous","back","out"):p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    try:
        result=inspect(a.previous,a.back)
        with a.out.open("x",encoding="utf-8") as f:json.dump(result,f,indent=2);f.write("\n")
        print("PASS exact previous/Back payload delta, signing coverage and universal profile relocation")
    except (OSError,ValueError,KeyError,zipfile.BadZipFile) as e:p.exit(1,"Archived payload audit blocked: "+str(e)+"\n")
if __name__=="__main__":main()
,b'uid="NORMALIZED"',data)
    need(count==1,"Missing or ambiguous audio import UID")
    return sha(normalized)


def compare_serialization(previous,back):
    need(set(previous)==set(back)==set(audio_package.EXPECTED),"Serialization inventory mismatch")
    need(previous==back,"Audio resource differs outside generated identifiers")
    return {"resources_normalized_identical":len(previous),
            "remaps_normalized_identical":len(previous),
            "normalization":"only internal RSRC identifier and import UID; all other bytes retained"}


def verify_audio(data, archived):
    """Decode real universal APK and bind all 12 audio remaps/samples to AAB bytes."""
    with tempfile.TemporaryDirectory(prefix="tarvoka-pcm-") as tmp:
        apk_path=Path(tmp)/"universal.apk"
        apk_path.write_bytes(data["apk"])
        verified=audio_package.inspect(apk_path, require_credits=True)
    for key in ("source_wav_head","apk_sha256","archive_entries","clips","scripts",
                "credits_required","project_autoload_verified","main_audio_bridge_path_present"):
        need(verified[key]==archived[key],"Archived audio receipt mismatch: "+key)
    need(verified["runtime_certified"] is False and archived["runtime_certified"] is False,
         "Unexpected audio runtime certification")
    with zipfile.ZipFile(io.BytesIO(data["unsigned"])) as aab, zipfile.ZipFile(io.BytesIO(data["apk"])) as apk:
        expected=set()
        for name,clip in verified["clips"].items():
            for path in (clip["target"],f"assets/assets/audio/v1/{name}.wav.import"):
                member="installTime/"+path
                need(aab.read(member)==apk.read(path),"AAB/APK audio bytes differ: "+path)
                expected.add(member)
        actual={n for n in aab.namelist() if
                (n.startswith("installTime/assets/assets/audio/v1/") and n.endswith(".wav.import")) or
                (n.startswith("installTime/assets/.godot/imported/") and n.endswith(".sample"))}
        need(actual==expected,"Unexpected AAB audio inventory")
    return verified


def compare_audio(previous,back):
    """Byte-different RSRC containers are permitted only after pinned PCM proof."""
    need(previous["source_wav_head"]==back["source_wav_head"]==audio_package.SOURCE_HEAD,
         "Wrong audio source revision")
    a,b=previous["clips"],back["clips"]
    need(set(a)==set(b)==set(audio_package.EXPECTED),"Audio inventory mismatch")
    regenerated=[]
    for name,(frames,blob) in audio_package.EXPECTED.items():
        before,after=a[name],b[name]
        fields={"target","frames","sample_rate","channels","bits","source_wav_git_blob","pcm_sha256","resource_sha256"}
        need(set(before)==set(after)==fields,"Unexpected audio receipt fields")
        for clip in (before,after):
            need((clip["frames"],clip["source_wav_git_blob"],clip["sample_rate"],clip["channels"],clip["bits"])==
                 (frames,blob,audio_package.RATE,1,16),"Audio format/source mismatch: "+name)
            for key in ("pcm_sha256","resource_sha256"):
                need(len(clip[key])==64 and all(c in "0123456789abcdef" for c in clip[key]),"Invalid audio hash")
        need({k:v for k,v in before.items() if k!="resource_sha256"}==
             {k:v for k,v in after.items() if k!="resource_sha256"},"Audio PCM or metadata changed: "+name)
        if before["resource_sha256"]!=after["resource_sha256"]:
            regenerated.append(name)
    need(len(regenerated)==12,"Unexpected archived regenerated audio count")
    return {"scope":"decoded pinned PCM and exact AAB/universal remap parity only",
            "clips_verified":len(a),"pcm_identical":True,"audio_containers_regenerated":sorted(regenerated),
            "runtime_certified":False}


def read_archive(path,role):
    with path.open("rb") as f:need(hashlib.file_digest(f,"sha256").hexdigest()==PINS[role]["zip"],"Wrong outer archive")
    with zipfile.ZipFile(path) as z:
        checked_entries(z)
        need(z.testzip() is None,"Outer CRC failure")
        need(z.read("source_commit.txt").decode().strip()==PINS[role]["head"],"Wrong build commit")
        data={k:z.read(n) for k,n in NAMES.items()}
        for k,b in data.items():need(sha(b)==PINS[role][k],"Wrong nested "+k+" SHA")
        manifest=z.read("bundle-manifest.xml")
        if role=="back":
            need(sha(z.read("back-bridge.java"))==PATCHED,"Wrong Java bridge")
            verify_back_tree(z.read("apk-manifest.txt").decode())
        for b in data.values():
            with zipfile.ZipFile(io.BytesIO(b)) as inner:
                checked_entries(inner);need(inner.testzip() is None,"Nested CRC failure")
        archived_audio=json.loads(z.read("audio.json"))
    return data,manifest,archived_audio

def inspect(previous,back):
    a,old_manifest,old_audio=read_archive(previous,"previous")
    b,new_manifest,new_audio=read_archive(back,"back")
    compare_manifest(old_manifest,new_manifest)
    with zipfile.ZipFile(io.BytesIO(a["unsigned"])) as old,zipfile.ZipFile(io.BytesIO(b["unsigned"])) as new:
        delta=compare(inventory(old),inventory(new))
    need(delta["paths"]==1439 and delta["game_assets"]==1326 and delta["game_assets_regenerated"]==600,
         "Unexpected exact archived counts")
    audio=compare_audio(verify_audio(a,old_audio),verify_audio(b,new_audio))
    results={}
    for role,data in (("previous",a),("back",b)):
        streams={k:io.BytesIO(v) for k,v in data.items()}
        result=audit(streams["unsigned"],streams["signed"],streams["apk"],NATIVE)
        parity=universal_asset_parity(streams["unsigned"],streams["apk"])
        need(parity["universal_assets_verified"]==1328 and not parity["ci_receipt_present"],"Wrong universal content")
        need(len(parity["baseline_profile_relocations"])==2,"Unexpected baseline profile relocation")
        results[role]={"payload":result,"universal":parity}
    return {"scope":"exact_archived_back_composition_payload_delta_only","input_pins":PINS,"delta":delta,
            "archive_replay":results,"audio_pcm":audio,"launcher_manifest_only_delta":True,"java_source_sha256":PATCHED,
            "runtime_certified":False,"production_approved":False,
            "limits":["Regenerated resources and baseline profiles are not proven semantically equivalent.",
                      "DEX code comparison and cryptographic signature verification are separate gates."]}

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("previous","back","out"):p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    try:
        result=inspect(a.previous,a.back)
        with a.out.open("x",encoding="utf-8") as f:json.dump(result,f,indent=2);f.write("\n")
        print("PASS exact previous/Back payload delta, signing coverage and universal profile relocation")
    except (OSError,ValueError,KeyError,zipfile.BadZipFile) as e:p.exit(1,"Archived payload audit blocked: "+str(e)+"\n")
if __name__=="__main__":main()
