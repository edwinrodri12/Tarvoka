#!/usr/bin/env python3
"""Read-only validation of the actual APK plugin class and runtime annotation."""
import argparse
import hashlib
import io
import json
import re
import stat
import struct
import subprocess
import zipfile
import zlib
from pathlib import Path, PurePosixPath

OLD="a39d334f05751d4851506e8470b582a8e8795e47"
NEW="01f90c827d9dbe204e0fccdd55222a4398ad87b5"
PINS={"old":(16786394066,"a6cead51c1bb781de4283c8681b20e98056203fae2e6cff17de03b222de20172"),
      "new":(16793166146,"785d5555ff3c10728e91ce53cd7575057f294ada7aea0abb617c36a65d1c791e"),
      "evidence":(16792253195,"64e52e526f596f951951a9a94577ff4e94ed1d57f81203bab02fd675ee7d14b0")}
APK="TARVOKA-playable-emulator-qa.apk"
PLUGIN="Lcom/godot/game/TarvokaSafeInsets;"
PARENT="Lorg/godotengine/godot/plugin/GodotPlugin;"
ANNOT="Lorg/godotengine/godot/plugin/UsedByGodot;"
GODOT="Lorg/godotengine/godot/Godot;"
STRING="Ljava/lang/String;"
NATIVE={"lib/x86_64/libgodot_android.so","lib/x86_64/libc++_shared.so"}
DELTA={".github/workflows/api36-safe-area-hud-geometry.yml",".github/workflows/api36-safe-area-native-adapter.yml",
       "scripts/ui/ImmersiveBattleHud.gd","scripts/ui/MobileSafeRect.gd",
       "tests/test_android_pending_order_reference.gd","tests/test_mobile_safe_hud_geometry.gd",
       "tools/android/TarvokaSafeInsets.java","tools/install_android_safe_insets_lab.py","tools/qa/audit_android_safe_hud_runtime.py"}


def require(ok,msg):
    if not ok:raise ValueError(msg)


def sha(data):return hashlib.sha256(data).hexdigest()


def safe_path(name):
    p=PurePosixPath(name)
    require(name and not name.startswith("/") and "\\" not in name and
            not re.match(r"^[A-Za-z]:",name) and
            all(k not in ("",".","..") for k in name.rstrip("/").split("/")) and
            p.as_posix()==name.rstrip("/"),"Unsafe ZIP path")
    return p.as_posix()


def archive(raw,keep=True):
    seen=set()
    data={}
    expanded=0
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        for e in z.infolist():
            name=safe_path(e.filename)
            require(name not in seen,"Duplicate ZIP entry")
            seen.add(name)
            require(not stat.S_ISLNK(e.external_attr>>16) and not e.flag_bits&1,"Unsupported ZIP entry")
            expanded+=e.file_size
            require(e.file_size<=128*1024*1024 and expanded<=512*1024*1024,"Archive expansion limit")
            if not e.is_dir():
                raw=z.read(e)
                data[name]=raw if keep else sha(raw)
    require(data,"Empty archive")
    return data


def outer(path,role):
    require(path.stat().st_size<=160*1024*1024,"Outer size limit")
    raw=path.read_bytes()
    require(sha(raw)==PINS[role][1],"Outer SHA mismatch: "+role)
    return archive(raw)


def uleb(data,pos):
    result=0
    for i in range(5):
        require(0<=pos<len(data),"Truncated ULEB")
        value=data[pos];pos+=1
        require(i<4 or value<=15,"ULEB overflow")
        result|=(value&127)<<(7*i)
        if not value&128:return result,pos
    raise ValueError("Unterminated ULEB")


