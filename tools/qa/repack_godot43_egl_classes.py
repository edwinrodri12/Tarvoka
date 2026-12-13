#!/usr/bin/env python3
"""QA-only class splice into the exact historical Android APK.

The original engine, resources, manifest and all non-target DEX bytes are
kept. Both variants use the same smali round trip of the one target DEX.
Rebuilt Java is allowed to replace only the exact GLSurfaceView class group.
This is an experimental package, never a production Android template.
"""
import argparse
import difflib
import hashlib
import io
import json
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile
from pathlib import Path

from patch_godot43_egl_surface import inventory, dex_entries, nondex_entries, signature_entry, sha, require

PREFIX="Lorg/godotengine/godot/gl/GLSurfaceView"
MARKER=b"TARVOKA_EGL_QA"
API="23"  # historical APK uses DEX035
# Exact archived mismatch (run 49082137579, artifact 16663963811).
# AOSP DEX static_values_off: omitted static fields get type-appropriate 0/null.
# VALUE_BOOLEAN 0 is false. Do not generalize this exception to any other class.
KNOWN_DEFAULT = dict(name="org/godotengine/godot/utils/GLUtils.smali",
    before_sha256="f10ae56e572276b9cd13bdbd059ed97bd6a23af7ff033904aa644d5474fb67d9",
    after_sha256="9b0df71d43c03d07b39b9f60bf66862407748cee3d3b6732e03cb3a96db8922c")
EXPLICIT_FALSE = b".field public static final DEBUG:Z = false\n"
IMPLICIT_FALSE = b".field public static final DEBUG:Z\n"


def known_static_default(name, before, after):
    return (name == KNOWN_DEFAULT["name"] and sha(before) == KNOWN_DEFAULT["before_sha256"]
            and sha(after) == KNOWN_DEFAULT["after_sha256"] and before.count(EXPLICIT_FALSE) == 1
            and before.replace(EXPLICIT_FALSE, IMPLICIT_FALSE, 1) == after)


def class_descriptors(data):
    require(data[:4]==b"dex\n" and len(data)>=112,"Invalid DEX header")
    def u32(off): return struct.unpack_from("<I",data,off)[0]
    require(u32(32)==len(data) and u32(36)==112 and u32(40)==0x12345678,"Invalid DEX bounds")
    sn,so,tn,to,cn,co=(u32(off) for off in (56,60,64,68,96,100))
    require(so+4*sn<=len(data) and to+4*tn<=len(data) and co+32*cn<=len(data),"Invalid DEX tables")
    result=set()
    for i in range(cn):
        idx=u32(co+32*i)
        require(idx<tn,"Invalid class type index")
        sid=u32(to+4*idx)
        require(sid<sn,"Invalid descriptor index")
        off=u32(so+4*sid)
        require(off<len(data),"Invalid descriptor offset")
        for _ in range(5):
            require(off<len(data),"Invalid descriptor length")
            v=data[off];off+=1
            if v<128:break
        else:raise ValueError("Invalid descriptor length")
        end=data.find(b"\0",off)
        require(end>off,"Invalid class descriptor string")
        name=data[off:end].decode("utf-8")
        require(name.startswith("L") and name.endswith(";") and name not in result,"Invalid or duplicate class descriptor")
        result.add(name)
    return result


def gl_group(classes):
    return {name for name in classes if name.startswith(PREFIX+"$") or name==PREFIX+";"}


def class_inventory(dex):
    owners={}
    for name,data in dex.items():
        for cls in class_descriptors(data):
            require(cls not in owners,"Duplicate class across DEX: "+cls)
            owners[cls]=name
    return owners


def smali_path(cls):
    return cls[1:-1]+".smali"


def run_java(cp,main,*args):
    print("QA smali command:",main,*map(str,args),flush=True,file=__import__("sys").stderr)
    subprocess.run(["java","-cp",cp,main,*map(str,args)],check=True,timeout=180)


