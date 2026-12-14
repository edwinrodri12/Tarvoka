#!/usr/bin/env python3
"""Compare actual Godot 4.3 tokenizer buffers from two exact Android exports.
Not a source-to-bytecode proof or device-runtime certificate.
Godot 4.3-stable modules/gdscript/gdscript_tokenizer_buffer.cpp:
set_code_buffer reads uint32 at payload offsets 0,4,8,16, starts data at
20; parse_code_string encodes only those fields. Offset 12..15 is unused.
https://github.com/godotengine/godot/blob/4.3-stable/modules/gdscript/gdscript_tokenizer_buffer.cpp#L140-L167
https://github.com/godotengine/godot/blob/4.3-stable/modules/gdscript/gdscript_tokenizer_buffer.cpp#L294-L301
Never mask any actual token, line/column, identifier, constant or version.
"""
import argparse
import ctypes as C
import ctypes.util
import hashlib
import io
import json
import struct
from pathlib import Path
from zipfile import ZipFile

MODULES=("M06SubmarineV1","M06BattleActionsV1","M02MissileBoatV1",
         "M02BattleActionsV1","UnitModels3D")
PINS=(
    ("2e8eb91b5705b8de15354ed0a2239ded86eb9c521ae3241019ce797db8278eeb",
     "b3275c110b8261a317e7befa734833097a285e77c90596f618508e0914c91b8b"),
    ("1b118f308cfc4a00e28e57a4353863e2e915e1f962d2c9bc98408c1e18d6105b",
     "c52ba1a4095a1a542c5dbc8e45fdb2b7b341e8145180f8cb8c23f8a990708f42"),
)
LIMIT=8*1024*1024
def require(ok,message):
    if not ok:
        raise ValueError(message)
def sha(data):
    return hashlib.sha256(data).hexdigest()
def zstd():
    lib=C.CDLL(ctypes.util.find_library("zstd") or "libzstd.so.1")
    for name,types,result in (
        ("ZSTD_decompress",[C.c_void_p,C.c_size_t,C.c_void_p,C.c_size_t],C.c_size_t),
        ("ZSTD_findFrameCompressedSize",[C.c_void_p,C.c_size_t],C.c_size_t),
        ("ZSTD_isError",[C.c_size_t],C.c_uint),
        ("ZSTD_compressBound",[C.c_size_t],C.c_size_t),
        ("ZSTD_compress",[C.c_void_p,C.c_size_t,C.c_void_p,C.c_size_t,C.c_int],C.c_size_t),
    ):
        fn=getattr(lib,name)
        fn.argtypes=types
        fn.restype=result
    return lib
def canonical(raw):
    require(12<=len(raw)<=LIMIT,"invalid GDSC length")
    magic,version,size=struct.unpack_from("<4sII",raw)
    require(magic==b"GDSC" and version==100,"not the exact Godot 4.3 tokenizer format")
    compressed=raw[12:]
    if size:
        require(20<=size<=LIMIT,"invalid decompressed size")
        lib=zstd()
        frame_size=lib.ZSTD_findFrameCompressedSize(compressed,len(compressed))
        require(not lib.ZSTD_isError(frame_size) and frame_size==len(compressed),"invalid or trailing compressed frame")
        dst=C.create_string_buffer(size)
        n=lib.ZSTD_decompress(dst,size,compressed,len(compressed))
        require(not lib.ZSTD_isError(n) and n==size,"GDSC decompression differs")
        payload=dst.raw
    else:
        payload=compressed
    require(20<=len(payload)<=LIMIT,"truncated tokenizer payload")
    identifiers,constants,lines,unused,tokens=struct.unpack_from("<5I",payload)
    require(0<tokens<=len(payload) and max(identifiers,constants,lines)<=tokens,"invalid token counters")
    normalized=payload[:12]+b"\0"*4+payload[16:]
    return {"version":version,"payload_bytes":len(payload),"reserved":unused,
            "raw_sha256":sha(raw),"payload_sha256":sha(payload),
            "canonical_sha256":sha(normalized)},normalized
def compare(a,b):
    ar,ac=canonical(a)
    br,bc=canonical(b)
    require(ac==bc,"meaningful tokenizer payload changed")
    return {"first":ar,"second":br,"equivalent_tokenizer_payload":True,
            "raw_equal":a==b}