class Dex:
    def __init__(self,data):
        self.data=data
        require(len(data)>=112 and re.fullmatch(rb"dex\n0[3-4][0-9]\x00",data[:8]),"Wrong DEX magic")
        require(self.u32(32)==len(data) and self.u32(36)==112 and self.u32(40)==0x12345678,"Wrong DEX header")
        require(hashlib.sha1(data[32:]).digest()==data[12:32],"DEX SHA1 mismatch")
        require(zlib.adler32(data[12:])&0xffffffff==self.u32(8),"DEX checksum mismatch")
        self.tables={}
        for name,off,width in (("strings",56,4),("types",64,4),("protos",72,12),("fields",80,8),
                               ("methods",88,8),("classes",96,32)):
            n,start=self.u32(off),self.u32(off+4)
            require(n<=1000000 and ((n==0 and start==0) or (start>=112 and start+width*n<=len(data))),"Invalid DEX table: "+name)
            self.tables[name]=(n,start,width)

    def read(self,fmt,pos):
        n=struct.calcsize(fmt)
        require(0<=pos and pos+n<=len(self.data),"DEX offset out of bounds")
        return struct.unpack_from(fmt,self.data,pos)

    def u32(self,pos):return self.read("<I",pos)[0]

    def table(self,name,index):
        n,start,width=self.tables[name]
        require(0<=index<n,"DEX table index: "+name)
        return start+index*width

    def string(self,index):
        offset=self.u32(self.table("strings",index))
        _,pos=uleb(self.data,offset)
        end=self.data.find(b"\0",pos)
        require(end>=pos,"Unterminated DEX string")
        # Only ASCII descriptors/names are required. Other MUTF-8 bytes
        # are never interpreted as plugin identifiers.
        return self.data[pos:end].decode("ascii",errors="replace")

    def typ(self,index):return self.string(self.u32(self.table("types",index)))

    def proto(self,index):
        _,ret,params=self.read("<III",self.table("protos",index))
        if params:
            count=self.u32(params)
            require(count<=256,"Too many method parameters")
            args=[self.typ(self.read("<H",params+4+i*2)[0]) for i in range(count)]
        else:args=[]
        return args,self.typ(ret)

    def method(self,index):
        owner,proto,name=self.read("<HHI",self.table("methods",index))
        args,ret=self.proto(proto)
        return self.typ(owner),self.string(name),args,ret

    def find(self,descriptor):
        hits=[]
        for i in range(self.tables["classes"][0]):
            pos=self.table("classes",i)
            fields=self.read("<8I",pos)
            if self.typ(fields[0])==descriptor:hits.append(fields)
        require(len(hits)<=1,"Duplicate DEX class definition")
        return hits[0] if hits else None

    def encoded_methods(self,off):
        require(off>0,"Missing class data")
        counts=[]
        for _ in range(4):
            n,off=uleb(self.data,off);counts.append(n)
        require(sum(counts)<=1000000,"Invalid encoded class counts")
        for n in counts[:2]:
            for _ in range(n):
                _,off=uleb(self.data,off);_,off=uleb(self.data,off)
        result={}
        for count in counts[2:]:
            index=0
            for _ in range(count):
                d,off=uleb(self.data,off);index+=d
                access,off=uleb(self.data,off)
                code,off=uleb(self.data,off)
                require(index not in result,"Duplicate encoded method")
                result[index]=(access,code)
        return result

    def method_annotations(self,off,method_index):
        require(off>0,"Missing annotation directory")
        _,fields,methods,params=self.read("<4I",off)
        require(fields+methods+params<=1000000,"Invalid annotation counts")
        found=[]
        for i in range(methods):
            index,ann=self.read("<II",off+16+8*(fields+i))
            if index==method_index:found.append(ann)
        require(len(found)==1,"Missing/duplicate method annotation set")
        count=self.u32(found[0])
        require(0<count<=10000,"Invalid annotation set")
        result=[]
        for i in range(count):
            start=self.u32(found[0]+4+4*i)
            visibility=self.read("<B",start)[0]
            type_id,_=uleb(self.data,start+1)
            result.append((self.typ(type_id),visibility))
        return result

    def plugin(self,definition):
        require(definition is not None and self.typ(definition[2])==PARENT,"Wrong plugin superclass")
        require(definition[1]&1,"Plugin is not public")
        methods=self.encoded_methods(definition[6])
        required={"<init>":([GODOT],"V"),"getPluginName":([],STRING),"requestSnapshot":([],STRING)}
        verified={}
        for name,(args,ret) in required.items():
            matches=[]
            for index,(access,code) in methods.items():
                owner,m,args_actual,ret_actual=self.method(index)
                if (owner,m,args_actual,ret_actual)==(PLUGIN,name,args,ret):
                    matches.append((index,access,code))
            require(len(matches)==1,"Missing/ambiguous required plugin method: "+name)
            index,access,code=matches[0]
            require(access&1 and not access&8 and 0<code<len(self.data),"Invalid executable public instance method: "+name)
            verified[name]={"parameters":args,"return":ret,"access_flags":access,"code_offset":code}
            if name=="requestSnapshot":
                annotations=self.method_annotations(definition[5],index)
                require(annotations.count((ANNOT,1))==1,"Missing runtime UsedByGodot annotation")
                verified[name]["runtime_used_by_godot"]=True
        return {"class":PLUGIN,"superclass":PARENT,"methods":verified}


