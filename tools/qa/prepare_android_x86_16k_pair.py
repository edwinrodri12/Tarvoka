#!/usr/bin/env python3
"""Build/verify an x86_64 experimental APK pair from an exact archived QA APK.
The fresh candidate native hashes originate from the trusted build, not an
independent prior binary pin. No ARM64 or runtime certification.
"""
import argparse
import hashlib
import io
import json
import struct
import tempfile
import zipfile
from pathlib import Path

from prepare_android_16k_apk_pair import need, digest, sha, elf_contract, SIGNATURES
from audit_qa_apk_signatures import audit_apk

ORIGINAL = 'e32af87f039b45fa780eea984407fe605b9890e637afe6a9015d45ff8b99f293'
NAMES = ('libgodot_android.so', 'libc++_shared.so')
LIBS = {'lib/x86_64/' + n for n in NAMES}
PAGE = 16384


def inventory(z):
    names = z.namelist()
    need(len(names) == len(set(names)) and z.testzip() is None, 'Invalid archive')
    need(all(n and not n.startswith('/') and '\\' not in n and '\x00' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Unsafe archive path')
    need({n for n in names if n.startswith('lib/') and n.endswith('.so')} == LIBS, 'Unexpected native ABI inventory')
    return set(names)


def payload(z, signature_names):
    names = inventory(z)
    need({n for n in names if n.startswith('META-INF/')} == signature_names, 'Unexpected signature metadata')
    return {n: sha(z.read(n)) for n in names-signature_names}


def elf_alignments(raw):
    need(len(raw)>=64 and raw[:7]==b'\x7fELF\x02\x01\x01', 'Invalid ELF64')
    kind, machine, version, _, off, _, _, eh, size, count, *_ = struct.unpack_from('<HHIQQQIHHHHHH',raw,16)
    need((kind,machine,version,eh,size)==(3,62,1,64,56) and 0<count<256 and 64<=off<=len(raw)-count*56, 'Invalid x86_64 ELF header')
    aligns=[]
    for i in range(count):
        k,_,pos,addr,_,files,mem,align=struct.unpack_from('<IIQQQQQQ',raw,off+i*56)
        if k==1:
            need(files<=mem and pos+files<=len(raw) and align>=4096 and align&(align-1)==0 and pos%align==addr%align, 'Invalid PT_LOAD')
            aligns.append(align)
    need(bool(aligns), 'Missing PT_LOAD')
    return aligns


def prepare(original, native, output):
    original,native,output=map(Path,(original,native,output))
    need(digest(original)==ORIGINAL,'Unexpected historical APK')
    need(not output.exists() and output.parent.is_dir(),'Output must be new')
    need({p.name for p in native.iterdir()}==set(NAMES),'Unexpected replacement inventory')
    new={n:(native/n).read_bytes() for n in NAMES}
    with zipfile.ZipFile(original) as a, tempfile.TemporaryDirectory() as tmp:
        old=payload(a,SIGNATURES)
        for n in NAMES:
            p=Path(tmp)/n;p.write_bytes(a.read('lib/x86_64/'+n))
            need(all(x==4096 for x in elf_alignments(p.read_bytes())), 'Unexpected control ELF alignment')
            need(all(x>=PAGE for x in elf_alignments(new[n])), 'Candidate not 16 KiB aligned')
            before,after=elf_contract(p),elf_contract(native/n)
            need(before['soname']==after['soname']==[n] and before['jni']==after['jni'],'JNI or SONAME changed')
            need(set(after['needed'])==set(before['needed'])|({'libm.so'} if n=='libc++_shared.so' else set()),'Unexpected DT_NEEDED')
        output.mkdir()
        for variant in ('control','backport'):
            with zipfile.ZipFile(output/(variant+'-unsigned.apk'),'x',allowZip64=False) as b:
                for item in a.infolist():
                    if item.filename in SIGNATURES:continue
                    data=new[Path(item.filename).name] if variant=='backport' and item.filename in LIBS else a.read(item)
                    info=zipfile.ZipInfo(item.filename,item.date_time);info.external_attr=item.external_attr
                    info.compress_type=zipfile.ZIP_STORED if item.filename in LIBS else item.compress_type
                    b.writestr(info,data)
        pins={'lib/x86_64/'+n:sha(new[n]) for n in NAMES}
    return verify(original,output/'control-unsigned.apk',output/'backport-unsigned.apk',pins)


def verify(original, control, backport, pins, certificate=None):
    need(digest(original)==ORIGINAL,'Unexpected historical APK')
    need(set(pins)==LIBS and all(isinstance(v,str) and len(v)==64 and all(c in '0123456789abcdef' for c in v) for v in pins.values()),'Invalid candidate pins')
    sigs={'META-INF/MANIFEST.MF','META-INF/TRIAL.SF','META-INF/TRIAL.RSA'} if certificate else set()
    with zipfile.ZipFile(original) as a:
        old=payload(a,SIGNATURES)
    rows={}
    for label,path in [('control',control),('backport',backport)]:
        raw=Path(path).read_bytes()
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            actual=payload(z,sigs)
            expected=old if label=='control' else dict(old,**pins)
            need(actual==expected,'Unexpected payload: '+label)
            if label=='backport':need({n for n in old if old[n]!=actual[n]}==LIBS,'Expected both native libraries changed')
            native={}
            for n in sorted(LIBS):
                item=z.getinfo(n);need(item.compress_type==zipfile.ZIP_STORED,'Native library compressed')
                nl,el=struct.unpack_from('<HH',raw,item.header_offset+26);start=item.header_offset+30+nl+el
                need(raw[item.header_offset:item.header_offset+4]==b'PK\x03\x04','Invalid local header')
                aligns=elf_alignments(z.read(n));need(all(x>=PAGE if label=='backport' else x==4096 for x in aligns),'Unexpected ELF alignment')
                if certificate:need(start%PAGE==0,'Native ZIP alignment failed')
                native[n]={'sha256':actual[n],'zip_offset':start,'elf_alignments':aligns}
        signature=audit_apk(raw) if certificate else None
        if certificate:need(signature['v2']['certificate_sha256']==certificate==signature['v3']['certificate_sha256'],'Unexpected signing certificate')
        rows[label]=dict(apk_sha256=sha(raw),native=native,signature=signature)
    return dict(schema=1,status='PASS',original_sha256=ORIGINAL,native_pins=pins,unchanged_payload_entries=len(old)-len(LIBS),variants=rows,scope='Experimental x86_64 static pair, not ARM64 or runtime approval')


def main():
    p=argparse.ArgumentParser(description=__doc__);sub=p.add_subparsers(dest='mode',required=True)
    a=sub.add_parser('prepare')
    for n in ('original','native','output'):a.add_argument(n,type=Path)
    b=sub.add_parser('verify')
    for n in ('original','control','backport','unsigned_receipt'):b.add_argument(n,type=Path)
    b.add_argument('certificate')
    args=p.parse_args()
    try:
        if args.mode=='prepare':row=prepare(args.original,args.native,args.output)
        else:row=verify(args.original,args.control,args.backport,json.loads(args.unsigned_receipt.read_text())['native_pins'],args.certificate)
        print(json.dumps(row,indent=2))
    except (OSError,ValueError,KeyError,TypeError,struct.error,zipfile.BadZipFile) as exc:p.exit(1,'x86_64 pair failed: '+str(exc)+'\n')


if __name__=='__main__':main()
