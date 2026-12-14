#!/usr/bin/env python3
"""Bounded DEX035 declaration, instruction and exception-handler comparison.

Reference operands are resolved to their symbolic IDs before comparison.
Scope excludes annotations, encoded static initializers, debug info, full
bytecode verification and runtime equivalence. Unknown opcodes fail closed.
Format: https://source.android.com/docs/core/runtime/dex-format
Opcodes: https://source.android.com/docs/core/runtime/dalvik-bytecode
"""
import argparse
import hashlib
import json
from pathlib import Path
import struct
import zipfile
import zlib

def need(ok,msg):
    if not ok:raise ValueError(msg)

WIDTH={}
def group(width,*ranges):
    for a,b in ranges:
        for n in range(a,b+1):
            need(n not in WIDTH,"duplicate opcode")
            WIDTH[n]=width
group(1,(0x00,0x01),(0x04,0x04),(0x07,0x07),(0x0a,0x12),(0x1d,0x1e),(0x21,0x21),(0x27,0x28),(0x7b,0x8f),(0xb0,0xcf))
group(2,(0x02,0x02),(0x05,0x05),(0x08,0x08),(0x13,0x13),(0x15,0x16),(0x19,0x1a),(0x1c,0x1c),(0x1f,0x20),(0x22,0x23),(0x29,0x29),(0x2d,0x3d),(0x44,0x6d),(0x90,0xaf),(0xd0,0xe2))
group(3,(0x03,0x03),(0x06,0x06),(0x09,0x09),(0x14,0x14),(0x17,0x17),(0x1b,0x1b),(0x24,0x26),(0x2a,0x2c),(0x6e,0x72),(0x74,0x78))
group(5,(0x18,0x18))
REF={0x1a:("strings",1),0x1b:("strings",2)}
REF.update({n:("types",1) for n in (0x1c,0x1f,0x20,0x22,0x23,0x24,0x25)})
REF.update({n:("fields",1) for n in range(0x52,0x6e)})
REF.update({n:("methods",1) for n in (*range(0x6e,0x73),*range(0x74,0x79))})

def normalized(words,tables):
    out=[];i=0
    while i<len(words):
        op=words[i]&255
        if op==0 and words[i]!=0:
            kind=words[i]
            need(i%2==0 and i+2<=len(words),"invalid payload")
            if kind==0x100:width=4+2*words[i+1]
            elif kind==0x200:width=2+4*words[i+1]
            elif kind==0x300:
                need(i+4<=len(words),"truncated array payload")
                size=words[i+2]|words[i+3]<<16
                need(words[i+1] in (1,2,4,8),"bad array element width")
                width=4+(size*words[i+1]+1)//2
            else:raise ValueError("unknown payload")
        else:
            need(op in WIDTH,"unsupported opcode "+hex(op));width=WIDTH[op]
        need(i+width<=len(words),"truncated instruction")
        row=tuple(words[i:i+width]);i+=width
        if op in REF:
            table,n=REF[op];idx=row[1] if n==1 else row[1]|row[2]<<16
            need(idx<len(tables[table]),"invalid reference")
            row=(row[0],(table,tables[table][idx]),*row[n+1:])
        out.append(row)
    return tuple(out)

