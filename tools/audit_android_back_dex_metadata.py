#!/usr/bin/env python3
"""Compare explicit encoded static values and symbolic annotations of exact DEX035 files.

Bounded to the archived, SHA-pinned ARM64 laboratory bundles. Excludes debug
metadata, omitted implicit static defaults and runtime/bytecode verification.
"""
import argparse
import hashlib
import io
import json
import struct
import zipfile
import zlib
from pathlib import Path

OLD="4ac73d924bdd8288aff5a05fc76c3cb8e6a54a76b30262149a8ed9f7a8944a8e"
NEW="0096dfc56c36f69c644a3331d8a919f60c78dfd8f12370755f48eb476d26ca86"
APP=b"Lcom/godot/game/GodotApp;"
CALLBACK=b"Lcom/godot/game/GodotApp$1;"
EXPECTED=((b"Ldalvik/annotation/EnclosingMethod;",2,((b"value",(26,(APP,b"onCreate",(b"V",(b"Landroid/os/Bundle;",))))),)),
          (b"Ldalvik/annotation/InnerClass;",2,((b"accessFlags",(4,0)),(b"name",(30,None)))))
KEYS=("class_annotations","field_annotations","method_annotations","parameter_annotations","static_values")

def need(c,m):
    if not c:raise ValueError(m)