def disassemble(cp,dex,out):
    # JCommander 1.x takes separate tokens for explicit boolean arity.
    run_java(cp,"org.jf.baksmali.Main","disassemble","-a",API,"--debug-info","false",
             "--accessor-comments","false","--sequential-labels","-o",out,dex)
    require(out.is_dir() and any(out.rglob("*.smali")),"Disassembler emitted no class files")


def assemble(cp,root,out):
    run_java(cp,"org.jf.smali.Main","assemble","--api",API,"-o",out,root)
    require(out.is_file() and out.stat().st_size>=112,"Assembler emitted no DEX")


def listing(root):
    return {p.relative_to(root).as_posix():p.read_bytes() for p in root.rglob("*.smali")}


def abi(raw):
    """Check class hierarchy and externally visible non-synthetic declarations.

    Private members and generated accessors are internal to the replaced
    class group. All ordinary package/public/protected members stay stable.
    """
    result=set()
    for line in raw.decode("utf-8").splitlines():
        line=line.strip()
        if line.startswith((".class ", ".super ", ".implements ")):
            result.add(line)
        elif line.startswith((".method ", ".field ")):
            signature=line.split(" = ",1)[0]
            tokens=signature.split()
            if "private" not in tokens and "synthetic" not in tokens:
                result.add(" ".join(tokens))
    return result


def verify_group(original,stock,patched,group):
    expected={smali_path(cls) for cls in group}
    require(expected and expected<=set(original) and expected<=set(stock) and expected<=set(patched),
            "Incomplete historical/stock/patched GL class group")
    for name in sorted(expected):
        orig,old,new=map(abi,(original[name],stock[name],patched[name]))
        require(orig==old==new,"GL class ABI mismatch: "+name+" historical-only="+repr(sorted(orig-old))+" rebuilt-only="+repr(sorted(old-orig))+" patch-delta="+repr(sorted(old^new)))
    require(any(stock[n]!=patched[n] for n in expected),"No patched GL bytecode")
    require(not any(MARKER in original[n] or MARKER in stock[n] for n in expected)
            and any(MARKER in patched[n] for n in expected),"Experimental marker mismatch")
    return expected


def write_apk(historical,out,name,dex):
    require(not out.exists() and out.resolve()!=historical.resolve(),"Refusing existing or in-place output")
    raw=historical.read_bytes()
    original=inventory(raw)
    require(name in dex_entries(original),"Missing target historical DEX")
    with zipfile.ZipFile(io.BytesIO(raw)) as src, zipfile.ZipFile(out,"w") as dst:
        for entry in src.infolist():
            if not signature_entry(entry.filename):
                dst.writestr(entry,dex if entry.filename==name else src.read(entry))
    result=inventory(out.read_bytes())
    require(nondex_entries(result)==nondex_entries(original),"Historical non-DEX content changed")
    require(dex_entries(result)==dict(dex_entries(original),**{name:dex}),"Historical DEX outside target changed")
    return sha(out.read_bytes())


