#!/usr/bin/env python3
"""Inventory capability references in an immutable tracked Godot checkout.

Heuristic source review, not reachability analysis, exported bytecode proof,
data-safety declaration or a claim of no data collection. No source excerpts
or literal URLs are emitted. Development/test paths are labelled separately.
"""
import argparse
from collections import Counter
import fnmatch
import hashlib
import json
from pathlib import Path
import re
import subprocess

TEXT = {".gd", ".cs", ".java", ".kt", ".tscn", ".tres", ".gdextension", ".gdns", ".gdnlib", ".godot", ".cfg"}
BINARY = {".aar", ".jar", ".so", ".dex", ".dll", ".dylib", ".pck"}
PATTERNS = {
    "external_file_or_uri_open": r"\b(?:shell_open|shell_show_in_file_manager|openURI|FileProvider|getUriForFile|FLAG_GRANT_READ_URI_PERMISSION)\b",
    "network": r"\b(?:HTTPRequest|HTTPClient|WebSocketPeer|WebSocketMultiplayerPeer|TCPServer|StreamPeerTCP|PacketPeerUDP|UDPServer|ENetMultiplayerPeer|WebRTCPeerConnection|WebRTCMultiplayerPeer|MultiplayerAPI|MultiplayerPeer|XMLHttpRequest|HttpClient|OkHttpClient|InetAddress)\b",
    "native_or_plugin_bridge": r"\b(?:JavaClassWrapper|JavaScriptBridge|JNIEnv|GodotPlugin|GDExtension|Engine\s*\.\s*get_singleton|load_library)\b",
    "external_process": r"\b(?:OS\s*\.\s*(?:execute|create_process|create_instance)|ProcessBuilder|Runtime\s*\.\s*getRuntime)\b",
    "local_storage": r"\b(?:FileAccess|DirAccess|ConfigFile|ResourceSaver|save_game|get_user_data_dir)\b",
    "device_identifiers": r"\b(?:get_unique_id|get_mac_address|get_device_id|ANDROID_ID|AdvertisingIdClient|TelephonyManager|Settings\s*\.\s*Secure)\b",
    "analytics_or_ads_sdk": r"\b(?:FirebaseAnalytics|FirebaseCrashlytics|Crashlytics|AdMob|MobileAds|AdView|FacebookSdk|Amplitude|Mixpanel|Adjust|AppsFlyer)\b",
}
REGEX = {k:re.compile(v) for k,v in PATTERNS.items()}
LITERAL = {
    "file_uri_literal": re.compile(r"(?:file://|user://|content://)"),
    "network_uri_literal": re.compile(r"(?:https?|wss?)://",re.I),
    "dynamic_capability_name": re.compile(r"^(?:shell_open|shell_show_in_file_manager|request|connect_to_host|get_unique_id|execute|create_process)$"),
}
MAX_TEXT = 16 * 1024 * 1024


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for b in iter(lambda:f.read(1024*1024),b""):
            h.update(b)
    return h.hexdigest()


def lex(text, gd):
    """Mask comments and string bodies, retaining line numbers and string loci."""
    out, strings, i, line = [], [], 0, 1
    n = len(text)
    while i<n:
        c = text[i]
        comment = c == "#" if gd else text.startswith("//",i)
        if comment:
            j=text.find("\n",i)
            if j<0:j=n
            out.append(" "*(j-i));i=j;continue
        if not gd and text.startswith("/*",i):
            j=text.find("*/",i+2)
            require(j>=0,"Unterminated block comment")
            j+=2; chunk=text[i:j]
            out.append("".join("\n" if x=="\n" else " " for x in chunk))
            line+=chunk.count("\n");i=j;continue
        if c in ("'",'"'):
            q=c*3 if text.startswith(c*3,i) else c
            j=i+len(q); start=line
            while j<n and not text.startswith(q,j):
                if text[j]=="\\" and j+1<n:j+=2
                else:j+=1
            require(j<n,"Unterminated source string")
            end=j+len(q);chunk=text[i:end]
            strings.append((start,text[i+len(q):j]))
            out.append("".join("\n" if x=="\n" else " " for x in chunk))
            line+=chunk.count("\n");i=end;continue
        out.append(c)
        if c=="\n":line+=1
        i+=1
    return "".join(out),strings