def apk(path,pins):
    require(path.stat().st_size<=64*1024*1024,"oversize archive")
    raw=path.read_bytes()
    require(sha(raw)==pins[0],"outer archive SHA256 differs")
    with ZipFile(io.BytesIO(raw)) as z:
        require(z.namelist()==["TARVOKA-debug.apk"],"unexpected archive entries")
        require(z.infolist()[0].file_size<=64*1024*1024 and z.testzip() is None,"invalid outer archive")
        data=z.read("TARVOKA-debug.apk")
    require(sha(data)==pins[1],"APK SHA256 differs")
    return ZipFile(io.BytesIO(data))
def audit(first,second):
    report={}
    with apk(first,PINS[0]) as a,apk(second,PINS[1]) as b:
        for z in (a,b):
            entries=z.infolist()
            require(len(entries)<=4096 and len({e.filename for e in entries})==len(entries),"duplicate/excess APK entries")
            require(sum(e.file_size for e in entries)<=256*1024*1024 and z.testzip() is None,"bad APK CRC or size")
        for name in MODULES:
            stem="assets/scripts/ui/"+name
            remap=('[remap]\n\npath="res://scripts/ui/'+name+'.gdc"\n').encode()
            require(a.read(stem+".gd.remap")==b.read(stem+".gd.remap")==remap,"wrong remap "+name)
            require(all(z.getinfo(stem+".gdc").file_size<=LIMIT for z in (a,b)),"oversize module")
            report[name]=compare(a.read(stem+".gdc"),b.read(stem+".gdc"))
    return {"scope":"Godot 4.3 tokenizer payload parity, not device runtime",
            "archives":[p[0] for p in PINS],"apks":[p[1] for p in PINS],"modules":report}
def self_test():
    def raw(payload):
        return struct.pack("<4sII",b"GDSC",100,0)+payload
    def compressed(payload):
        lib=zstd()
        cap=lib.ZSTD_compressBound(len(payload))
        dst=C.create_string_buffer(cap)
        n=lib.ZSTD_compress(dst,cap,payload,len(payload),3)
        require(not lib.ZSTD_isError(n),"fixture compression failed")
        return struct.pack("<4sII",b"GDSC",100,len(payload))+dst.raw[:n]
    p=struct.pack("<5I",1,1,1,0x12345678,2)+b"token bytes"
    q=p[:12]+b"\xff"*4+p[16:]
    require(compare(raw(p),compressed(q))["equivalent_tokenizer_payload"],"valid parity rejected")
    require(compare(compressed(p),compressed(q))["equivalent_tokenizer_payload"],"reserved field mismatch rejected")
    bad=[
        b"",b"ABCD"+raw(p)[4:],
        struct.pack("<4sII",b"GDSC",101,0)+p,
        raw(p[:19]),raw(p[:16]+b"\0"*4+p[20:]),
        compressed(p)+b"extra",compressed(p)[:-1],
        struct.pack("<4sII",b"GDSC",100,LIMIT+1)+b"bad",
        raw(p[:20]+b"Token bytes"),
        raw(p[:4]+struct.pack("<I",2)+p[8:]),
        raw(p[:8]+struct.pack("<I",2)+p[12:]),
    ]
    for candidate in bad:
        try:
            compare(raw(p),candidate)
        except ValueError:
            continue
        raise ValueError("accepted corrupt or changed tokenizer fixture")
    print("PASS GDSC parity fixtures:",len(bad),"negative, 2 positive")
def main():
    p=argparse.ArgumentParser()
    p.add_argument("--self-test",action="store_true")
    p.add_argument("--first",type=Path)
    p.add_argument("--second",type=Path)
    p.add_argument("--out",type=Path)
    args=p.parse_args()
    self_test()
    if args.self_test:
        return
    require(args.first and args.second and args.out,"two archives and output required")
    report=audit(args.first,args.second)
    args.out.write_text(json.dumps(report,indent=2)+"\n")
    print("PASS exact APK tokenizer parity:",len(report["modules"]),"modules")
if __name__=="__main__":
    main()
