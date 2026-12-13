"""Host fixtures; mocked bundletool output is never evidence of a real AAB."""
import json
import struct
import tempfile
import unittest
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path
from unittest.mock import patch

import audit_android_release_candidate as qa
from test_audit_android_16k_pages import elf
from test_audit_android_bundle_delivery import manifest as pack_manifest


def xml(target=36, version=2, debug='false', package=qa.PACKAGE, test='false'):
    return (f'<manifest xmlns:android="{qa.ANDROID}" package="{package}" android:versionCode="{version}">'
            f'<uses-sdk android:minSdkVersion="24" android:targetSdkVersion="{target}"/>'
            f'<application android:debuggable="{debug}" android:testOnly="{test}"/></manifest>').encode()


def axml(wide=False):
    strings=['manifest','uses-sdk','application',qa.ANDROID,'package',qa.PACKAGE,'versionCode','minSdkVersion','targetSdkVersion','debuggable']
    def ch(kind, header, body): return struct.pack('<HHI',kind,header,len(body)+8)+body
    def enc(s):
        if wide: return struct.pack('<H',len(s))+s.encode('utf-16-le')+b'\0\0'
        return bytes([len(s),len(s)])+s.encode()+b'\0'
    data=b''; offsets=[]
    for s in strings: offsets.append(len(data));data+=enc(s)
    data+=b'\0'*(-len(data)%4)
    pool=ch(1,28,struct.pack('<5I',len(strings),0,0 if wide else 0x100,28+len(strings)*4,0)+struct.pack('<'+'I'*len(strings),*offsets)+data)
    def attr(ns,n,t,v):return struct.pack('<IIIHBBI',ns,n,qa.NONE,8,0,t,v)
    def start(n,attrs):return ch(0x102,16,struct.pack('<IIII6H',1,qa.NONE,qa.NONE,n,20,20,len(attrs),0,0,0)+b''.join(attrs))
    def end(n):return ch(0x103,16,struct.pack('<4I',1,qa.NONE,qa.NONE,n))
    return ch(3,8,pool+start(0,[attr(qa.NONE,4,3,5),attr(3,6,0x10,2)])+start(1,[attr(3,7,0x10,24),attr(3,8,0x10,36)])+end(1)+start(2,[attr(3,9,0x12,0)])+end(2)+end(0))


