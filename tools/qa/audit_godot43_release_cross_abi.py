#!/usr/bin/env python3
"""Narrow serialized-resource parity for two exact Godot 4.3 release AABs.

Format evidence: upstream commit 77dcf97d82cbfe4e4615475fa52ca03da645dbd8,
gdscript_tokenizer_buffer.cpp 141-239, 294-299; resource_format_binary.cpp
974-1101, 711-744, 2300-2328; resource_uid.cpp 38-84, 148-191.
No binary modification, generalized semantic equivalence or runtime claim.
"""
import argparse
import ctypes
import hashlib
import json
import re
import struct
import zipfile
from collections import Counter
from pathlib import Path

from audit_release_game_inventory import collect, inventory, need

ARM='112b9222cbd11dc81450ab5d7e133677e91652fd0b8a8fa03fe63cda2a4a5542'
X86='fca3a076b55aaabb065e897f4bba6af8f732df2e9e9f0255f5df7246a55bf992'
BASE='installTime/assets/'
UID_CACHE='.godot/uid_cache.bin'
UID_LINE=re.compile(rb'(?m)^uid="uid://([a-y0-8]+)"\r?$')
MAX=32*1024*1024


def sha(raw):return hashlib.sha256(raw).hexdigest()


def decode_gdc(raw):
    need(12<=len(raw)<=MAX and raw[:4]==b'GDSC','Invalid GDSC')
    version,size=struct.unpack_from('<II',raw,4)
    need(version==100 and size<=MAX,'Unsupported tokenizer version or size')
    if size:
        z=ctypes.CDLL('libzstd.so.1')
        z.ZSTD_decompress.argtypes=(ctypes.c_void_p,ctypes.c_size_t,ctypes.c_void_p,ctypes.c_size_t)
        z.ZSTD_decompress.restype=ctypes.c_size_t
        dst=ctypes.create_string_buffer(size)
        need(z.ZSTD_decompress(dst,size,raw[12:],len(raw)-12)==size,'GDSC decompression failed')
        data=dst.raw
    else:data=raw[12:]
    need(len(data)>=20,'Truncated tokenizer contents')
    return data


def normalized_gdc(raw):
    # Writer does not populate bytes 12-15; reader skips them. All other
    # tokenizer contents (including constants, identifiers and tokens) remain exact.
    data=decode_gdc(raw)
    return data[:12]+data[16:]


class Cursor:
    def __init__(self,raw):self.raw=raw;self.pos=0
    def take(self,n):
        need(type(n) is int and 0<=n<=len(self.raw)-self.pos,'Truncated resource')
        p=self.pos;self.pos+=n;return self.raw[p:self.pos]
    def u32(self):return struct.unpack('<I',self.take(4))[0]
    def u64(self):return struct.unpack('<Q',self.take(8))[0]
    def string(self):
        n=self.u32();need(1<=n<=65536,'Invalid binary resource string length')
        raw=self.take(n);need(raw[-1:]==b'\0' and b'\0' not in raw[:-1],'Invalid binary resource string')
        return raw[:-1].decode('utf-8')


def normalized_scene(raw):
    c=Cursor(raw)
    need(c.take(4)==b'RSRC' and tuple(c.u32() for _ in range(5))==(0,0,4,3,6),'Unexpected binary scene header')
    need(c.string()=='PackedScene' and c.u64()==0 and c.u32()==3,'Unsupported scene type/flags')
    need(c.u64()==2**64-1 and c.take(44)==bytes(44),'Unexpected scene UID/reserved fields')
    count=c.u32();need(count<=4096,'Invalid string inventory')
    for _ in range(count):c.string()
    count=c.u32();need(count<=4096,'Invalid external resources')
    for _ in range(count):
        c.string();c.string()
        # Restrict this proof to scenes whose external resources resolve by
        # unchanged explicit path, not by a possibly changed cache UID.
        need(c.u64()==2**64-1,'External resource UID needs separate analysis')
    need(c.u32()==1,'Only single-root internal PackedScene supported')
    start=c.pos+4;name=c.string();end=c.pos-1
    need(re.fullmatch(r'local://PackedScene_[a-z0-9]{5}',name),'Unexpected internal scene ID')
    offset=c.u64()
    need(offset==c.pos and offset<len(raw) and c.string()=='PackedScene','Invalid root resource offset')
    need(raw.count(name.encode())==1,'Scene ID referenced elsewhere')
    return raw[:start]+b'local://PackedScene_00000'+raw[end:]