def findings(text, suffix):
    # GDScript/config/scene syntax uses # or ; comments; keep semicolon
    # comment-only config lines out of the scan without changing line numbers.
    if suffix in (".cfg",".godot",".tscn",".tres"):
        text=re.sub(r"(?m)^[ \t]*;[^\n]*",lambda m:" "*len(m[0]),text)
    code,strings=lex(text,suffix not in (".cs",".java",".kt"))
    hits=set()
    for kind,rx in REGEX.items():
        for m in rx.finditer(code):
            hits.add((kind,code.count("\n",0,m.start())+1,"code_token"))
    for line,value in strings:
        for kind,rx in LITERAL.items():
            if rx.search(value):hits.add((kind,line,"literal_reference"))
    return [{"kind":k,"line":n,"evidence":e} for k,n,e in sorted(hits,key=lambda x:(x[1],x[0],x[2]))]


def scope(path, exclusions):
    if path.startswith(("tests/","tools/")):return "development_path"
    if any(fnmatch.fnmatchcase(path,g) for g in exclusions):return "direct_exclusion_pattern"
    return "runtime_candidate_path"


# Only explicit authoring controls, not models, materials or terrain helpers.
PREVIEW_CANDIDATES = (
    "scripts/ui/M03StudioControlsV1.gd",
    "scripts/ui/M03StudioFrameV1.gd",
    "scripts/ui/M07StudioControlsV1.gd",
    "scripts/ui/M07StudioFrameV16.gd",
    "scripts/ui/G13InspectionStudio.gd",
    "scripts/ui/AttackHelicopterNightStudioV144.gd",
)


def preview_exclusion_review(root, files, exclusions, candidates=PREVIEW_CANDIDATES):
    """Conservative textual reference review, not an export/reachability proof.

    A source that is merely labelled a development path is NOT automatically
    excluded: Godot all_resources can package tools, as a real AAB demonstrated.
    """
    require(len(candidates)==len(set(candidates)) and set(candidates)<=set(files),
            "Missing or duplicate preview candidates")
    refs={n:[] for n in candidates}
    tokens={}
    for n in candidates:
        source=(root/n).read_text(encoding="utf-8")
        classes=re.findall(r"(?m)^\s*class_name\s+([A-Za-z_]\w*)",source)
        require(len(classes)==1,"Expected preview class identity "+n)
        stem=Path(n).stem
        tokens[n]=re.compile(r"(?<![A-Za-z0-9_])(?:"+re.escape(stem)+"|"+re.escape(classes[0])+r")(?![A-Za-z0-9_])")
    binary_sources=[]
    for name in sorted(files):
        p=root/name
        suffix=p.suffix.lower()
        if suffix in (".scn",".res"):
            binary_sources.append(name)
            continue
        if suffix not in TEXT:
            continue
        src=p.read_text(encoding="utf-8")
        # Ignore only the exclusion-list declaration itself, not other
        # references in the preset or project. Keep comments conservatively.
        if name=="export_presets.cfg":
            src=re.sub(r"(?m)^exclude_filter=[^\n]*",lambda m:" "*len(m[0]),src)
        existing_exclusion=any(fnmatch.fnmatchcase(name,g) for g in exclusions)
        label=("candidate_group" if name in candidates else
               "current_direct_exclusion" if existing_exclusion else "not_directly_excluded")
        for candidate,rx in tokens.items():
            if name==candidate:
                continue
            for line in sorted({src.count("\n",0,m.start())+1 for m in rx.finditer(src)}):
                refs[candidate].append({"source":name,"line":line,"classification":label})
    rows=[]
    for candidate in candidates:
        hits=refs[candidate]
        blocks=[x for x in hits if x["classification"]=="not_directly_excluded"]
        rows.append({"path":candidate,"references":hits,"blockers":blocks,
                     "no_unexcluded_text_reference":not blocks})
    return {"candidates":rows,"unparsed_binary_resource_paths":binary_sources,
            "all_text_reference_checks_clear":all(x["no_unexcluded_text_reference"] for x in rows),
            "export_exclusion_approved":False,
            "limits":["Conservative text token/class scan; dynamic resource paths and binary resources may be missed.",
                      "Existing filter matches are approximate and must be verified in an actual exported APK.",
                      "Never exclude a model or shared terrain helper based only on its name."]}


