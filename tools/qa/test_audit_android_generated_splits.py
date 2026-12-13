"""Synthetic split sets; SDK and bundletool calls mocked in orchestration."""
import json
import struct
import tempfile
import unittest
import warnings
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path
from unittest.mock import patch

import audit_android_generated_splits as qa
from test_audit_android_16k_pages import elf
from test_audit_android_release_candidate import xml, axml
from test_audit_android_generated_universal import SIGN, PIN


def split_xml(split, package='com.edwinrodri12.tarvoka', version=2):
    strings=['manifest','package',package,qa.ANDROID,'versionCode','split',split]
    def chunk(kind,header,body):return struct.pack('<HHI',kind,header,len(body)+8)+body
    data=b'';offsets=[]
    for s in strings:
        offsets.append(len(data));data+=bytes([len(s),len(s)])+s.encode()+b'\0'
    data+=b'\0'*(-len(data)%4)
    pool=chunk(1,28,struct.pack('<5I',len(strings),0,0x100,28+len(strings)*4,0)+struct.pack('<'+'I'*len(strings),*offsets)+data)
    def attr(ns,n,t,v):return struct.pack('<IIIHBBI',ns,n,0xffffffff,8,0,t,v)
    start=chunk(0x102,16,struct.pack('<IIII6H',1,0xffffffff,0xffffffff,0,20,20,3,0,0,0)+attr(0xffffffff,1,3,2)+attr(3,4,0x10,version)+attr(0xffffffff,5,3,6))
    end=chunk(0x103,16,struct.pack('<4I',1,0xffffffff,0xffffffff,0))
    return chunk(3,8,pool+start+end)


class SplitTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name);self.aab=self.root/'game.aab';self.apks=self.root/'game.apks'
        self.base=self.root/'base-master.apk';self.arm=self.root/'base-arm64_v8a.apk';self.pack=self.root/'installTime-master.apk'
        self.paths=[self.base,self.arm,self.pack]
        self.native={f'lib/arm64-v8a/{n}':elf() for n in ('libgodot_android.so','libc++_shared.so')}
        target='assets/.godot/exported/123/export-'+'a'*32+'-Main.scn'
        self.assets={'assets/project.binary':b'project','assets/scenes/Main.tscn.remap':f'[remap]\n\npath="res://{target[7:]}"\n'.encode(),target:b'scene','assets/game':b'game'}
        self.base_rows={'AndroidManifest.xml':axml(),'assets/sdk.txt':b'sdk'}
        self.arm_rows={'AndroidManifest.xml':split_xml('config.arm64_v8a'),**self.native}
        self.pack_rows={'AndroidManifest.xml':split_xml('installTime'),**self.assets}
        self.aab_rows={'base/manifest/AndroidManifest.xml':xml(),'installTime/manifest/AndroidManifest.xml':b'fixture','base/assets/sdk.txt':b'sdk',**{'base/'+n:v for n,v in self.native.items()},**{'installTime/'+n:v for n,v in self.assets.items()}}
        self.write(self.aab,self.aab_rows)
        self.reset()
        self.manifest=qa.manifest_policy(ET.fromstring(xml()),1)
        self.spec={'supportedAbis':['arm64-v8a'],'supportedLocales':['en','es'],'screenDensity':420,'sdkVersion':36}

    def write(self,path,rows,aligned=True,compressed=False):
        with zipfile.ZipFile(path,'w') as z:
            for n,raw in rows.items():
                info=zipfile.ZipInfo(n)
                if n.startswith('lib/'):
                    info.compress_type=zipfile.ZIP_DEFLATED if compressed else zipfile.ZIP_STORED
                    if aligned:
                        pad=(-z.fp.tell()-30-len(n)-4)%qa.PAGE
                        info.extra=struct.pack('<HH',0xcafe,pad)+b'\0'*pad
                z.writestr(info,raw)

    def reset(self):
        self.write(self.base,self.base_rows);self.write(self.arm,self.arm_rows);self.write(self.pack,self.pack_rows)

    def collect(self,paths=None):return qa.collect(self.aab,self.paths if paths is None else paths,self.manifest,1)

    def test_exact_payload_and_binary_manifests(self):
        row=self.collect();self.assertEqual(set(row['splits']),{'','config.arm64_v8a','installTime'})
        self.assertEqual(row['game_assets']['module_counts'],{'base':1,'installTime':4})
        self.assertEqual(set(row['native_sha256']),set(self.native))
        self.assertEqual(row,self.collect(list(reversed(self.paths))))

    def test_missing_extra_duplicate_or_moved_assets(self):
        for rows in ({n:v for n,v in self.pack_rows.items() if n!='assets/game'},dict(self.pack_rows,**{'assets/game':b'changed'}),dict(self.pack_rows,**{'assets/extra':b'extra'}),dict(self.pack_rows,**{'assets/sdk.txt':b'sdk'})):
            self.write(self.pack,rows)
            with self.assertRaises(ValueError):self.collect()
        self.write(self.pack,{n:v for n,v in self.pack_rows.items() if n!='assets/game'})
        self.write(self.base,dict(self.base_rows,**{'assets/game':b'game'}))
        with self.assertRaisesRegex(ValueError,'ownership'):self.collect()

    def test_native_abi_alignment_and_exact_bytes(self):
        name=next(iter(self.native))
        for rows,opts in (({n:v for n,v in self.arm_rows.items() if n!=name},{}),(dict(self.arm_rows,**{name:elf(4096)}),{}),(dict(self.arm_rows,**{name:elf(memsz=256)}),{}),(dict(self.arm_rows,**{'lib/x86_64/other.so':elf(machine=62)}),{}),(self.arm_rows,{'aligned':False}),(self.arm_rows,{'compressed':True})):
            self.write(self.arm,rows,**opts)
            with self.assertRaises(ValueError):self.collect()

    def test_split_identity_version_and_presence(self):
        for raw in (split_xml('installTime',version=3),split_xml('installTime',package='wrong'),split_xml('config.arm64_v8a'),split_xml('other')):
            self.write(self.pack,dict(self.pack_rows,**{'AndroidManifest.xml':raw}))
            with self.assertRaises(ValueError):self.collect()
        self.reset()
        for paths in (self.paths[1:],self.paths[:2]):
            with self.assertRaisesRegex(ValueError,'Missing base or install-time'):self.collect(paths)

    def test_device_spec_strict_types(self):
        self.assertEqual(qa.device_spec(json.dumps(self.spec).encode(),24),self.spec)
        for key,value in [('sdkVersion',True),('sdkVersion',23),('supportedAbis',['arm64-v8a','x86_64']),('supportedLocales',['en','en']),('screenDensity',0)]:
            with self.assertRaises(ValueError):qa.device_spec(json.dumps(dict(self.spec,**{key:value})).encode(),24)
        with self.assertRaises(ValueError):qa.device_spec(b'{"sdkVersion":36,"sdkVersion":35}',24)

    def make_set(self,extra=None):
        self.write(self.apks,{'toc.pb':b'fixture',**{'splits/'+p.name:p.read_bytes() for p in self.paths},**(extra or {})})

    def test_archive_member_identity(self):
        self.make_set();rows=qa.archive_members(self.apks)
        self.assertTrue(all(len(rows[(p.name,qa.sha256(p))])==1 for p in self.paths))
        self.make_set({'other/'+self.base.name:self.base.read_bytes()})
        self.assertEqual(len(qa.archive_members(self.apks)[(self.base.name,qa.sha256(self.base))]),2)
        self.make_set({'../escape.apk':b'x'})
        with self.assertRaisesRegex(ValueError,'Unsafe'):qa.archive_members(self.apks)
        self.make_set()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(self.apks,'a') as z:z.writestr('toc.pb',b'duplicate')
        with self.assertRaisesRegex(ValueError,'Duplicate'):qa.archive_members(self.apks)

    def execute_fixture(self,fail=None):
        self.make_set({'other/'+self.base.name:self.base.read_bytes()} if fail=='ambiguous' else None)
        jar=self.root/'fixture.jar';jar.write_bytes(b'jar');spec=self.root/'device.json';spec.write_text(json.dumps(self.spec))
        tools=self.root/'tools';tools.mkdir(exist_ok=True)
        for n in ('apksigner','zipalign'):(tools/n).write_bytes(b'tool')
        pre=self.root/'pre';pre.mkdir(exist_ok=True);marker=pre/'execution.json';marker.write_bytes(b'marker')
        delivery=self.collect()['game_assets'];bound=dict(aab_sha256=qa.sha256(self.aab),execution_sha256=qa.sha256(marker),game_asset_inventory_sha256=delivery['asset_inventory_sha256'])
        if fail=='delivery':delivery=dict(delivery,asset_inventory_sha256='0'*64)
        static=pre/'release-preflight.json';static.write_text(json.dumps(dict(schema=1,status='PASS',manifest=self.manifest,game_delivery=delivery,native_libraries={'base/'+n:{} for n in self.native})))
        bound['receipts']={static.name:qa.sha256(static)}
        def tool(path,*args):
            if path=='java':
                out=Path(next(a[13:] for a in args if isinstance(a,str) and a.startswith('--output-dir=')))
                for p in self.paths:(out/p.name).write_bytes(p.read_bytes()+ (b'altered' if fail=='substitution' and p==self.base else b''))
                return ''
            if fail=='signature' and path.name=='apksigner':return SIGN.replace(PIN,'c'*64)
            if fail=='mutation' and path.name=='zipalign':spec.write_text('{}')
            return SIGN if path.name=='apksigner' else ''
        with patch.object(qa,'verify',return_value=bound),patch.object(qa,'run_tool',side_effect=tool) as calls:
            row=qa.audit(self.aab,self.apks,spec,jar,qa.sha256(jar),'b'*64,PIN,1,pre,tools)
            self.assertEqual(calls.call_count,7)
            return row

    def test_orchestration_and_failures(self):
        self.assertEqual(self.execute_fixture()['status'],'PASS')
        for fail in ('ambiguous','substitution','delivery','signature','mutation'):
            with self.subTest(fail=fail),self.assertRaises(ValueError):self.execute_fixture(fail)


if __name__=='__main__':unittest.main()