def uid_number(text):
    need(re.fullmatch(rb'[a-y0-8]+',text),'Unsupported UID encoding')
    result=0
    for ch in text:result=result*34+(ch-97 if 97<=ch<=121 else ch-48+25)
    need(0<result<2**63,'UID out of bounds')
    return result


def uid_cache(raw):
    c=Cursor(raw);count=c.u32();need(0<count<=20000,'Invalid UID cache count')
    rows={}
    for _ in range(count):
        uid=c.u64();length=c.u32()
        need(0<uid<2**63 and 6<length<=65536,'Invalid cache entry')
        path=c.take(length).decode('utf-8')
        need(path.startswith('res://') and '\0' not in path and path not in rows and uid not in rows.values(),'Duplicate or invalid UID mapping')
        rows[path]=uid
    need(c.pos==len(raw),'Trailing UID cache bytes')
    return rows


def normalize_import(raw,path,cache):
    matches=list(UID_LINE.finditer(raw))
    need(len(matches)==1 and cache.get('res://'+path[:-7])==uid_number(matches[0][1]),'Import UID/cache mismatch')
    return raw[:matches[0].start()]+b'uid="<validated cache UID>"'+raw[matches[0].end():]


def compare(arm,x86):
    with zipfile.ZipFile(arm) as a,zipfile.ZipFile(x86) as b:
        old,links=collect(a,True);new,other=collect(b,True)
        need(old.keys()==new.keys() and links==other,'Resource inventory or remap graph differs')
        ca,cb=uid_cache(a.read(BASE+UID_CACHE)),uid_cache(b.read(BASE+UID_CACHE))
        need(ca.keys()==cb.keys(),'UID cache paths differ')
        expected_imports={path[6:]+'.import' for path in ca}
        need(expected_imports<=old.keys(),'Missing UID import metadata')
        rows={};counts=Counter()
        for path in sorted(old):
            if path==UID_CACHE:
                classification='uid_cache_same_paths'
            elif path.endswith('.gdc'):
                x,y=a.read(BASE+path),b.read(BASE+path)
                need(normalized_gdc(x)==normalized_gdc(y),'Tokenizer payload differs: '+path)
                classification='identical' if x==y else 'unused_tokenizer_header_only'
            elif path in expected_imports:
                x,y=a.read(BASE+path),b.read(BASE+path)
                need(normalize_import(x,path,ca)==normalize_import(y,path,cb),'Import metadata differs: '+path)
                classification='identical' if x==y else 'validated_import_uid_only'
            elif old[path]==new[path]:classification='identical'
            elif path.endswith('.scn'):
                need(normalized_scene(a.read(BASE+path))==normalized_scene(b.read(BASE+path)),'Scene bytes differ outside root ID: '+path)
                classification='single_root_scene_id_only'
            else:raise ValueError('Unexplained resource difference: '+path)
            counts[classification]+=1
            if classification!='identical':rows[path]=dict(kind=classification,arm=old[path],x86=new[path])
        need(sum(counts.values())==len(old),'Incomplete classification')
        return dict(status='PASS',resource_entries=len(old),remap_entries=len(links),counts=dict(counts),
                    differences=rows,uid_cache_entries=len(ca),scope='Exact serialized fields outside narrowly verified export-local identifiers; not runtime or full semantic equivalence')


def audit(arm,x86):
    need(sha(arm.read_bytes())==ARM and sha(x86.read_bytes())==X86,'Wrong exact release AABs')
    return dict(arm_sha256=ARM,x86_sha256=X86,**compare(arm,x86))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('arm',type=Path);p.add_argument('x86',type=Path)
    args=p.parse_args();print(json.dumps(audit(args.arm,args.x86),indent=2))
