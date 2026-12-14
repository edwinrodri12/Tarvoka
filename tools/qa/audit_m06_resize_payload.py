#!/usr/bin/env python3
"""Audit two exact M06 QA exports, no APK rewriting or runtime claim.

Godot 4.3 serialized format normalization follows the project's previously
verified cross-ABI auditor at bbf4c214e6bb9dc4a5930b01233a70dc441d0998.
Only unused tokenizer header bytes, single root scene IDs and validated
export-local UID fields are ignored. All other bytes must match, apart from
three explicitly revised UI scripts and the disposable JAR signer records.
"""
import argparse
import ctypes
import hashlib
import io
import json
import re
import struct
import zipfile
from collections import Counter
from pathlib import Path

APK = 'TARVOKA-playable-emulator-qa.apk'
BASELINE = ('e60643d9365753537f35715f44d72a62dd3b3f5a19575bb19e733c81ea43f875',
            '8018697ab61ee8b5cc7d11a36e2c2024245f623a',
            '2047e8239b6fac5887e4aba87a63d4a8cc97a232',
            '3b4449c171d69aecaa971478e3547a10ae575b13b1dd2e6c14bc870ac0120ca5')
CANDIDATE = ('b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c',
             '7a7ad67dc21abfbe5dbdb742b3f58a8aaaf5b131',
             '0928c3b96ab19ddc81765ff31877d5029f116d51',
             '4f02b01c8e87dff433986535fab78f5ab6d89c1cad858c3c697c7100e89ad0ce')
EVIDENCE = '430853da2d5ecff3d7aebe0fbc29091b9ebfc1ef32037e04f563ced03aa74438'
UID_CACHE = 'assets/.godot/uid_cache.bin'
UI = {'assets/scripts/ui/'+n+'.gdc' for n in ('Main','ImmersiveBattleHud','MobileSafeRect')}
SIGNER = {'META-INF/ANDROIDD.RSA','META-INF/ANDROIDD.SF','META-INF/MANIFEST.MF'}
MAX = 32*1024*1024


def need(ok, why):
    if not ok: raise ValueError(why)


def sha(b): return hashlib.sha256(b).hexdigest()


def archive(raw):
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and z.testzip() is None,'Duplicate or corrupt ZIP')
        return {n:z.read(n) for n in names if not n.endswith('/')}


def pinned(path, identity):
    raw=path.read_bytes()
    need(sha(raw)==identity[0],'Unexpected artifact hash: '+str(path))
    z=archive(raw)
    need(z['source_commit.txt'].decode().strip()==identity[1] and z['source_tree.txt'].decode().strip()==identity[2], 'Unexpected source identity')
    expected={APK,'battle-reference.json','pending-reference.json'}
    rows={}
    for line in z['payload.sha256'].decode().splitlines():
        digest,name=line.split()
        need(name in expected and name not in rows and sha(z[name])==digest,'Unexpected payload receipt')
        rows[name]=digest
    need(set(rows)==expected and rows[APK]==identity[3],'Wrong payload inventory or APK')
    return z


def normalized_gdc(raw):
    need(12<=len(raw)<=MAX and raw[:4]==b'GDSC','Invalid GDSC')
    version,size=struct.unpack_from('<II',raw,4)
    need(version==100 and size<=MAX,'Unsupported tokenizer format')
    if size:
        z=ctypes.CDLL('libzstd.so.1')
        z.ZSTD_decompress.argtypes=(ctypes.c_void_p,ctypes.c_size_t,ctypes.c_void_p,ctypes.c_size_t)
        z.ZSTD_decompress.restype=ctypes.c_size_t
        dst=ctypes.create_string_buffer(size)
        need(z.ZSTD_decompress(dst,size,raw[12:],len(raw)-12)==size,'GDSC decompression failed')
        data=dst.raw
    else:data=raw[12:]
    need(len(data)>=20,'Truncated tokenizer contents')
    return data[:12]+data[16:]


class Cursor:
    def __init__(self,raw):self.raw=raw;self.pos=0
    def take(self,n):
        need(type(n) is int and 0<=n<=len(self.raw)-self.pos,'Truncated resource')
        p=self.pos;self.pos+=n;return self.raw[p:self.pos]
    def u32(self):return struct.unpack('<I',self.take(4))[0]
    def u64(self):return struct.unpack('<Q',self.take(8))[0]
    def string(self):
        n=self.u32();need(1<=n<=65536,'Invalid resource string length')
        raw=self.take(n);need(raw[-1:]==b'\0' and b'\0' not in raw[:-1],'Invalid resource string')
        return raw[:-1].decode('utf-8')