def inventory(root):
    git=lambda *args: subprocess.check_output(["git","-C",str(root),*args])
    head=git("rev-parse","HEAD").decode().strip()
    require(not git("status","--porcelain","--untracked-files=no"),"Tracked checkout changed")
    preset=(root/"export_presets.cfg").read_text()
    m=re.findall(r'^exclude_filter="([^"]*)"$',preset,re.M)
    require(len(m)==1,"Expected one export exclusion filter")
    exclusions=[p.strip() for p in m[0].split(",") if p.strip()]
    files=git("ls-files","-z").decode().split("\0")
    files=[x for x in files if x]
    require(len(files)==len(set(files)),"Duplicate tracked paths")
    manifest, hits, binaries, errors=[],[],[],[]
    for name in sorted(files):
        p=root/name
        suffix=p.suffix.lower()
        if suffix not in TEXT|BINARY:continue
        label=scope(name,exclusions)
        require(p.is_file() and not p.is_symlink(),"Unexpected tracked source path "+name)
        row={"path":name,"scope":label,"sha256":sha(p),"bytes":p.stat().st_size}
        if suffix in BINARY:
            binaries.append(row);continue
        manifest.append(row)
        try:
            require(p.stat().st_size<=MAX_TEXT,"Text source exceeds size bound")
            src=p.read_text(encoding="utf-8")
            hits.extend(dict(path=name,scope=label,**r) for r in findings(src,suffix))
        except (UnicodeError,ValueError) as e:
            errors.append({"path":name,"error":str(e)})
    counts=Counter((r["scope"],r["kind"]) for r in hits)
    return {"scope":"tracked_source_capability_reference_inventory_only","source_commit":head,
            "scanned_text_files":len(manifest),"binary_inventory":binaries,"source_manifest":manifest,
            "findings":hits,"counts":[{"scope":s,"kind":k,"count":n} for (s,k),n in sorted(counts.items())],
            "scan_errors":errors,"complete_scan":not errors,
            "preview_exclusion_review":preview_exclusion_review(root,files,exclusions),
            "privacy_certified":False,"runtime_certified":False,"production_approved":False,
            "limits":["Token and literal matches do not prove reachability, data transmission or intent.",
                      "Development paths and direct exclusion glob matches are labels, not an exact export inventory.",
                      "No literal URLs or source excerpts emitted; dynamic calls and native engine internals can evade detection.",
                      "Use packaged manifest, actual code review and runtime behavior to complete data-safety assessment."]}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project",type=Path,required=True)
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    try:
        require(not a.out.exists() and not a.out.is_symlink(),"Output must be new")
        r=inventory(a.project)
        with a.out.open("x",encoding="utf-8") as f:
            json.dump(r,f,indent=2);f.write("\n")
        if not r["complete_scan"]:p.exit(1,"Review scan errors; no complete source inventory\n")
        print("PASS source inventory collected; manual privacy review required")
    except (OSError,ValueError,subprocess.SubprocessError) as e:
        p.exit(2,"Source inventory failed: "+str(e)+"\n")
if __name__=="__main__":main()