class ReleaseCandidateTests(unittest.TestCase):
    def test_binary_manifest_utf8_and_utf16(self):
        for wide in (False,True):
            self.assertEqual(qa.manifest_policy(qa.binary_manifest(axml(wide))),qa.manifest_policy(ET.fromstring(xml())))

    def test_invalid_binary_manifest(self):
        raw=axml()
        for bad in (b'',raw[:-1],raw+b'\0'*4,raw[:12]+b'\xff'*4+raw[16:],raw[:-4]+b'\x02\0\0\0'):
            with self.subTest(length=len(bad)),self.assertRaises(ValueError): qa.binary_manifest(bad)

    def test_manifest_rejects_old_sdk_debug_test_wrong_id_and_version(self):
        row=qa.manifest_policy(ET.fromstring(xml(34,1,'true','other','true')),previous=1)
        self.assertEqual(set(row['issues']),{'wrong_package','version_code_not_increasing_or_invalid','target_sdk_below_36','debuggable','test_only'})
        self.assertEqual(qa.manifest_policy(ET.fromstring(xml()))['issues'],[])
        with self.assertRaises(ValueError):qa.manifest_policy(ET.fromstring(xml(debug='@bool/debug')))
        root=ET.fromstring(xml());root.append(ET.Element('uses-sdk'))
        with self.assertRaises(ValueError):qa.manifest_policy(root)

    def fixture(self,root,align=16384,extra=None):
        candidate=root/'test.aab';jar=root/'bundletool.jar';jar.write_bytes(b'fixture, not executable')
        entries={'BundleConfig.pb':b'config','base/manifest/AndroidManifest.xml':b'protobuf fixture',
                 'base/lib/arm64-v8a/libgodot_android.so':elf(align),'base/lib/arm64-v8a/libc++_shared.so':elf(align)}
        target='.godot/exported/123/export-'+'a'*32+'-Main.scn'
        entries.update({'installTime/manifest/AndroidManifest.xml':b'pack protobuf fixture',
                        'installTime/assets/project.binary':b'project',
                        'installTime/assets/scenes/Main.tscn.remap':f'[remap]\n\npath="res://{target}"\n'.encode(),
                        'installTime/assets/'+target:b'scene'})
        entries.update(extra or {})
        with zipfile.ZipFile(candidate,'w') as z:
            for n,v in entries.items():z.writestr(n,v)
        return candidate,jar,qa.sha_file(jar)

    def fake_bundletool(self,alignment='PAGE_ALIGNMENT_16K',manifest=None,pack=None):
        return patch.object(qa,'bundletool',side_effect=[b'',manifest or xml(),pack or pack_manifest(),json.dumps({'optimizations':{'uncompressNativeLibraries':{'alignment':alignment}}}).encode()])

    def test_aab_static_pass_and_old_alignment(self):
        with tempfile.TemporaryDirectory() as d:
            p,j,h=self.fixture(Path(d))
            with self.fake_bundletool() as tool:
                row=qa.audit(p,1,j,h)
                self.assertEqual(row['status'],'PASS');self.assertEqual(tool.call_count,4)
                self.assertEqual(row['game_delivery']['asset_entries'],3)
            with self.fake_bundletool('PAGE_ALIGNMENT_4K'):
                self.assertIn('bundle_alignment_not_16k',qa.audit(p,1,j,h)['issues'])
            p,j,h=self.fixture(Path(d),4096)
            with self.fake_bundletool():self.assertIn('native_alignment',qa.audit(p,1,j,h)['issues'])

    def test_bundletool_pin_before_execution_and_mutation(self):
        with tempfile.TemporaryDirectory() as d:
            p,j,h=self.fixture(Path(d))
            with self.fake_bundletool() as tool,self.assertRaisesRegex(ValueError,'SHA-256 mismatch'):
                qa.audit(p,0,j,'0'*64)
            self.assertEqual(tool.call_count,0)
            def changed(*args):
                p.write_bytes(b'changed');return b''
            with patch.object(qa,'bundletool',side_effect=[b'',xml(),pack_manifest(),b'{}']) as tool:
                original=qa.sha_file
                with patch.object(qa,'sha_file',side_effect=[original(p),h,h,'0'*64]),self.assertRaisesRegex(ValueError,'Candidate changed'):
                    qa.audit(p,0,j,h)

    def test_delivery_must_be_install_time_and_game_complete(self):
        with tempfile.TemporaryDirectory() as d:
            p,j,h=self.fixture(Path(d))
            with self.fake_bundletool(pack=pack_manifest('on-demand')):
                with self.assertRaisesRegex(ValueError,'install-time'):qa.audit(p,1,j,h)
            with zipfile.ZipFile(p) as z:
                entries={n:z.read(n) for n in z.namelist() if n!='installTime/assets/project.binary'}
            with zipfile.ZipFile(p,'w') as z:
                for n,v in entries.items():z.writestr(n,v)
            with self.fake_bundletool():
                with self.assertRaisesRegex(ValueError,'game asset'):qa.audit(p,1,j,h)

    def test_extra_native_module_is_checked(self):
        with tempfile.TemporaryDirectory() as d:
            p,j,h=self.fixture(Path(d),extra={'feature/lib/arm64-v8a/other.so':elf(4096)})
            with self.fake_bundletool():self.assertIn('native_alignment',qa.audit(p,0,j,h)['issues'])
            p,j,h=self.fixture(Path(d),extra={'feature/lib/armeabi-v7a/other.so':elf()})
            with self.assertRaisesRegex(ValueError,'Unsupported AAB native'):
                qa.audit(p,0,j,h)

    def test_apk_is_not_play_bundle(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'test.apk'
            with zipfile.ZipFile(p,'w',compression=zipfile.ZIP_DEFLATED) as z:
                z.writestr('AndroidManifest.xml',axml());z.writestr('lib/arm64-v8a/libgodot_android.so',elf())
            row=qa.audit(p,1)
            self.assertEqual(row['issues'],['not_aab'])


if __name__=='__main__':unittest.main()