def normalized_scene(raw):
    c=Cursor(raw)
    need(c.take(4)==b'RSRC' and tuple(c.u32() for _ in range(5))==(0,0,4,3,6),'Unexpected scene header')
    need(c.string()=='PackedScene' and c.u64()==0 and c.u32()==3,'Unsupported scene type')
    need(c.u64()==2**64-1 and c.take(44)==bytes(44),'Unexpected scene UID/reserved fields')
    count=c.u32();need(count<=4096,'Invalid string inventory')
    for _ in range(count):c.string()
    count=c.u32();need(count<=4096,'Invalid external resources')
    for _ in range(count):
        c.string();c.string()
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
        need(path.startswith('res://') and '\0' not in path and path not in rows and uid not in rows.values(),'Duplicate/invalid UID mapping')
        rows[path]=uid
    need(c.pos==len(raw),'Trailing UID cache bytes')
    return rows


def normalized_import(raw,path,cache):
    matches=list(re.finditer(rb'(?m)^uid="uid://([a-y0-8]+)"\r?$',raw))
    need(len(matches)==1 and cache.get('res://'+path.removeprefix('assets/')[:-7])==uid_number(matches[0][1]),'Import UID/cache mismatch')
    return raw[:matches[0].start()]+b'uid="<validated cache UID>"'+raw[matches[0].end():]


def compare(old,new):
    need(old.keys()==new.keys(),'APK member inventory changed')
    ca,cb=uid_cache(old[UID_CACHE]),uid_cache(new[UID_CACHE])
    need(ca.keys()==cb.keys(),'UID cache paths changed')
    imports={'assets/'+path[6:]+'.import' for path in ca}
    need(imports<=old.keys(),'Missing UID import metadata')
    counts=Counter();differences={};changed_ui=set()
    for path in sorted(old):
        x,y=old[path],new[path]
        if path.endswith('.gdc'):
            a,b=normalized_gdc(x),normalized_gdc(y)
            if a!=b:
                need(path in UI,'Unexpected tokenizer payload change: '+path)
                changed_ui.add(path);kind='expected_ui_tokenizer_change'
            else:kind='identical' if x==y else 'unused_tokenizer_header_only'
        elif path in imports:
            need(normalized_import(x,path,ca)==normalized_import(y,path,cb),'Import metadata changed: '+path)
            kind='identical' if x==y else 'validated_import_uid_only'
        elif path==UID_CACHE:kind='identical' if x==y else 'uid_cache_same_paths'
        elif x==y:kind='identical'
        elif path in SIGNER:kind='disposable_jar_signer_record'
        elif path.endswith('.scn'):
            need(normalized_scene(x)==normalized_scene(y),'Scene bytes changed outside root ID: '+path)
            kind='single_root_scene_id_only'
        else:raise ValueError('Unexplained member change: '+path)
        counts[kind]+=1
        if kind!='identical':differences[path]={'kind':kind,'old':sha(x),'new':sha(y)}
    need(changed_ui==UI,'Expected exact three compiled UI changes')
    return {'members':len(old),'uid_cache_entries':len(ca),'counts':dict(counts),'differences':differences,'changed_ui':sorted(changed_ui)}


def audit(old_path,new_path,evidence_path):
    old,new=pinned(old_path,BASELINE),pinned(new_path,CANDIDATE)
    raw=evidence_path.read_bytes();need(sha(raw)==EVIDENCE,'Wrong build evidence')
    evidence=archive(raw)
    for name in ('source_commit.txt','source_tree.txt'):
        need(new[name]==evidence[name],'Source receipt differs')
    for name in ('battle-reference.json','pending-reference.json'):
        need(old[name]==new[name],'Battle reference changed: '+name)
    a,b=archive(old[APK]),archive(new[APK])
    need(not any(n.startswith('assets/tests/') or n.endswith('.java') for n in b),'Source leak')
    result=compare(a,b)
    return {'status':'PASS','baseline_apk_sha256':BASELINE[3],'candidate_apk_sha256':CANDIDATE[3],
            'candidate_source':CANDIDATE[1],'references_identical':True,**result,
            'runtime_certified':False,'production_approved':False,
            'scope':'Exact serialized-resource comparison; not semantic equivalence, independent signature or device certification'}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('old','new','evidence'):p.add_argument(name,type=Path)
    a=p.parse_args();print(json.dumps(audit(a.old,a.new,a.evidence),indent=2))