def parse(b):
    need(112<=len(b)<=64*1024*1024 and b[:8]==b"dex\n035\0","unsupported DEX")
    def unpack(fmt,o):
        need(o>=0 and o+struct.calcsize(fmt)<=len(b),"out of bounds")
        return struct.unpack_from(fmt,b,o)
    u32=lambda o:unpack("<I",o)[0]
    u16=lambda o:unpack("<H",o)[0]
    need(u32(32)==len(b) and u32(36)==112 and u32(40)==0x12345678,"invalid header")
    need(hashlib.sha1(b[32:]).digest()==b[12:32] and zlib.adler32(b[12:])&0xffffffff==u32(8),"invalid checksum")
    def leb(o,signed=False):
        v=0
        for shift in range(0,35,7):
            need(o<len(b),"truncated LEB")
            x=b[o];o+=1;v|=(x&127)<<shift
            if x<128:
                if signed and x&64:v-=1<<(shift+7)
                return v,o
        raise ValueError("invalid LEB")
    def seq(n,o,size):
        need(n<=len(b)//size and (n==0 or 112<=o<=len(b)-n*size),"invalid table")
        return range(n)
    ss,so,ts,to,ps,po,fs,fo,ms,mo,cs,co=unpack("<12I",56)
    strs=[]
    for i in seq(ss,so,4):
        _,p=leb(u32(so+4*i));end=b.index(b"\0",p);strs.append(b[p:end])
    types=[strs[u32(to+4*i)] for i in seq(ts,to,4)]
    def type_list(p):
        return tuple(types[u16(p+4+2*j)] for j in seq(u32(p),p+4,2)) if p else ()
    protos=[]
    for i in seq(ps,po,12):
        short,ret,pa=unpack("<III",po+12*i);protos.append((types[ret],type_list(pa)))
    fields=[]
    for i in seq(fs,fo,8):
        owner,typ,name=unpack("<HHI",fo+8*i);fields.append((types[owner],strs[name],types[typ]))
    methods=[]
    for i in seq(ms,mo,8):
        owner,proto,name=unpack("<HHI",mo+8*i);methods.append((types[owner],strs[name],protos[proto]))
    tables=dict(strings=strs,types=types,protos=protos,fields=fields,methods=methods)
    need(all(len(v)==len(set(v)) for v in tables.values()),"duplicate DEX IDs")
    classes={};code={};fdef={};mdef={}
    def code_item(off):
        reg,ins,outs,tries,debug,size=unpack("<4H2I",off)
        need(size<=len(b)//2,"invalid code size")
        words=unpack("<"+"H"*size,off+16);norm=normalized(words,tables)
        catches=[]
        if tries:
            p=off+16+2*size+(2 if size%2 else 0)
            if size%2:need(u16(p-2)==0,"bad try padding")
            base=p+8*tries;n,q=leb(base);handlers={}
            need(n<=len(b),"invalid handler count")
            for _ in range(n):
                rel=q-base;k,q=leb(q,True);typed=[]
                need(abs(k)<=len(types),"invalid catch count")
                for _ in range(abs(k)):
                    idx,q=leb(q);addr,q=leb(q)
                    need(addr<size,"bad catch target")
                    typed.append((types[idx],addr))
                default=None
                if k<=0:
                    default,q=leb(q)
                    need(default<size,"bad default catch target")
                handlers[rel]=(tuple(typed),default)
            for j in range(tries):
                start,count,handler=unpack("<IHH",p+8*j)
                need(count>0 and start+count<=size and handler in handlers,"bad catch range")
                catches.append((start,count,handlers[handler]))
        return (reg,ins,outs,norm,tuple(catches))
    for i in seq(cs,co,32):
        ci,flags,sup,inter,source,ann,data,values=unpack("<8I",co+32*i)
        cls=types[ci];need(cls not in classes,"duplicate class")
        classes[cls]=(flags,None if sup==0xffffffff else types[sup],type_list(inter),None if source==0xffffffff else strs[source])
        if not data:continue
        counts=[]
        for _ in range(4):n,data=leb(data);counts.append(n)
        need(sum(counts[:2])<=len(fields) and sum(counts[2:])<=len(methods),"invalid declaration counts")
        for n in counts[:2]:
            idx=0
            for _ in range(n):
                delta,data=leb(data);idx+=delta;access,data=leb(data)
                f=fields[idx];need(f[0]==cls and f not in fdef,"bad field definition");fdef[f]=access
        for n in counts[2:]:
            idx=0
            for _ in range(n):
                delta,data=leb(data);idx+=delta;access,data=leb(data);off,data=leb(data)
                m=methods[idx];need(m[0]==cls and m not in mdef,"bad method definition");mdef[m]=access
                if off:code[m]=code_item(off)
    return {**{k:set(v) for k,v in tables.items()},"classes":classes,"field_defs":fdef,"method_defs":mdef,"code":code}

OWNER=b"Lcom/godot/game/R$xml;"
FIELD=(OWNER,b"godot_provider_paths",b"I")
CTOR=(OWNER,b"<init>",(b"V",()))
OBJECT_CTOR=(b"Ljava/lang/Object;",b"<init>",(b"V",()))
EXPECTED={"strings":{OWNER},"types":{OWNER},"protos":set(),"fields":{FIELD},"methods":{CTOR},
          "classes":{OWNER},"field_defs":{FIELD},"method_defs":{CTOR},"code":{CTOR}}
EXPECTED_CTOR=(1,1,1,((0x1070,("methods",OBJECT_CTOR),0),(0x000e,)),())

def compare(old,new):
    need(set(old)==set(new)==set(EXPECTED),"Invalid inventory")
    rows={}
    for k,a in old.items():
        b=new[k];removed=set(a)-set(b);added=set(b)-set(a)
        changed=[n for n in set(a)&set(b) if isinstance(a,dict) and a[n]!=b[n]]
        need(not removed and not changed and added==EXPECTED[k],"Unexpected DEX delta "+k+": "+repr((len(removed),len(added),len(changed))))
        rows[k]={"before":len(a),"after":len(b),"removed":0,"added":len(added),"changed_common":0}
    need(new["classes"][OWNER]==(17,b"Ljava/lang/Object;",(),None),"Unexpected generated class declaration")
    need(new["field_defs"][FIELD]==9 and new["method_defs"][CTOR]==65538,"Unexpected generated access flags")
    need(new["code"][CTOR]==EXPECTED_CTOR,"Unexpected generated constructor")
    return {"scope":"DEX035_existing_declarations_instructions_and_catch_handlers_only",
            "inventory":rows,"generated_class":OWNER.decode(),"generated_field":"godot_provider_paths:I",
            "existing_code_items_identical_after_reference_resolution":len(old["code"]),
            "runtime_certified":False,"production_approved":False,
            "limits":["Does not compare annotations, encoded static values or debug info.",
                      "Not a full verifier or semantic equivalence proof for arbitrary DEX."]}

PINS={
 "profile-only":"c691637b921be3d6961478e2f346a0eb6f87818ea37ecf09fcc16ef366e51fd7",
 "restricted":"ba9603399965176fad46b5e990db26de0d28635a51d7ae0df1c280111936c46d",
 "composed":"4ac73d924bdd8288aff5a05fc76c3cb8e6a54a76b30262149a8ed9f7a8944a8e"}
def read_dex(path,role):
    with path.open("rb") as f:need(hashlib.file_digest(f,"sha256").hexdigest()==PINS[role],"Wrong pinned AAB")
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and z.testzip() is None,"Invalid AAB")
        need([n for n in names if n.endswith(".dex")]==["base/dex/classes.dex"],"Unexpected DEX inventory")
        return z.read("base/dex/classes.dex")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("profile-only","restricted","composed","out"):
        p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    try:
        old=read_dex(a.profile_only,"profile-only")
        new=read_dex(a.restricted,"restricted")
        composed=read_dex(a.composed,"composed")
        result=compare(parse(old),parse(new))
        need(new==composed,"Studio composition unexpectedly changed DEX")
        result["composed_dex_byte_identical"]=True
        result["dex_sha256"]={n:hashlib.sha256(v).hexdigest() for n,v in (("profile-only",old),("restricted",new),("composed",composed))}
        result["bundle_sha256"]=PINS
        with a.out.open("x",encoding="utf-8") as f:json.dump(result,f,indent=2);f.write("\n")
        print("PASS DEX declaration/reference-normalized instruction delta; only generated R$xml added")
    except (OSError,ValueError,IndexError,KeyError,struct.error,zipfile.BadZipFile) as e:
        p.exit(1,"DEX audit blocked: "+str(e)+"\n")
if __name__=="__main__":main()
