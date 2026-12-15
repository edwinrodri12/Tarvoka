#!/usr/bin/env python3
"""Narrow resource-identity audit of the three exact M06 x86 QA manifests.

Not an Android package-manager implementation. Enforces the observed aapt2
resource map and typed attribute layout, not a general Android XML schema.
The same QA package and registration policy is checked independently.
"""
import argparse
import hashlib
import io
import json
import struct
import zipfile
from pathlib import Path

ANDROID = "http://schemas.android.com/apk/res/android"
NONE = 0xffffffff
PACKAGE = "com.edwinrodri12.tarvoka.playableqa"
PLUGIN = "org.godotengine.plugin.v2.TarvokaSafeInsets"
CLASS = "com.godot.game.TarvokaSafeInsets"

def need(ok, why):
    if not ok:
        raise ValueError(why)

APK = 'TARVOKA-playable-emulator-qa.apk'
PINS = {
    'hud': '6b4f662ad091333dbf1bb5bc327c9eac2adfcc7da6134188e1ba66e4c4a473d6',
    'menu': 'e60643d9365753537f35715f44d72a62dd3b3f5a19575bb19e733c81ea43f875',
    'resize': 'b5afdde92cf21aee994e9e01536e4f0f7a61a17c1a4766c6892aaffb036fa27c',
}
# Observed complete ordered framework map of these aapt2 manifests.
RESOURCE_MAP = dict(zip(
    ('theme label icon name permission enabled debuggable exported process '
     'excludeFromRecents authorities grantUriPermissions launchMode screenOrientation configChanges '
     'value resource minSdkVersion versionCode versionName targetSdkVersion allowBackup glEsVersion '
     'smallScreens normalScreens largeScreens required installLocation xlargeScreens isGame '
     'extractNativeLibs resizeableActivity directBootAware appCategory compileSdkVersion '
     'compileSdkVersionCodename appComponentFactory shell hasFragileUserData '
     'requestLegacyExternalStorage enableOnBackInvokedCallback').split(),
    (0x01010000,0x01010001,0x01010002,0x01010003,0x01010006,0x0101000e,0x0101000f,
     0x01010010,0x01010011,0x01010017,0x01010018,0x0101001b,0x0101001d,0x0101001e,
     0x0101001f,0x01010024,0x01010025,0x0101020c,0x0101021b,0x0101021c,0x01010270,
     0x01010280,0x01010281,0x01010284,0x01010285,0x01010286,0x0101028e,0x010102b7,
     0x010102bf,0x010103f4,0x010104ea,0x010104f6,0x01010505,0x01010545,0x01010572,
     0x01010573,0x0101057a,0x01010594,0x0101059a,0x01010603,0x0101066c)))
