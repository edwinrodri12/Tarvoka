#!/usr/bin/env python3
"""Static Play release preflight for TARVOKA APKs and AABs.
Not a signature, device, Play Console or generated split APK certification.
APK metadata is read from binary XML; AAB metadata uses pinned bundletool.
"""
import argparse
import hashlib
import io
import json
import re
import struct
import subprocess
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

from audit_android_16k_pages import audit as apk_alignment, load_segments, MACHINES
from audit_android_release_receipts import unique_object, reject_constant
from audit_android_bundle_delivery import audit_delivery

ANDROID = 'http://schemas.android.com/apk/res/android'
PACKAGE = 'com.edwinrodri12.tarvoka'
MAX_MANIFEST = 2 * 1024 * 1024
NONE = 0xffffffff


def need(ok, message):
    if not ok:
        raise ValueError(message)


def chunk(raw, at, end):
    need(at + 8 <= end, 'Truncated XML chunk')
    kind, header, size = struct.unpack_from('<HHI', raw, at)
    need(8 <= header <= size <= end-at and size % 4 == 0, 'Invalid XML chunk bounds')
    return kind, header, size


def string_pool(raw, at, header, size):
    need(header == 28, 'Unsupported XML string pool header')
    count, styles, flags, start, style_start = struct.unpack_from('<5I', raw, at+8)
    need(styles == 0 and style_start == 0 and 28+4*count <= start <= size, 'Unsupported XML string pool layout')
    need(count <= 100000, 'Too many XML strings')
    end = at+size
    def length(pos, wide):
        width = 2 if wide else 1
        need(pos+width <= end, 'Truncated XML string length')
        value = int.from_bytes(raw[pos:pos+width], 'little'); pos += width
        mask = 0x8000 if wide else 0x80
        if value & mask:
            need(pos+width <= end, 'Truncated extended XML string length')
            value = ((value & (mask-1)) << (width*8)) | int.from_bytes(raw[pos:pos+width], 'little')
            pos += width
        return value, pos
    strings = []
    for i in range(count):
        pos = at+start+struct.unpack_from('<I',raw,at+28+4*i)[0]
        need(at+start <= pos < end, 'Invalid XML string offset')
        units, pos = length(pos, not flags & 0x100)
        if flags & 0x100:
            n,pos = length(pos,False); encoding='utf-8'; terminator=b'\0'
        else:
            n=units*2; encoding='utf-16-le'; terminator=b'\0\0'
        need(pos+n+len(terminator)<=end and raw[pos+n:pos+n+len(terminator)]==terminator, 'Truncated XML string')
        value=raw[pos:pos+n].decode(encoding)
        need(len(value.encode('utf-16-le'))//2==units and '\0' not in value, 'Invalid XML string length')
        strings.append(value)
    return strings


def binary_manifest(raw):
    need(8 <= len(raw) <= MAX_MANIFEST, 'Invalid manifest size')
    kind,header,size=chunk(raw,0,len(raw))
    need((kind,header,size)==(3,8,len(raw)), 'Not a supported binary Android manifest')
    strings=None; stack=[]; root=None; at=8
    def st(index):
        need(strings is not None and index < len(strings), 'Invalid XML string index')
        return strings[index]
    def name(ns, index):
        return st(index) if ns==NONE else '{'+st(ns)+'}'+st(index)
    while at < len(raw):
        kind,header,size=chunk(raw,at,len(raw)); end=at+size
        if kind==1:
            need(strings is None and root is None, 'Duplicate XML string pool')
            strings=string_pool(raw,at,header,size)
        elif kind==0x180:
            need(strings is not None and root is None and header==8, 'Invalid XML resource map')
        elif kind in (0x100,0x101):
            need(header==16 and size==24, 'Invalid XML namespace chunk')
        elif kind==0x102:
            need(header==16 and size>=36, 'Invalid XML start element')
            ns,idx,offset,asize,count=struct.unpack_from('<IIHHH',raw,at+16)
            begin=at+16+offset
            need(offset>=20 and asize==20 and begin+count*asize==end, 'Invalid XML attributes')
            tag=name(ns,idx); attrs={}
            for j in range(count):
                ans,aid,rawidx,vsize,res,typ,value=struct.unpack_from('<IIIHBBI',raw,begin+j*20)
                key=name(ans,aid)
                need(vsize==8 and res==0 and key not in attrs, 'Invalid or duplicate XML attribute')
                if typ==3: val=st(value)
                elif typ==0x12:
                    need(value in (0,1,NONE), 'Invalid XML boolean'); val='false' if value==0 else 'true'
                elif typ in (0x10,0x11): val=str(value)
                else: val='@unsupported:'+str(typ)+':'+str(value)
                attrs[key]=val
            node=ET.Element(tag,attrs)
            if stack: stack[-1].append(node)
            else:
                need(root is None, 'Multiple XML roots'); root=node
            stack.append(node)
        elif kind==0x103:
            need(header==16 and size==24 and bool(stack), 'Invalid XML end element')
            need(stack.pop().tag==name(*struct.unpack_from('<II',raw,at+16)), 'Mismatched XML closing element')
        else: raise ValueError('Unsupported manifest XML chunk: '+hex(kind))
        at=end
    need(root is not None and not stack and at==len(raw), 'Incomplete XML document')
    return root


def manifest_policy(root, previous=0):
    need(root.tag=='manifest', 'Invalid manifest root')
    sdk=root.findall('uses-sdk'); app=root.findall('application')
    need(len(sdk)==len(app)==1, 'Expected one uses-sdk and application')
    def attr(node,key,default=None): return node.get('{'+ANDROID+'}'+key,default)
    def number(node,key):
        value=attr(node,key,''); need(re.fullmatch(r'[0-9]{1,10}',value), 'Invalid manifest integer: '+key)
        return int(value)
    def boolean(node,key):
        value=attr(node,key,'false'); need(value in ('true','false'), 'Invalid manifest boolean: '+key)
        return value=='true'
    package=root.get('package',''); version=number(root,'versionCode'); target=number(sdk[0],'targetSdkVersion'); minimum=number(sdk[0],'minSdkVersion')
    debug=boolean(app[0],'debuggable'); test=boolean(app[0],'testOnly')
    issues=[]
    if package!=PACKAGE: issues.append('wrong_package')
    if not 0 < version <= 2100000000 or version<=previous: issues.append('version_code_not_increasing_or_invalid')
    if target<36: issues.append('target_sdk_below_36')
    if not 1<=minimum<=target: issues.append('invalid_min_sdk')
    if debug: issues.append('debuggable')
    if test: issues.append('test_only')
    return dict(package=package,version_code=version,target_sdk=target,min_sdk=minimum,debuggable=debug,test_only=test,issues=issues)


def bundle_native(z):
    rows={}
    for item in z.infolist():
        n=item.filename
        if not n.endswith('.so') or '/lib/' not in n: continue
        m=re.fullmatch(r'[A-Za-z0-9_]+/lib/(arm64-v8a|x86_64)/[^/]+\.so',n)
        need(m is not None, 'Unsupported AAB native library path: '+n)
        seg=load_segments(z.read(item),MACHINES[m[1]])
        rows[n]=dict(alignments=[s['alignment'] for s in seg],passed=all(s['aligned'] for s in seg))
    for lib in ('libgodot_android.so','libc++_shared.so'):
        need('base/lib/arm64-v8a/'+lib in rows,'Missing ARM64 base library: '+lib)
    return rows


def bundletool(jar,path,*args):
    p=subprocess.run(['java','-jar',str(jar),*args,'--bundle='+str(path)],check=True,capture_output=True,timeout=180)
    return p.stdout


def sha_file(path):
    with path.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()


def audit(path,previous=0,jar=None,jar_sha=None):
    path=Path(path).resolve(); digest=sha_file(path); extra={}; issues=[]
    need(0<=previous<=2100000000,'Invalid previously published version code')
    if path.suffix=='.apk':
        with zipfile.ZipFile(path) as z:
            need(len(z.namelist())==len(set(z.namelist())) and z.testzip() is None,'Invalid APK ZIP')
            need(z.getinfo('AndroidManifest.xml').file_size<=MAX_MANIFEST,'Oversized manifest')
            manifest=manifest_policy(binary_manifest(z.read('AndroidManifest.xml')),previous)
        align=apk_alignment(path.read_bytes()); extra['native_alignment']=align
        if align['status']!='PASS': issues.append('native_alignment')
        issues.append('not_aab')
    elif path.suffix=='.aab':
        need(jar is not None and isinstance(jar_sha,str) and re.fullmatch(r'[0-9a-f]{64}',jar_sha),'Pinned bundletool jar and SHA-256 required')
        jar=Path(jar).resolve(); need(sha_file(jar)==jar_sha,'Bundletool SHA-256 mismatch')
        with zipfile.ZipFile(path) as z:
            names=z.namelist(); need(len(names)==len(set(names)) and z.testzip() is None,'Invalid AAB ZIP')
            need({'BundleConfig.pb','base/manifest/AndroidManifest.xml'}<=set(names),'Missing AAB metadata')
            native=bundle_native(z)
        bundletool(jar,path,'validate')
        root=ET.fromstring(bundletool(jar,path,'dump','manifest','--module=base'))
        manifest=manifest_policy(root,previous)
        delivery=audit_delivery(path,bundletool(jar,path,'dump','manifest','--module=installTime'),manifest['package'])
        config=json.loads(bundletool(jar,path,'dump','config'),object_pairs_hook=unique_object,parse_constant=reject_constant)
        align=config.get('optimizations',{}).get('uncompressNativeLibraries',{}).get('alignment')
        extra.update(native_libraries=native,bundle_page_alignment=align,bundletool_sha256=jar_sha,bundletool_validated=True,game_delivery=delivery)
        if not all(r['passed'] for r in native.values()): issues.append('native_alignment')
        # Conservative direct-map release policy: don't approve compressed fallback here.
        if align not in ('PAGE_ALIGNMENT_16K','PAGE_ALIGNMENT_64K'): issues.append('bundle_alignment_not_16k')
        need(sha_file(jar)==jar_sha,'Bundletool changed during validation')
    else: raise ValueError('Expected .apk or .aab')
    need(sha_file(path)==digest,'Candidate changed during validation')
    issues=manifest['issues']+issues
    return dict(schema=1,status='PASS' if not issues else 'FAIL',sha256=digest,manifest=manifest,issues=issues,**extra,
                scope='Static preflight only; signing, generated APKs, physical 16 KiB runtime and Play Console remain separate')


def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('candidate',type=Path)
    p.add_argument('--previous-version-code',type=int,default=0);p.add_argument('--bundletool',type=Path);p.add_argument('--bundletool-sha256')
    a=p.parse_args()
    try:
        row=audit(a.candidate,a.previous_version_code,a.bundletool,a.bundletool_sha256)
        print(json.dumps(row,indent=2));return 0 if row['status']=='PASS' else 1
    except (OSError,ValueError,KeyError,TypeError,struct.error,zipfile.BadZipFile,ET.ParseError,subprocess.SubprocessError) as exc:
        p.exit(2,'Release preflight error: '+str(exc)+'\n')


if __name__=='__main__':raise SystemExit(main())
