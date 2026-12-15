#!/usr/bin/env python3
"""Independently replay exact 64-suite API36 combined native evidence.
Reuses the measured PCM and Git tree reconstruction from the existing SFX replay.
No Android, physical listening, artistic approval or release certification.
"""
import argparse
import hashlib
import io
import json
import math
from pathlib import Path, PurePosixPath
import re
import struct
import tarfile
import wave
import zipfile

from verify_ost43_expanded_evidence import validate_routes

PREFIX = "ost43-combined-evidence/"
SOURCE = "9ddd8df5aa44e9b1e0b61184b614021f049a6400"
TREE = "29b23bf7a6f117dbec31eb6a4c31a7a426f4bedd"
PLAN_BLOB = "0934804c8d8681c1741e7ee936026be394f0a250"
MASTER_BLOB = "372a1bd6ffa0274f5c124f9094ff075e30e78826"
MUSIC = "assets/audio/music/"
PCM = "d134a4239abe4e5b492a7aff60477e6e217922d1cef777346f23a24083ad8661"
WINDOWS = ("idle", "single_tank", "eight_explosion_default", "eight_explosion_max",
           "eight_tank_max", "eight_cannon_max_request", "two_pools_tank",
           "staggered_explosion", "mixed_with_rain", "muted", "restored_idle")


def require(ok, message):
    if not ok:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def stream_digest(stream):
    h = hashlib.sha256()
    for chunk in iter(lambda: stream.read(1024 * 1024), b""):
        h.update(chunk)
    return h.hexdigest()


def git_hash(kind, data):
    return hashlib.sha1(f'{kind} {len(data)}\0'.encode() + data).hexdigest()


def tree_hash(files):
    """Rebuild Git tree ordering and mode bytes from regular file blobs."""
    nodes = {'': {}}
    for path, (mode, blob) in files.items():
        parts = path.split('/')
        parent = ''
        for part in parts[:-1]:
            child = parent + '/' + part if parent else part
            entry = ('40000', child)
            require(nodes[parent].get(part, entry) == entry, 'file/directory collision')
            nodes[parent][part] = entry
            nodes.setdefault(child, {})
            parent = child
        require(parts[-1] not in nodes[parent], 'duplicate tree entry')
        nodes[parent][parts[-1]] = (mode, blob)
    def encode(parent):
        rows = nodes[parent]
        data = bytearray()
        for name, (mode, obj) in sorted(rows.items(), key=lambda item: (item[0] + ('/' if item[1][0] == '40000' else '')).encode('utf-8')):
            sha = encode(obj) if mode == '40000' else obj
            data.extend(mode.encode() + b' ' + name.encode('utf-8') + b'\0' + bytes.fromhex(sha))
        return git_hash('tree', bytes(data))
    return encode('')


def inspect_source(stream, source, expected_tree):
    files, music, tracked, reference, seen, manifest = {}, {}, None, None, set(), None
    total = 0
    with tarfile.open(fileobj=stream, mode='r|') as tar:
        for member in tar:
            name = member.name
            p = PurePosixPath(name)
            require(not p.is_absolute() and '..' not in p.parts and str(p) == name and name not in seen, 'unsafe or duplicate tar path')
            seen.add(name)
            if member.isdir():
                continue
            require(member.isfile() and 0 <= member.size <= 128 * 1024**2, 'unsupported source member: ' + name)
            total += member.size
            require(total <= 1024**3 and len(files) < 20000, 'source size limit')
            data = tar.extractfile(member).read()
            require(len(data) == member.size, 'truncated source member')
            mode = '100755' if member.mode & 0o111 else '100644'
            files[name] = (mode, git_hash('blob', data))
            if name.startswith(MUSIC) and name.endswith('.ogg'):
                music[name] = {'sha256': digest(data), 'bytes': len(data)}
            elif name == MUSIC+'soundtrack_manifest.json':
                manifest = json.loads(data)
            elif name == 'docs/OST43_MASTERS.sha256':
                tracked = data
            elif name == 'docs/sfx_pcm_v32_reference.json':
                reference = json.loads(data)
        require(tar.pax_headers.get('comment') == source, 'wrong git archive commit')
    actual_tree = tree_hash(files)
    require(actual_tree == expected_tree, 'source Git tree mismatch')
    require(tracked is not None and git_hash('blob', tracked) == MASTER_BLOB, 'master checksum blob mismatch')
    masters = {}
    for line in tracked.decode().splitlines():
        match = re.fullmatch(r'([0-9a-f]{64})  (assets/audio/music/[a-z0-9_]+\.ogg)', line)
        require(match is not None, 'invalid original master row')
        sha, name = match.groups()
        require(name not in masters, 'duplicate original master')
        masters[name] = sha
    require(len(masters) == 43 and masters == {n: v['sha256'] for n, v in music.items()}, 'original audio bytes mismatch')
    require(reference is not None and reference['identity_sha256'] == PCM, 'source PCM reference mismatch')
    require(manifest is not None and len(manifest['tracks']) == 43, 'missing soundtrack manifest')
    by_id = {row['id']:row for row in manifest['tracks']}
    require(len(by_id)==43 and {MUSIC+n+'.ogg':{k:r[k] for k in ('sha256','bytes')} for n,r in by_id.items()}==music,'source manifest identities differ')
    return files, music, reference, actual_tree, by_id


