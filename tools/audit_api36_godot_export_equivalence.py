#!/usr/bin/env python3
"""Exact archived Godot 4.3 export comparison, not general runtime equivalence.

Godot 4.3-stable sources verified through GitHub:
modules/gdscript/gdscript_tokenizer_buffer.cpp blob e53bc5bc41ae1526e571932c67da88948d543aaa
core/io/resource_uid.cpp blob c14121a53b3e92776b0280a9bdf069a17800847d
The GDScript writer leaves bytes [12:16] of the decompressed header unwritten,
and the reader skips them. See godotengine/godot#96854.
No source assets, archives or exports are modified.
"""
import argparse
import ctypes as C
import ctypes.util
import hashlib
import io
import json
import re
import struct
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

from audit_api36_back_payload_delta import (
    GAME, OUTSIDE, read_archive, normalized_sample, normalized_import, compare,
)
from audit_api36_bundle_payload import inventory
from prepare_android_api36_lab import need

CAP = 32 * 1024 * 1024
SCENE_MAGIC = b"RSRC" + struct.pack("<IIIII",0,0,4,3,6)
UID_CACHE = GAME + ".godot/uid_cache.bin"


def sha(data):
    return hashlib.sha256(data).hexdigest()


def decoder():
    lib = C.CDLL(ctypes.util.find_library("zstd") or "libzstd.so.1")
    lib.ZSTD_decompress.argtypes = [C.c_void_p,C.c_size_t,C.c_void_p,C.c_size_t]
    lib.ZSTD_decompress.restype = C.c_size_t
    lib.ZSTD_findFrameCompressedSize.argtypes = [C.c_void_p,C.c_size_t]
    lib.ZSTD_findFrameCompressedSize.restype = C.c_size_t
    lib.ZSTD_isError.argtypes = [C.c_size_t]
    lib.ZSTD_isError.restype = C.c_uint
    return lib


def gdc(data,lib):
    need(len(data)>=16 and data[:8]==b"GDSC"+struct.pack("<I",100),
         "Not pinned Godot 4.3 tokenizer version")
    size=struct.unpack_from("<I",data,8)[0]
    need(20<=size<=CAP and data[12:16]==b"\x28\xb5\x2f\xfd","Unsupported GDC frame")
    frame=data[12:]
    n=lib.ZSTD_findFrameCompressedSize(frame,len(frame))
    need(not lib.ZSTD_isError(n) and n==len(frame),"GDC trailing or invalid compressed frame")
    buf=C.create_string_buffer(size)
    result=lib.ZSTD_decompress(buf,size,frame,len(frame))
    need(not lib.ZSTD_isError(result) and result==size,"GDC decoded size mismatch")
    raw=buf.raw
    # Keep version, declared size, identifiers, constants, line counts and
    # every tokenizer payload byte. Only the upstream skipped u32 is masked.
    return data[:12]+raw[:12]+bytes(4)+raw[16:]


def scene(data):
    need(data.startswith(SCENE_MAGIC) and data.endswith(b"RSRC"),"Unsupported packed scene format")
    need(data[24:40].startswith(struct.pack("<I",12)+b"PackedScene\0"),"Wrong scene class")
    matches=list(re.finditer(rb"local://PackedScene_[a-z0-9]{5}\x00",data))
    need(len(matches)==1,"Missing or ambiguous packed scene ID")
    m=matches[0]
    need(m.start()>=4 and struct.unpack_from("<I",data,m.start()-4)[0]==len(m.group()),"Invalid packed scene ID length")
    # Mask exactly the generated five-character suffix, retaining all other bytes.
    a,b=m.end()-6,m.end()-1
    return data[:a]+bytes(5)+data[b:]


def uid_number(text):
    # Match Godot 4.3 ResourceUID::id_to_text canonical alphabet/base.
    need(re.fullmatch(r"[a-y0-8]+",text) is not None and text[0]!="a","Noncanonical UID text")
    v=0
    for c in text:
        v=v*34+(ord(c)-97 if c.isalpha() else ord(c)-48+25)
    need(0<v<2**63,"UID outside signed positive range")
    return v


def uid_cache(data):
    need(4<=len(data)<=CAP,"Invalid UID cache size")
    count=struct.unpack_from("<I",data)[0]
    need(count==26,"Unexpected UID cache count")
    offset=4; cache={}; ids=set()
    for _ in range(count):
        need(offset+12<=len(data),"Truncated UID cache header")
        uid,n=struct.unpack_from("<QI",data,offset);offset+=12
        need(0<uid<2**63 and uid not in ids and 0<n<=4096 and offset+n<=len(data),"Invalid UID record")
        path=data[offset:offset+n].decode("utf-8");offset+=n
        need(path.startswith("res://assets/") and path not in cache and
             all(s not in ("",".","..") for s in path[6:].split("/")),"Unsafe or duplicate UID path")
        cache[path]=uid;ids.add(uid)
    need(offset==len(data),"Trailing UID cache bytes")
    return cache