def plugin_inventory(apk,expected):
    dex={n:raw for n,raw in apk.items() if re.fullmatch(r"classes(?:[0-9]+)?\.dex",n)}
    require(dex,"No DEX files")
    hits=[]
    for name,raw in sorted(dex.items()):
        d=Dex(raw)
        definition=d.find(PLUGIN)
        if definition:hits.append((name,d,definition))
    require(len(hits)==int(expected),"Unexpected plugin class definition count")
    if not expected:return {"dex_files":len(dex),"plugin_present":False}
    name,d,definition=hits[0]
    return {"dex_files":len(dex),"plugin_present":True,"member":name,"dex_sha256":sha(d.data),**d.plugin(definition)}


def decoded(container,name):return container[name].decode("utf-8").strip()


def build(container,source):
    require(decoded(container,"source_commit.txt")==source,"Wrong build source")
    raw=container[APK]
    require(decoded(container,"apk.sha256").split()==[sha(raw),APK],"Wrong APK digest")
    for name in ("battle","pending"):
        filename=name+"-reference.json"
        require(decoded(container,name+"-reference.sha256").split()==[sha(container[filename]),filename],"Reference SHA mismatch")
    return raw


def sources(checkout,container,commit):
    entries=set()
    for line in decoded(container,"main-source.sha256").splitlines():
        m=re.fullmatch(r"([a-f0-9]{64})  ([A-Za-z0-9_./-]+)",line)
        require(m is not None,"Malformed source receipt")
        value,name=m.groups()
        safe_path(name);require(name not in entries,"Duplicate source receipt")
        require(sha(subprocess.check_output(["git","show",commit+":"+name],cwd=checkout))==value,"Git source mismatch: "+name)
        entries.add(name)
    require(len(entries)==103,"Unexpected declared source count")