def parse(data):
    need(data[:8]==b"dex\n035\0" and 112<=len(data)<=64*1024*1024,"DEX035 required")
    def u(fmt,o):
        n=struct.calcsize(fmt);need(0<=o<=len(data)-n,"bounds");return struct.unpack_from(fmt,data,o)
    U=lambda o:u("<I",o)[0]
    H=lambda o:u("<H",o)[0]
    need(U(32)==len(data) and U(36)==112 and U(40)==0x12345678,"header")
    need(hashlib.sha1(data[32:]).digest()==data[12:32] and zlib.adler32(data[12:])&0xffffffff==U(8),"checksum")
    def leb(o):
        v=0
        for shift in range(0,35,7):
            need(0<=o<len(data),"leb bounds");b=data[o];o+=1;v|=(b&127)<<shift
            if b<128:return v,o
        raise ValueError("leb overflow")
    def seq(n,o,w):
        need(n<=len(data)//w and (n==0 or 112<=o<=len(data)-n*w),"table bounds");return range(n)
    ss,so,ts,to,ps,po,fs,fo,ms,mo,cs,co=u("<12I",56)
    strings=[]
    for i in seq(ss,so,4):
        _,p=leb(U(so+4*i));end=data.index(b"\0",p);strings.append(data[p:end])
    types=[strings[U(to+4*i)] for i in seq(ts,to,4)]
    def typelist(p):return tuple(types[H(p+4+2*j)] for j in seq(U(p),p+4,2)) if p else ()
    protos=[(types[ret],typelist(pa)) for _,ret,pa in (u("<III",po+12*i) for i in seq(ps,po,12))]
    fields=[(types[owner],strings[name],types[typ]) for owner,typ,name in (u("<HHI",fo+8*i) for i in seq(fs,fo,8))]
    methods=[(types[owner],strings[name],protos[proto]) for owner,proto,name in (u("<HHI",mo+8*i) for i in seq(ms,mo,8))]
    def annotation(o,depth):
        need(depth<32,"nested annotation limit")
        idx,o=leb(o);n,o=leb(o);need(n<=len(strings),"annotation size")
        els={}
        for _ in range(n):
            k,o=leb(o);need(strings[k] not in els,"duplicate annotation element");v,o=value(o,depth+1);els[strings[k]]=v
        return (types[idx],tuple(sorted(els.items()))),o
    def array(o,depth):
        need(depth<32,"nested array limit")
        n,o=leb(o);need(n<=len(data)-o,"array size");a=[]
        for _ in range(n):v,o=value(o,depth+1);a.append(v)
        return tuple(a),o
    def value(o,depth):
        need(depth<32 and 0<=o<len(data),"value bounds")
        h=data[o];o+=1;tag=h&31;arg=h>>5
        if tag in (0x1c,0x1d,0x1e,0x1f):
            need(arg==0 or tag==0x1f and arg==1,"invalid composite arg")
            if tag==0x1c:v,o=array(o,depth+1)
            elif tag==0x1d:v,o=annotation(o,depth+1)
            elif tag==0x1e:v=None
            else:v=bool(arg)
            return (tag,v),o
        maxarg={0:0,2:1,3:1,4:3,6:7,0x10:3,0x11:7,0x17:3,0x18:3,0x19:3,0x1a:3,0x1b:3}
        need(tag in maxarg and arg<=maxarg[tag] and o+arg+1<=len(data),"unsupported value")
        raw=data[o:o+arg+1];o+=arg+1
        v=int.from_bytes(raw,"little",signed=tag in (0,2,4,6))
        if tag in (0x10,0x11):v=v<<(8*(maxarg[tag]-arg))
        if tag in (0x17,0x18,0x19,0x1a,0x1b):v={0x17:strings,0x18:types,0x19:fields,0x1a:methods,0x1b:fields}[tag][v]
        return (tag,v),o
    def aset(o):
        if not o:return ()
        rows=[]
        for j in seq(U(o),o+4,4):
            p=U(o+4+4*j);need(0<p<len(data) and data[p]<=2,"annotation visibility")
            ann,_=annotation(p+1,0);rows.append((ann[0],data[p],ann[1]))
        need(len({x[0] for x in rows})==len(rows),"duplicate annotation type");return tuple(sorted(rows))
    def aref(o):return tuple(aset(U(o+4+4*j)) for j in seq(U(o),o+4,4)) if o else ()
    out={k:{} for k in KEYS}
    classes=set()
    for i in seq(cs,co,32):
        ci,flags,sup,inter,source,ann,cd,vals=u("<8I",co+32*i);cls=types[ci];need(cls not in classes,"duplicate class");classes.add(cls)
        if ann:
            ca,nf,nm,np=u("<4I",ann);out["class_annotations"][cls]=aset(ca)
            pos=ann+16
            for n,table,key,parser in [(nf,fields,"field_annotations",aset),(nm,methods,"method_annotations",aset),(np,methods,"parameter_annotations",aref)]:
                for j in seq(n,pos,8):
                    idx,ptr=u("<II",pos+8*j);obj=table[idx];need(obj[0]==cls and obj not in out[key],"annotation directory owner");out[key][obj]=parser(ptr)
                pos+=n*8
        if vals:
            need(cd!=0,"static fields missing");n,p=leb(cd)
            for _ in range(3):_,p=leb(p)
            a,_=array(vals,0);need(len(a)<=n,"static values exceed fields")
            idx=0
            for j in range(n):
                d,p=leb(p);idx+=d;_,p=leb(p);f=fields[idx];need(f[0]==cls,"static field owner")
                if j<len(a):
                    need(f not in out["static_values"],"duplicate static field")
                    out["static_values"][f]=a[j]
    return out

def compare(a,b):
    need(set(a)==set(b)==set(KEYS),"Unexpected metadata inventories")
    result={}
    for k in KEYS:
        x,y=a[k],b[k]
        removed=x.keys()-y.keys();added=y.keys()-x.keys()
        changed={n for n in x.keys()&y.keys() if x[n]!=y[n]}
        need(not removed and not changed and added==({CALLBACK} if k=="class_annotations" else set()),
             "Unexpected "+k+" delta: "+repr((len(removed),len(added),len(changed))))
        result[k]={"before":len(x),"after":len(y),"added":len(added),"removed":0,"changed":0}
    need(b["class_annotations"][CALLBACK]==EXPECTED,"Unexpected callback annotations")
    return result

def read_dex(path,expected):
    with path.open("rb") as f:need(hashlib.file_digest(f,"sha256").hexdigest()==expected,"Wrong AAB SHA256")
    with zipfile.ZipFile(path) as z:
        names=z.namelist()
        need(len(names)==len(set(names)) and z.testzip() is None,"Invalid AAB archive")
        need([n for n in names if n.endswith(".dex")]==["base/dex/classes.dex"],"Unexpected DEX inventory")
        return z.read("base/dex/classes.dex")

def main():
    p=argparse.ArgumentParser(description=__doc__)
    for n in ("old","new","out"):p.add_argument("--"+n,type=Path,required=True)
    a=p.parse_args()
    try:
        before=read_dex(a.old,OLD);after=read_dex(a.new,NEW)
        r=compare(parse(before),parse(after))
        report={"scope":"explicit_static_values_and_symbolic_DEX_annotations",
                "aab_sha256":{"old":OLD,"new":NEW},
                "dex_sha256":{"old":hashlib.sha256(before).hexdigest(),"new":hashlib.sha256(after).hexdigest()},
                "inventory":r,"only_added_callback_annotations":["EnclosingMethod:GodotApp.onCreate","InnerClass:anonymous"],
                "runtime_certified":False,"production_approved":False,
                "limits":["No comparison of debug information or omitted implicit static values.","Does not establish runtime, reflection behavior or full bytecode verification."]}
        with a.out.open("x") as f:json.dump(report,f,indent=2);f.write("\n")
        print("PASS explicit static values and existing symbolic annotations unchanged")
    except (OSError,ValueError,IndexError,KeyError,struct.error,zipfile.BadZipFile) as e:p.exit(1,"DEX metadata audit blocked: "+str(e)+"\n")
if __name__=="__main__":main()
