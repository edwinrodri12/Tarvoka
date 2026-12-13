#!/usr/bin/env python3
"""Check 16 KiB ELF PT_LOAD and stored-native ZIP alignment of a built APK.

A PASS is static alignment only; verify the final AAB/generated APKs and
run on a genuine 16 KiB device separately. Compressed .so ZIP offsets are
not direct-mapping offsets and cannot repair a 4 KiB ELF.
"""
import argparse
import hashlib
import io
import json
import re
import struct
import zipfile
from pathlib import Path

def need(ok, msg):
    if not ok:
        raise ValueError(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()

PAGE = 16384
MACHINES = {'arm64-v8a':183, 'x86_64':62}


def load_segments(raw, machine):
    need(len(raw)>=64 and raw[:7]==b'\x7fELF\x02\x01\x01', 'Invalid ELF64 header')
    kind, actual, version, _, phoff, _, _, ehsize, phsize, count, _, _, _ = struct.unpack_from('<HHIQQQIHHHHHH',raw,16)
    need((kind,actual,version,ehsize,phsize)==(3,machine,1,64,56) and 0<count<65535 and 64<=phoff<=len(raw)-count*56,
         'Invalid ELF program header table or architecture')
    segments=[]
    for i in range(count):
        kind, flags, offset, address, _, filesz, memsz, alignment = struct.unpack_from('<IIQQQQQQ',raw,phoff+i*56)
        if kind != 1:
            continue
        need(filesz<=memsz and offset<=len(raw) and filesz<=len(raw)-offset and address+memsz<2**64, 'Invalid PT_LOAD bounds')
        aligned = alignment>=PAGE and alignment&(alignment-1)==0 and offset%alignment==address%alignment
        segments.append(dict(index=i,offset=offset,vaddr=address,file_size=filesz,memory_size=memsz,alignment=alignment,aligned=aligned))
    need(bool(segments), 'Missing PT_LOAD segments')
    return segments


def local_data_offset(raw, item):
    at=item.header_offset
    need(0<=at<=len(raw)-30 and raw[at:at+4]==b'PK\x03\x04', 'Invalid ZIP local header')
    name_size, extra_size=struct.unpack_from('<HH',raw,at+26)
    start=at+30+name_size+extra_size
    need(start<=len(raw) and item.compress_size<=len(raw)-start, 'Invalid ZIP native data bounds')
    return start


def audit(raw):
    rows={}
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        need(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None, 'Invalid APK ZIP')
        for item in z.infolist():
            name=item.filename
            if not name.startswith('lib/') or not name.endswith('.so'):
                continue
            m=re.fullmatch(r'lib/(arm64-v8a|x86_64)/[^/]+\.so',name)
            need(m is not None, 'Unsupported native library ABI or path: '+name)
            need(item.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED), 'Unsupported native ZIP compression')
            segments=load_segments(z.read(item),MACHINES[m[1]])
            start=local_data_offset(raw,item)
            stored=item.compress_type==zipfile.ZIP_STORED
            zip_aligned=start%PAGE==0 if stored else None
            rows[name]=dict(segments=segments,elf_aligned=all(s['aligned'] for s in segments),
                            zip_storage='stored' if stored else 'deflated',zip_data_offset=start,
                            zip_aligned=zip_aligned,passed=all(s['aligned'] for s in segments) and zip_aligned is not False)
    need('lib/arm64-v8a/libgodot_android.so' in rows,'Missing ARM64 Godot runtime')
    return dict(schema=1,status='PASS' if all(r['passed'] for r in rows.values()) else 'FAIL',apk_sha256=sha(raw),
                page_size=PAGE,libraries=rows,scope='Static APK ELF and direct-map ZIP alignment only; not AAB, install or device certification')


def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('apk',type=Path);args=p.parse_args()
    try:
        report=audit(args.apk.read_bytes())
        print(json.dumps(report,indent=2))
        return 0 if report['status']=='PASS' else 1
    except (OSError,ValueError,struct.error,zipfile.BadZipFile) as exc:
        p.exit(2,'Android page alignment audit failed: '+str(exc)+'\n')


if __name__=='__main__':raise SystemExit(main())
