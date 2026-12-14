#!/usr/bin/env python3
"""Compare exact single-DEX archived ART profiles symbolically.

Profile V010_P / metadata V002 layout: AndroidX ProfileTranscoder.java,
android/platform/frameworks/support commit b827e60cec1f802a9fa2dbfbe6a0ddd7576bafca.
P profile classes are type IDs; N compatibility metadata classes are
class-def indices. ZIP dex CRC32, not the internal Adler32, binds the profile.
Reject other formats, inline caches, duplicate/trailing/out-of-bounds data.
No claims about actual profile installation, ART speed or physical runtime.
"""
import argparse
import hashlib
import io
import json
import struct
import zlib
from collections import Counter
from pathlib import Path
from zipfile import ZipFile

from audit_api36_back_payload_delta import read_archive
from prepare_android_api36_lab import need

PREFIX="BUNDLE-METADATA/com.android.tools.build.profiles/"
CAP=2*1024*1024


class Reader:
    def __init__(self,b):self.b=b;self.pos=0
    def take(self,n):
        need(0<=n<=len(self.b)-self.pos,"Truncated profile field")
        x=self.b[self.pos:self.pos+n];self.pos+=n;return x
    def u16(self):return struct.unpack("<H",self.take(2))[0]
    def u32(self):return struct.unpack("<I",self.take(4))[0]
    def done(self):need(self.pos==len(self.b),"Trailing profile bytes")


def decode(raw,magic,metadata=False):
    r=Reader(raw)
    need(r.take(8)==magic,"Wrong profile version")
    count=r.u16() if metadata else r.take(1)[0]
    need(count==1,"Expected one DEX profile")
    size,compressed=r.u32(),r.u32()
    need(0<size<=CAP and 0<compressed<=CAP,"Profile size out of range")
    body=r.take(compressed);r.done()
    d=zlib.decompressobj()
    data=d.decompress(body,size+1)
    need(len(data)==size and d.eof and not d.unused_data and not d.unconsumed_tail,"Invalid compressed profile body")
    return Reader(data)


def delta_list(r,count,limit):
    values=[];last=0
    need(0<=count<=limit,"Invalid index count")
    for i in range(count):
        delta=r.u16();last+=delta
        need((i==0 or delta>0) and last<limit,"Duplicate/out-of-range profile index")
        values.append(last)
    return values