BOOLEANS = set('enabled debuggable exported excludeFromRecents grantUriPermissions allowBackup smallScreens normalScreens largeScreens required xlargeScreens isGame extractNativeLibs resizeableActivity directBootAware shell hasFragileUserData requestLegacyExternalStorage enableOnBackInvokedCallback'.split())
STRINGS = set('name permission process authorities value versionName compileSdkVersionCodename appComponentFactory'.split())
INTEGERS = set('launchMode screenOrientation minSdkVersion versionCode targetSdkVersion installLocation appCategory compileSdkVersion'.split())
HEX = {'configChanges','glEsVersion'}
REFERENCES = {'theme','label','icon','resource'}
PLAIN = {'package':3,'platformBuildVersionCode':0x10,'platformBuildVersionName':0x10}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def identity(data):
    def read(fmt, at, limit=None):
        limit = len(data) if limit is None else limit
        need(0 <= at and at+struct.calcsize(fmt) <= limit <= len(data), 'Truncated manifest identity field')
        return struct.unpack_from(fmt,data,at)

    need(read('<HHI',0)==(3,8,len(data)), 'Wrong XML root')
    strings, resources, scope = None, None, None
    stack=[]
    pos=8
    attrs_total=0
    back=[]
    nodes=[]
    root_seen=False
    namespace_closed=False
    while pos < len(data):
        kind,header,size=read('<HHI',pos)
        end=pos+size
        need(8<=header<=size and end<=len(data) and size%4==0,'Invalid identity chunk')
        if kind==1:
            need(pos==8 and strings is None and header==28,'Unexpected string pool position')
            count,styles,flags,start,style_start=read('<5I',pos+8,end)
            need(0<count<=10000 and styles==flags==style_start==0 and header+4*count<=start<size,'Unsupported UTF16 string pool')
            strings=[]
            for i in range(count):
                off=read('<I',pos+header+i*4,end)[0]
                at=pos+start+off
                length=read('<H',at,end)[0]
                need(length<0x8000 and at+2+2*length+2<=end,'Invalid string length')
                value=data[at+2:at+2+2*length]
                need(data[at+2+2*length:at+4+2*length]==b'\0\0','Missing string terminator')
                strings.append(value.decode('utf-16le'))
            need(len(strings)==len(set(strings)),'Duplicate string pool entry')
        else:
            need(strings is not None,'Missing string pool')
            def string(index):
                need(index<len(strings),'Invalid identity string index')
                return strings[index]
            if kind==0x180:
                need(resources is None and scope is None and not root_seen and header==8 and size==8+4*len(RESOURCE_MAP),'Unexpected resource map shape')
                resources=list(read('<'+str(len(RESOURCE_MAP))+'I',pos+header,end))
                need(list(zip(strings[:len(resources)],resources))==list(RESOURCE_MAP.items()),'Framework resource map identity differs')
            elif kind in (0x100,0x101):
                need(resources is not None and header==16 and size==24,'Invalid namespace chunk')
                prefix,uri=read('<II',pos+16,end)
                need(string(prefix)=='android' and string(uri)==ANDROID,'Wrong Android namespace identity')
                if kind==0x100:
                    need(scope is None and not root_seen and not namespace_closed,'Duplicate/late namespace start')
                    scope=(prefix,uri)
                else:
                    need(scope==(prefix,uri) and root_seen and not stack and end==len(data),'Unbalanced namespace end')
                    scope=None
                    namespace_closed=True
            elif kind in (0x102,0x103):
                need(scope is not None and header==16 and size>=(36 if kind==0x102 else 24),'Element outside Android namespace scope')
                ns,name=read('<II',pos+16,end)
                need(ns==NONE,'Unexpected element namespace')
                tag=string(name)
                if kind==0x103:
                    need(size==24 and stack and stack.pop()==tag,'Unbalanced identity element')
                else:
                    if not stack:
                        need(not root_seen and tag=='manifest','Unexpected manifest root')
                        root_seen=True
                    start,width,count,id_index,class_index,style_index=read('<6H',pos+24,end)
                    need(start==20 and width==20 and not (id_index or class_index or style_index) and pos+16+start+width*count==end,'Unsupported typed attribute layout')
                    seen=set()
                    row={}
                    for i in range(count):
                        ans,aname,raw,vs,reserved,typ,value=read('<IIIHBBI',pos+16+start+i*width,end)
                        key=string(aname)
                        need(vs==8 and reserved==0 and key not in seen,'Invalid or duplicate typed attribute')
                        seen.add(key)
                        if ans==scope[1]:
                            need(aname<len(resources) and RESOURCE_MAP.get(key)==resources[aname],'Wrong framework attribute resource ID')
                            expected=0x12 if key in BOOLEANS else 3 if key in STRINGS else 0x10 if key in INTEGERS else 0x11 if key in HEX else 1 if key in REFERENCES else None
                        else:
                            need(ans==NONE and aname>=len(resources) and tag=='manifest' and key in PLAIN,'Unexpected unqualified or undeclared attribute')
                            expected=PLAIN[key]
                        need(typ==expected,'Wrong typed attribute: '+key)
                        if typ==3:
                            need(raw==value,'Raw string index differs: '+key)
                            row[key]=string(value)
                        else:
                            need(raw==NONE,'Unexpected raw typed value: '+key)
                            if typ==0x12:
                                need(value in (0,0xffffffff),'Noncanonical boolean: '+key)
                            row[key]=value
                        attrs_total+=1
                    if 'enableOnBackInvokedCallback' in row:
                        back.append((tuple(stack),tag,row.get('name'),row['enableOnBackInvokedCallback']))
                    nodes.append((tuple(stack),tag,row))
                    stack.append(tag)
            else:
                raise ValueError('Unsupported identity chunk: '+hex(kind))
        pos=end
    need(pos==len(data) and resources is not None and root_seen and namespace_closed and scope is None and not stack,'Incomplete manifest identity')
    need(back==[(('manifest','application'),'activity','com.godot.game.GodotApp',0xffffffff)],'Wrong launcher-only Back callback registration')
    def unique(path, tag):
        rows=[row for parent,name,row in nodes if parent==path and name==tag]
        need(len(rows)==1,'Missing or duplicate '+tag)
        return rows[0]
    manifest=unique((),'manifest')
    sdk=unique(('manifest',),'uses-sdk')
    app=unique(('manifest',),'application')
    need(manifest.get('package')==PACKAGE and sdk.get('targetSdkVersion')==36 and sdk.get('minSdkVersion')==21,'Wrong package or SDK')
    need(app.get('debuggable')==0xffffffff,'Not disposable debug package')
    need(not any(name.startswith('uses-permission') for _,name,_ in nodes),'Unexpected permission')
    metadata=[row for parent,name,row in nodes if parent==('manifest','application') and name=='meta-data' and row.get('name')==PLUGIN]
    need(len(metadata)==1 and metadata[0].get('value')==CLASS,'Wrong plugin registration')
    activities=[row for parent,name,row in nodes if parent==('manifest','application') and name=='activity' and row.get('name')=='com.godot.game.GodotApp']
    need(len(activities)==1 and activities[0].get('exported')==0xffffffff,'Wrong game activity')
    return dict(status='PASS',manifest_sha256=sha(data),package=PACKAGE,target_sdk=36,min_sdk=21,
                debuggable=True,permissions=0,plugin=PLUGIN,plugin_class=CLASS,
                framework_resource_ids=len(resources),typed_attributes=attrs_total,
                namespace_balanced=True,launcher_back_enabled=True,resource_identity_verified=True)


def audit_archives(paths):
    rows={}
    for role,pin in PINS.items():
        raw=Path(paths[role]).read_bytes()
        need(sha(raw)==pin,'Wrong exact APK archive: '+role)
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            need(z.namelist().count(APK)==1,'Missing or duplicate APK')
            with zipfile.ZipFile(io.BytesIO(z.read(APK))) as a:
                need(a.namelist().count('AndroidManifest.xml')==1,'Missing or duplicate manifest')
                rows[role]=identity(a.read('AndroidManifest.xml'))
    return dict(status='PASS',candidates=rows,production_approved=False,runtime_certified=False)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    for role in PINS:p.add_argument(role,type=Path)
    print(json.dumps(audit_archives(vars(p.parse_args())),indent=2))


if __name__=='__main__':main()