def repack(historical,stock,patched,cp,control_out,patched_out):
    require(not control_out.exists() and not patched_out.exists()
            and control_out.resolve()!=patched_out.resolve(),"Refusing existing outputs")
    hist=dex_entries(inventory(historical.read_bytes()))
    st=dex_entries(inventory(stock.read_bytes()))
    pa=dex_entries(inventory(patched.read_bytes()))
    hi,si,pi=map(class_inventory,(hist,st,pa))
    group=gl_group(hi)
    require(group==gl_group(si)==gl_group(pi) and PREFIX+"$GLThread;" in group,
            "GL class descriptor group differs")
    require(len({hi[c] for c in group})==1,"Historical GL group crosses DEX boundaries")
    target=hi[PREFIX+"$GLThread;"]
    require(hist[target][:8]==b"dex\n035\0","Unexpected historical DEX version")
    with tempfile.TemporaryDirectory(prefix="tarvoka-gl-class-splice-") as temp:
        root=Path(temp)
        def unpack(label,entries,owners):
            result={}
            for name in sorted({owners[c] for c in group}):
                dex=root/(label+"-"+name);dex.write_bytes(entries[name])
                folder=root/(label+"-"+name+"-smali")
                disassemble(cp,dex,folder)
                for cls in group:
                    path=smali_path(cls)
                    if owners[cls]==name:
                        result[path]=(folder/path).read_bytes()
                if label=="historical":return folder,listing(folder)
            return None,result
        original_dir,original=unpack("historical",hist,hi)
        _,stock_gl=unpack("stock",st,si)
        _,patched_gl=unpack("patched",pa,pi)
        names=verify_group(original,stock_gl,patched_gl,group)
        # Control is the historical class definitions, round-tripped with
        # the same assembler. Patched variant changes only these GL files.
        patched_dir=root/"patched-smali";shutil.copytree(original_dir,patched_dir)
        for name in names:(patched_dir/name).write_bytes(patched_gl[name])
        control_dex=root/"control.dex";new_dex=root/"patched.dex"
        assemble(cp,original_dir,control_dex);assemble(cp,patched_dir,new_dex)
        control_bytes=control_dex.read_bytes();new_bytes=new_dex.read_bytes()
        require(class_descriptors(control_bytes)==class_descriptors(new_bytes)==class_descriptors(hist[target]),
                "Reassembled class inventory changed")
        for label,file in (("control",control_dex),("new",new_dex)):
            disassemble(cp,file,root/(label+"-verify"))
        verify_control=listing(root/"control-verify");verify_patch=listing(root/"new-verify")
        require(set(original)==set(verify_control)==set(verify_patch),"Reassembled smali inventory changed")
        equivalent_defaults=verify_roundtrip(original,verify_control)
        require(all(verify_control[n]==verify_patch[n] for n in original if n not in names),
                "Non-GL class changed during splice")
        require(all(verify_patch[n]==patched_gl[n] for n in names),"Patched GL round-trip differs")
        require(MARKER not in control_bytes and MARKER in new_bytes,"Reassembled marker mismatch")
        control_sha=write_apk(historical,control_out,target,control_bytes)
        patched_sha=write_apk(historical,patched_out,target,new_bytes)
        return dict(schema=1,status="PASS",historical_sha256=sha(historical.read_bytes()),target_dex=target,
                    historical_target_sha256=sha(hist[target]),control_target_sha256=sha(control_bytes),
                    patched_target_sha256=sha(new_bytes),control_unsigned_sha256=control_sha,
                    patched_unsigned_sha256=patched_sha,gl_classes=sorted(group),
                    unchanged_target_classes=len(original)-len(names),unchanged_other_dex=len(hist)-1,
                    historical_control_default_equivalences=equivalent_defaults,
                    historical_nondex_entries=len(nondex_entries(inventory(historical.read_bytes()))),
                    scope="QA class splice; no production template or hardware certification")


def verify_roundtrip(original, rebuilt, diagnostics=None):
    """Allow only the pinned default-boolean equivalence; preserve all other differences."""
    removed=sorted(set(original)-set(rebuilt))
    added=sorted(set(rebuilt)-set(original))
    changed=sorted(n for n in set(original)&set(rebuilt) if original[n]!=rebuilt[n])
    equivalents=[dict(KNOWN_DEFAULT) for n in changed if known_static_default(n,original[n],rebuilt[n])]
    mismatches=[n for n in changed if not known_static_default(n,original[n],rebuilt[n])]
    if diagnostics is not None and (removed or added or mismatches):
        diagnostics=Path(diagnostics)
        diagnostics.mkdir(parents=True,exist_ok=False)
        rows=[]
        for i,name in enumerate(mismatches,1):
            before,after=original[name],rebuilt[name]
            stem=f"class-{i:04d}"
            (diagnostics/(stem+".before.smali")).write_bytes(before)
            (diagnostics/(stem+".after.smali")).write_bytes(after)
            delta=b"".join(difflib.diff_bytes(difflib.unified_diff,
                before.splitlines(keepends=True),after.splitlines(keepends=True),
                fromfile=b"original",tofile=b"roundtrip"))
            (diagnostics/(stem+".diff")).write_bytes(delta)
            rows.append(dict(name=name,stem=stem,before_sha256=sha(before),after_sha256=sha(after),diff_sha256=sha(delta)))
        (diagnostics/"report.json").write_text(json.dumps(dict(schema=1,status="FAIL",
            removed=removed,added=added,mismatches=rows,known_default_equivalences=equivalents),indent=2)+"\n")
    require(not removed and not added,"Preflight smali inventory changed")
    require(not mismatches,"Historical round-trip differs: "+repr(mismatches[:10]))
    return equivalents