def validate_suite_inventory(read, lines, names, expected_mode, expected_plan=None):
    counts = {"final-native": 64}
    require(expected_mode in counts, "unsupported scope")
    require(lines("scope.txt") == ["ORIGINALS_ONLY; mode=" + expected_mode + "; Linux Dummy audio; no Android, Web or release approval"], "wrong scope")
    if expected_mode == "final-native":
        require(expected_plan is not None, "independent final suite plan required")
    if expected_plan is not None:
        require(read("planned_extended.tsv") == expected_plan, "suite plan differs from independent reference")
    plan = [row.split("\t") for row in lines("planned_extended.tsv")]
    require(all(3 <= len(r) <= 5 and r[1] in ("display", "headless") and all(r) for r in plan), "invalid plan row")
    planned = [r[0] for r in plan]
    rows = [row.split("\t") for row in lines("suite_results.tsv")]
    require(len(planned) == len(set(planned)) == len(rows) == counts[expected_mode], "incomplete suite inventory")
    require(all(len(r) == 3 and re.fullmatch(r"test_[a-z0-9_]+", r[0]) and r[1].isdigit() for r in rows), "invalid suite row")
    require([r[0] for r in rows] == planned == lines("attempted_suites.txt"), "attempted inventory mismatch")
    passed = [r[0] for r in rows if r[1:] == ["0", "pass"]]
    require(all(r[2] != "pass" or r[1] == "0" for r in rows), "invalid pass status")
    require(passed == lines("completed_suites.txt"), "completed inventory mismatch")
    success = len(passed) == len(rows)
    status = lines("status.txt")
    require(status == ["PASS_FOCUSED_LINUX_NATIVE_ONLY"] if success else len(status) == 1 and status[0].startswith("FAIL_OR_INCOMPLETE"), "contradictory final status")
    require(all(PREFIX + name + ".log" in names for name in planned), "missing suite log")
    if expected_mode == "final-native":
        diagnostic = re.compile(r"SCRIPT ERROR:|(^|\s)ERROR:|Parse Error:|Import failed|Assertion failed|ObjectDB instances leaked|resources still in use at exit")
        for name, _, marker, *extras in plan:
            pattern = re.compile(marker)
            if name not in passed:
                continue
            log = lines(name + ".log")
            require(not any(diagnostic.search(line) for line in log), "rejected diagnostic in passed suite: " + name)
            require(any(pattern.search(line) for line in log), "missing primary marker in passed suite: " + name)
            require(all(extra in log for extra in extras), "missing supplementary marker in passed suite: " + name)
    return rows, passed, success