def parse_profile(raw,crc,methods,types):
    r=decode(raw,b"pro\x00010\x00")
    name_len,classes,hot_bytes,checksum,num_methods=r.u16(),r.u16(),r.u32(),r.u32(),r.u32()
    need(r.take(name_len)==b"classes.dex" and checksum==crc and num_methods==methods,"Profile DEX checksum/count/key mismatch")
    need(hot_bytes%4==0 and hot_bytes<=4*methods,"Invalid hot method region")
    h=Reader(r.take(hot_bytes)); flags={};last=0
    while h.pos<len(h.b):
        delta=h.u16();last+=delta
        need(last<methods and last not in flags and (not flags or delta>0),"Invalid hot method index")
        need(h.u16()==0,"Inline caches unsupported in exact archive")
        flags[last]=1
    cls=delta_list(r,classes,types)
    bitmap=r.take((methods*2+7)//8);r.done()
    for j in range(len(bitmap)*8):
        if bitmap[j//8]&(1<<(j%8)):
            need(j<2*methods,"Nonzero bitmap padding")
            k=j%methods
            flags[k]=flags.get(k,0)|(2 if j<methods else 4)
    return flags,cls


def parse_metadata(raw,types,defs):
    r=decode(raw,b"prm\x00002\x00",True)
    need(r.u16()==0,"Wrong metadata DEX index")
    need(r.take(r.u16())==b"classes.dex" and r.u32()==types,"Metadata DEX key/type count mismatch")
    cls=delta_list(r,r.u16(),defs);r.done()
    return cls


def dex_tables(d):
    need(len(d)>=112 and d[:8]==b"dex\n035\0","Unsupported DEX version")
    need(struct.unpack_from("<III",d,32)==(len(d),112,0x12345678),"DEX size/header/endian mismatch")
    need(d[12:32]==hashlib.sha1(d[32:]).digest() and struct.unpack_from("<I",d,8)[0]==zlib.adler32(d[12:]),"DEX internal digest mismatch")
    def table(off,fmt):
        n,p=struct.unpack_from("<II",d,off);step=struct.calcsize(fmt)
        need(0<n<=1000000 and p>=112 and p+n*step<=len(d),"DEX table out of bounds")
        return [struct.unpack_from(fmt,d,p+i*step) for i in range(n)]
    def index(seq,i):
        need(0<=i<len(seq),"DEX reference out of range")
        return seq[i]
    strings=[]
    for (o,) in table(56,"<I"):
        need(112<=o<len(d),"DEX string offset out of bounds")
        for j in range(5):
            need(o<len(d),"Truncated DEX string length")
            c=d[o];o+=1
            if not c&128:break
        else:raise ValueError("Invalid DEX string length")
        end=d.find(b"\0",o)
        need(end>=o,"Unterminated DEX string")
        strings.append(d[o:end]) # exact modified-UTF8 symbol bytes; no lossy conversion
    types=[index(strings,i) for (i,) in table(64,"<I")]
    protos=[]
    for _,ret,o in table(72,"<III"):
        if o:
            need(112<=o<=len(d)-4,"DEX parameter offset out of range")
            n=struct.unpack_from("<I",d,o)[0]
            need(n<=65535 and o+4+2*n<=len(d),"DEX parameter list out of range")
            params=tuple(index(types,i) for i in struct.unpack_from("<"+"H"*n,d,o+4))
        else:params=()
        protos.append((index(types,ret),params))
    methods=[(index(types,c),index(strings,n),index(protos,p)) for c,p,n in table(88,"<HHI")]
    defs=[index(types,row[0]) for row in table(96,"<IIIIIIII")]
    need(len(set(types))==len(types) and len(set(methods))==len(methods) and len(set(defs))==len(defs),"Duplicate DEX symbols")
    return types,methods,defs


def inspect_one(data):
    with ZipFile(io.BytesIO(data["unsigned"])) as a, ZipFile(io.BytesIO(data["apk"])) as apk:
        d=a.read("base/dex/classes.dex")
        p,m=a.read(PREFIX+"baseline.prof"),a.read(PREFIX+"baseline.profm")
        need(apk.read("classes.dex")==d and apk.read("assets/dexopt/baseline.prof")==p and apk.read("assets/dexopt/baseline.profm")==m,"AAB/universal profile or DEX mismatch")
        types,methods,defs=dex_tables(d)
        flags,ids=parse_profile(p,zlib.crc32(d),len(methods),len(types))
        meta=parse_metadata(m,len(types),len(defs))
        classes={types[i] for i in ids};compat={defs[i] for i in meta}
        need(classes==compat,"Profile and compatibility metadata class symbols differ")
        symbolic={methods[i]:v for i,v in flags.items()}
        need(len(symbolic)==535 and len(classes)==92 and Counter(symbolic.values())=={7:454,4:80,5:1},"Unexpected archived profile inventory")
        symbols=[dict(owner=c.decode("ascii"),name=n.decode("ascii"),returns=proto[0].decode("ascii"),
                      parameters=[t.decode("ascii") for t in proto[1]],flags=f)
                 for (c,n,proto),f in sorted(symbolic.items())]
        return dict(dex_sha256=hashlib.sha256(d).hexdigest(),dex_crc32=f"{zlib.crc32(d):08x}",
                    method_ids=len(methods),type_ids=len(types),class_defs=len(defs),
                    profile_sha256=hashlib.sha256(p).hexdigest(),metadata_sha256=hashlib.sha256(m).hexdigest(),
                    methods=symbols,classes=[c.decode("ascii") for c in sorted(classes)])


def inspect(previous,back):
    a,_,_=read_archive(previous,"previous");b,_,_=read_archive(back,"back")
    old,new=inspect_one(a),inspect_one(b)
    need(old["methods"]==new["methods"] and old["classes"]==new["classes"],"Symbolic profile delta")
    return dict(schema=1,scope="exact single-DEX baseline profile and metadata symbolic equivalence",
                methods_verified=535,classes_verified=92,flags_histogram={"HOT+STARTUP+POST_STARTUP":454,"POST_STARTUP":80,"HOT+POST_STARTUP":1},
                same_symbols_and_flags=True,old=old,new=new,profile_installation_certified=False,
                performance_certified=False,runtime_certified=False,production_approved=False)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for key in ("previous","back","out"):p.add_argument("--"+key,type=Path,required=True)
    a=p.parse_args();result=inspect(a.previous,a.back)
    a.out.write_text(json.dumps(result,indent=2)+"\n")
    print("PASS exact 535 method signatures/flags and 92 class symbols in both baseline profiles")


if __name__=="__main__":main()