def preflight(historical,cp,diagnostics=None):
    """Exercise the real historical target before compiling any new template."""
    dex=dex_entries(inventory(historical.read_bytes()))
    owners=class_inventory(dex)
    target=owners[PREFIX+"$GLThread;"]
    with tempfile.TemporaryDirectory(prefix="tarvoka-smali-preflight-") as tmp:
        root=Path(tmp);original=root/"original.dex";original.write_bytes(dex[target])
        disassemble(cp,original,root/"source")
        result=root/"roundtrip.dex";assemble(cp,root/"source",result)
        require(class_descriptors(result.read_bytes())==class_descriptors(dex[target]),"Preflight class inventory changed")
        disassemble(cp,result,root/"verify")
        a,b=listing(root/"source"),listing(root/"verify")
        equivalents=verify_roundtrip(a,b,diagnostics)
        return dict(schema=1,status="PASS",target_dex=target,classes=len(a),
                    historical_sha256=sha(historical.read_bytes()),roundtrip_sha256=sha(result.read_bytes()),
                    known_default_equivalences=equivalents)


def compare(historical,control,patched):
    h,a,b=(inventory(p.read_bytes()) for p in (historical,control,patched))
    hd,ad,bd=map(dex_entries,(h,a,b))
    require(nondex_entries(h)==nondex_entries(a)==nondex_entries(b),"Historical non-DEX bytes differ")
    require(set(hd)==set(ad)==set(bd),"DEX inventory differs")
    owners=class_inventory(hd)
    target=owners[PREFIX+"$GLThread;"]
    require(all(hd[n]==ad[n]==bd[n] for n in hd if n!=target),"Non-target DEX changed")
    require(class_inventory(hd)==class_inventory(ad)==class_inventory(bd),"APK class inventory differs")
    require(ad[target]!=bd[target] and MARKER not in ad[target] and MARKER in bd[target],"Experimental DEX marker mismatch")
    return dict(schema=1,status="PASS",historical_sha256=sha(historical.read_bytes()),control_sha256=sha(control.read_bytes()),
                patched_sha256=sha(patched.read_bytes()),target_dex=target,unchanged_other_dex=len(hd)-1,
                historical_nondex_entries=len(nondex_entries(h)),native_libraries_identical=True,assets_identical=True,
                historical_nondex_identical=True,class_inventory_identical=True)


def main():
    p=argparse.ArgumentParser(description=__doc__);s=p.add_subparsers(dest="command",required=True)
    a=s.add_parser("repack")
    for name in ("historical","stock","patched"):a.add_argument(name,type=Path)
    a.add_argument("classpath")
    for name in ("control_out","patched_out"):a.add_argument(name,type=Path)
    p0=s.add_parser("preflight");p0.add_argument("historical",type=Path);p0.add_argument("classpath")
    p0.add_argument("--diagnostics-dir",type=Path)
    b=s.add_parser("compare")
    for name in ("historical","control","patched"):b.add_argument(name,type=Path)
    args=p.parse_args()
    try:
        if args.command=="preflight": result=preflight(args.historical,args.classpath,args.diagnostics_dir)
        elif args.command=="repack": result=repack(args.historical,args.stock,args.patched,args.classpath,args.control_out,args.patched_out)
        else: result=compare(args.historical,args.control,args.patched)
        print(json.dumps(result,indent=2))
    except (ValueError,OSError,KeyError,struct.error,subprocess.SubprocessError,zipfile.BadZipFile) as e:
        p.exit(1,"Historical GL splice failed: "+str(e)+"\n")


if __name__=="__main__":main()