def verify_imports(z,names):
    cache=uid_cache(z.read(UID_CACHE))
    imports={}
    for n in names:
        data=z.read(n)
        m=re.findall(rb'(?m)^uid="uid://([a-z0-9]+)"$',data)
        need(len(m)==1,"Missing or ambiguous import UID")
        path="res://"+n[len(GAME):-7]
        need(cache.get(path)==uid_number(m[0].decode("ascii")),"Import UID/cache mismatch: "+path)
        imports[path]=normalized_import(data)
    need(set(imports)==set(cache),"Import/cache path inventory mismatch")
    return imports,cache


def inspect(previous,back):
    a,_,_=read_archive(previous,"previous")
    b,_,_=read_archive(back,"back")
    lib=decoder()
    with ZipFile(io.BytesIO(a["unsigned"])) as za, ZipFile(io.BytesIO(b["unsigned"])) as zb:
        old,new=inventory(za),inventory(zb)
        delta=compare(old,new)
        game={n for n in old if n.startswith(GAME)}
        changed={n for n in game if old[n]!=new[n]}
        groups=Counter(Path(n).suffix for n in changed)
        need(groups=={".gdc":509,".scn":52,".import":26,".sample":12,".bin":1}
             and UID_CACHE in changed,"Unexpected regenerated asset inventory")
        gdc_paths=sorted(n for n in game if n.endswith(".gdc"))
        need(len(gdc_paths)==582,"Unexpected script inventory")
        gdcs={}
        for n in gdc_paths:
            x,y=gdc(za.read(n),lib),gdc(zb.read(n),lib)
            need(x==y,"Script differs outside unused header bytes: "+n)
            gdcs[n]=sha(x)
        scenes={}
        for n in sorted(k for k in changed if k.endswith(".scn")):
            x,y=scene(za.read(n)),scene(zb.read(n))
            need(x==y,"Scene differs outside generated ID: "+n)
            scenes[n]=sha(x)
        scene_names={n.rsplit("/",1)[-1].split("-",2)[-1] for n in scenes}
        need(scene_names=={"Main.scn","G11AndroidStressLab.scn",*(f"CampaignChapter{i:02}.scn" for i in range(1,51))},"Scene roster mismatch")
        paths=sorted(n for n in game if n.endswith(".import"))
        need(len(paths)==26,"Unexpected import inventory")
        ia,ca=verify_imports(za,paths);ib,cb=verify_imports(zb,paths)
        need(ia==ib and set(ca)==set(cb),"Import/cache path parity mismatch")
        need(all(ca[k]!=cb[k] for k in ca),"Unexpected retained generated UID")
        samples={}
        for n in sorted(k for k in changed if k.endswith(".sample")):
            x,y=normalized_sample(za.read(n)),normalized_sample(zb.read(n))
            need(x==y,"Audio sample differs outside generated ID: "+n)
            samples[n]=x
        return dict(schema=1,scope="exact Godot 4.3 serialized export equivalence only",
                    source_blobs={"tokenizer":"e53bc5bc41ae1526e571932c67da88948d543aaa","resource_uid":"c14121a53b3e92776b0280a9bdf069a17800847d"},
                    source_issue="https://github.com/godotengine/godot/issues/96854",
                    delta=delta,game_assets=len(game),unchanged_game_assets=len(game)-len(changed),
                    classified_regenerated_assets=len(changed),gdc_total=len(gdcs),gdc_regenerated=groups[".gdc"],
                    scene_count=len(scenes),campaign_chapters=50,imports=len(ia),uid_cache_entries=len(ca),
                    sample_count=len(samples),gdc_normalized_sha256=gdcs,scene_normalized_sha256=scenes,
                    import_normalized_sha256=ia,sample_normalized_sha256=samples,
                    unclassified_game_asset_changes=0,
                    native_dex_manifest_profiles_semantic_equivalence=False,
                    runtime_certified=False,production_approved=False,
                    limits=["Only two pinned archives, not arbitrary GDC/RSRC formats.",
                            "UID mappings checked per build; generated numeric IDs differ.",
                            "No runtime, signature, DEX or baseline-profile semantic certification."])


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for k in ("previous","back","out"):p.add_argument("--"+k,type=Path,required=True)
    a=p.parse_args()
    result=inspect(a.previous,a.back)
    a.out.write_text(json.dumps(result,indent=2)+"\n")
    print("PASS 582 GDC, 52 scenes, 26 imports/cache entries, 12 samples; all 600 regenerated assets classified")


if __name__=="__main__":main()