def replay(path, expected_sha, expected_plan):
    expected_source, expected_mode = SOURCE, "final-native"
    require(re.fullmatch(r"[0-9a-f]{64}", expected_sha) is not None, "invalid archive digest")
    require(git_hash("blob", expected_plan)==PLAN_BLOB, "independent plan blob differs")
    with path.open("rb") as f:
        require(stream_digest(f) == expected_sha, "archive digest mismatch")
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), "duplicate ZIP path")
        require(all(chr(92) not in n and all(p not in ("",".","..") for p in n.split("/")) for n in names), "noncanonical ZIP path")
        require(sum(i.file_size for i in z.infolist()) <= 1024**3, "oversized archive")
        read = lambda n: z.read(PREFIX + n)
        lines = lambda n: read(n).decode("utf-8").splitlines()
        require(lines("source_commit.txt") == [expected_source], "wrong source")
        require(z.read("ost43-combined-preflight/runtime.txt").decode().splitlines()==[SOURCE,TREE], "wrong preflight source/tree")
        require(lines("engine_version.txt")==["4.3.stable.official.77dcf97d8"],"wrong engine")
        hashes = {}
        for line in lines("SHA256SUMS"):
            match = re.fullmatch(r"([0-9a-f]{64})  \./([A-Za-z0-9_.-]+)", line)
            require(match is not None, "invalid manifest row")
            value, name = match.groups()
            require(name not in hashes and name != "SHA256SUMS", "duplicate manifest path")
            with z.open(PREFIX + name) as f:
                require(stream_digest(f) == value, "evidence digest mismatch: " + name)
            hashes[name] = value
        require(set(PREFIX + n for n in hashes) | {PREFIX + "SHA256SUMS"} == {n for n in names if n.startswith(PREFIX)}, "unhashed evidence path")
        rows, passed, success = validate_suite_inventory(read, lines, names, expected_mode, expected_plan)
        require(success, "combined native gate did not pass")
        diagnostic = re.compile(r"SCRIPT ERROR:|(^|\s)ERROR:|Parse Error:|Import failed|Assertion failed|ObjectDB instances leaked|resources still in use at exit")
        for log in ("import.log","bake.log"):
            require(not any(diagnostic.search(line) for line in lines(log)), "rejected diagnostic in "+log)
        require("PASS SFX baked resources: 67 cues, 18 loops, 3352912 PCM bytes" in lines("bake.log"), "missing bake marker")
        for name, marker in {
            "test_ost43_battle_session_routing":"OST43 BATTLE SESSION: checks=53 failures=0",
            "test_ost43_prologue_route_races":"OST43 PROLOGUE ROUTE: checks=17 failures=0",
            "test_sfx_unified_actual_main":"Unified actual Main: checks=47 failures=0",
        }.items():
            require(lines(name+".log").count(marker)==1,"exact check count mismatch: "+name)
        with z.open(PREFIX+"source.tar") as stream:
            source_files,music,reference,actual_tree,manifest = inspect_source(stream,SOURCE,TREE)
        masters = json.loads(read("masters.json"))
        require(len(masters["tracks"])==masters["count"]==43 and len({r["id"] for r in masters["tracks"]})==43,"master receipt inventory mismatch")
        require({MUSIC+r["id"]+".ogg":{k:r[k] for k in ("sha256","bytes")} for r in masters["tracks"]}==music,"master receipt does not match pinned source")
        require(masters["bytes"]==sum(r["bytes"] for r in music.values()),"master receipt bytes mismatch")
        receipt = json.loads(read("extended-pcm-identity.json"))
        bank = json.loads(read("sfx-manifest.json"))
        raw, wavs, seen = {}, {}, set()
        routes = None
        with z.open(PREFIX + "extended-raw-evidence.tar") as f, tarfile.open(fileobj=f, mode="r|") as t:
            for member in t:
                name = member.name
                if not member.isfile():
                    continue
                if name=="build/qa/ost43-campaign-routes/routes.json":
                    require(routes is None and 0<member.size<=128*1024,"duplicate or oversized route evidence")
                    routes=json.loads(t.extractfile(member).read())
                    continue
                wanted_wav = re.fullmatch(r"qa_sfx_wavs/([a-z0-9_]+)\.wav", name)
                wanted_raw = re.fullmatch(r"receipts/headroom_(\w+)\.f32le", name)
                if not (wanted_wav or wanted_raw or name == "receipts/headroom-independent.json"):
                    continue
                require(name not in seen and 0 < member.size <= 4*1024**2, "duplicate or oversized sample: " + name)
                seen.add(name)
                data = t.extractfile(member).read()
                if wanted_wav:
                    with wave.open(io.BytesIO(data)) as w:
                        require((w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getcomptype()) == (1,2,22050,"NONE"), "wrong PCM format")
                        pcm = w.readframes(w.getnframes())
                        require(len(pcm) == 2*w.getnframes() and len(pcm)>0, "truncated WAV")
                    wavs[wanted_wav[1]] = {"bytes":len(pcm), "pcm_sha256":digest(pcm)}
                else:
                    raw[name] = data
        require(routes is not None,"missing actual campaign route evidence")
        distinct = validate_routes(routes,manifest,SOURCE)
        identity = digest(json.dumps(wavs, sort_keys=True, separators=(",", ":")).encode())
        require(len(wavs) == 67 and sum(r["bytes"] for r in wavs.values()) == 3352912 and identity == PCM, "V32 PCM mismatch")
        require(wavs == receipt["cues"] and receipt["identity_sha256"] == PCM, "PCM receipt mismatch")
        require(set(bank["cues"]) == set(wavs) and all({k:row[k] for k in ("bytes","pcm_sha256")} == wavs[n] for n,row in bank["cues"].items()), "baked PCM mismatch")
        require(bank["loops"] == sum(row["loop"] for row in bank["cues"].values()) == 18, "loop count mismatch")
        require(sorted(n for n,r in bank["cues"].items() if r["loop"] is True)==sorted(reference["loop_cues"]),"source loop identities differ")
        report = json.loads(raw.pop("receipts/headroom-independent.json"))
        require([r["name"] for r in report["windows"]] == list(WINDOWS), "headroom window inventory mismatch")
        require(set(raw) == {"receipts/headroom_"+n+".f32le" for n in WINDOWS}, "raw capture inventory mismatch")
        peaks, frames = {}, 0
        for row in report["windows"]:
            n = row["name"]
            data = raw["receipts/headroom_"+n+".f32le"]
            require(len(data)==row["frames"]*8 and len(data)>0 and digest(data)==row["sha256"], "raw capture identity mismatch: "+n)
            values = [v for pair in struct.iter_unpack("<ff",data) for v in pair]
            require(all(math.isfinite(v) for v in values), "nonfinite capture: "+n)
            peak = max(map(abs,values)); rms = math.sqrt(math.fsum(v*v for v in values)/len(values))
            require(math.isclose(peak,row["peak"],abs_tol=1e-7) and math.isclose(rms,row["rms"],abs_tol=1e-7), "capture statistics mismatch: "+n)
            require(peak<=.90 and (peak<=.0001 if n in ("idle","muted","restored_idle") else peak>=.01 and rms>=.0003), "headroom or signal failure: "+n)
            peaks[n]=peak; frames+=row["frames"]
        return {"source":expected_source,"tree":actual_tree,"source_files":len(source_files),"original_tracks":43,"campaign_checks":728,"campaign_scenes":50,"distinct_campaign_scores":distinct,"battle_session_checks":53,"archive_sha256":expected_sha,"verified_files":len(hashes),"attempted":len(rows),"passed":len(passed),"failed":[r for r in rows if r[2]!="pass"],"native_pass":success,"pcm_identity":identity,"capture_frames":frames,"capture_peaks":peaks,"mode":expected_mode,"scope":"native Linux digital evidence only"}


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("archive",type=Path)
    p.add_argument("--sha256",required=True)
    p.add_argument("--plan",type=Path,default=Path(__file__).with_name("ost43_api36_combined_suites.tsv"))
    p.add_argument("--receipt",type=Path,required=True)
    args=p.parse_args()
    require(not args.receipt.exists() and not args.receipt.is_symlink(),"receipt must be a new file")
    result=replay(args.archive,args.sha256,args.plan.read_bytes())
    with args.receipt.open("x",encoding="utf-8") as f:
        f.write(json.dumps(result,indent=2,sort_keys=True)+"\n")
    print("PASS exact API36 combined archive: 64 native suites, 43 originals, 50 chapters, 67 PCM cues")