def audit(old,new,evidence,checkout,out):
    a,b=build(old,OLD),build(new,NEW)
    require(sha(a)=="e6d7768d70cddf7e50b027612f061204ab1ddd3cdcdf4ca7a696f3081e618eb7","Wrong earlier APK")
    for container,commit in ((old,OLD),(new,NEW)):sources(checkout,container,commit)
    require(set(subprocess.check_output(["git","diff","--name-only",OLD,NEW],cwd=checkout,text=True).splitlines())==DELTA,"Unexpected game tree delta")
    require(decoded(evidence,"source_commit.txt")==NEW and new["main-source.sha256"]==evidence["main-source.sha256"],"Build receipt mismatch")
    require(decoded(evidence,"apk.sha256").split()==[sha(b),"build/"+APK],"Build APK receipt mismatch")
    require(old["battle-reference.json"]==new["battle-reference.json"],"Battle reference changed")
    previous,current=map(json.loads,(old["pending-reference.json"],new["pending-reference.json"]))
    require({k:v for k,v in previous.items() if k!="points"}=={k:v for k,v in current.items() if k!="points"},"Game state changed")
    changed={k for k in previous["points"] if previous["points"][k]!=current["points"][k]}
    require("end_initial" in changed and changed<={"end_initial","cancel_a"},"Unexpected action geometry changes")
    require(current["points"]["end_initial"][1]<previous["points"]["end_initial"][1],"End-turn not moved above system bar")
    old_apk,new_apk=archive(a),archive(b)
    require(set(n for n in old_apk if n.startswith("lib/") and n.endswith(".so"))==
            set(n for n in new_apk if n.startswith("lib/") and n.endswith(".so"))==NATIVE,"Native library inventory changed")
    require(all(old_apk[n]==new_apk[n] for n in NATIVE),"Native library bytes changed")
    require(not any(n.endswith("TarvokaSafeInsets.java") for n in new_apk),"Java source leaked")
    require("assets/scripts/ui/MobileSafeRect.gdc" in new_apk,"Missing compiled safe rect mapper")
    prep=json.loads(evidence["api36-safe-insets-preparation.json"])
    source=subprocess.check_output(["git","show",NEW+":tools/android/TarvokaSafeInsets.java"],cwd=checkout)
    require(prep["source_sha256"]==sha(source) and prep["class"]=="com.godot.game.TarvokaSafeInsets" and
            prep["plugin"]=="org.godotengine.plugin.v2.TarvokaSafeInsets" and prep["production_approved"] is False,
            "Wrong native preparation receipt")
    old_plugin=plugin_inventory(old_apk,False)
    new_plugin=plugin_inventory(new_apk,True)
    # Fail-closed checks against mutations of the real DEX, not synthetic
    # claims about the runtime. Recompute DEX checksums only for semantic probes.
    raw=new_apk[new_plugin["member"]]
    mutations=[]
    def reject(name,fn):
        try:fn()
        except ValueError:mutations.append(name)
        else:raise ValueError("Accepted DEX mutation: "+name)
    reject("corrupt_header",lambda:Dex(raw[:10]))
    changed_raw=bytearray(raw);changed_raw[-1]^=1
    reject("corrupt_payload",lambda:Dex(bytes(changed_raw)))
    d=Dex(raw);definition=d.find(PLUGIN)
    def no_annotation():
        mutated=list(definition);mutated[5]=0
        d.plugin(mutated)
    reject("missing_annotation_directory",no_annotation)
    reject("duplicate_plugin",lambda:plugin_inventory({**new_apk,"classes99.dex":raw},True))
    reject("missing_plugin",lambda:plugin_inventory(old_apk,True))
    out.mkdir(parents=True,exist_ok=True)
    (out/"old.apk").write_bytes(a);(out/"new.apk").write_bytes(b)
    report={"status":"PASS","scope":"pinned APK bytecode and provenance only","archive_pins":PINS,
            "old_apk_sha256":sha(a),"new_apk_sha256":sha(b),"old_plugin":old_plugin,"new_plugin":new_plugin,
            "declared_source_entries_per_build":103,"source_delta":sorted(DELTA),
            "native_sha256":{n:sha(new_apk[n]) for n in sorted(NATIVE)},
            "battle_reference_identical":True,"pending_game_states_identical":True,
            "changed_reference_points":{k:{"old":previous["points"][k],"new":current["points"][k]} for k in sorted(changed)},
            "dex_mutations_rejected":mutations,"runtime_certified":False,"physical_arm64_certified":False,"production_approved":False}
    print(json.dumps(report,indent=2))


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("old","new","evidence","out"):p.add_argument("--"+name,type=Path,required=True)
    p.add_argument("--checkout",type=Path,default=Path("."))
    a=p.parse_args()
    audit(outer(a.old,"old"),outer(a.new,"new"),outer(a.evidence,"evidence"),a.checkout,a.out)


if __name__=="__main__":main()
