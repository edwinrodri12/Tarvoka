import hashlib
import os
import struct
import tempfile
import unittest
import zipfile
from pathlib import Path

from audit_godot43_release_cross_abi import audit, normalized_gdc, normalized_scene, uid_cache, normalize_import, uid_number


def u32(n):return struct.pack('<I',n)
def u64(n):return struct.pack('<Q',n)
def string(s):
    raw=s.encode()+b'\0'
    return u32(len(raw))+raw


def gdc(reserved=b'abcd',tail=b'tokens'):
    return b'GDSC'+u32(100)+u32(0)+bytes(12)+reserved+bytes(4)+tail


def scene(root='local://PackedScene_abc12',tail=b'properties',external_uid=2**64-1,internal_count=1):
    header=b'RSRC'+b''.join(u32(n) for n in (0,0,4,3,6))+string('PackedScene')+u64(0)+u32(3)+u64(2**64-1)+bytes(44)
    header+=u32(1)+string('script')+u32(1)+string('Script')+string('res://scripts/example.gd')+u64(external_uid)+u32(internal_count)+string(root)
    return header+u64(len(header)+8)+string('PackedScene')+tail


def cache(rows):
    return u32(len(rows))+b''.join(u64(n)+u32(len(p.encode()))+p.encode() for p,n in rows)


class CrossAbiTests(unittest.TestCase):
    def test_only_unused_tokenizer_field(self):
        self.assertEqual(normalized_gdc(gdc()),normalized_gdc(gdc(b'wxyz')))
        self.assertNotEqual(normalized_gdc(gdc()),normalized_gdc(gdc(tail=b'other')))
        for raw in (b'GDSC',b'BAD!'+gdc()[4:],gdc()[:4]+u32(101)+gdc()[8:]):
            with self.assertRaises(ValueError):normalized_gdc(raw)

    def test_only_single_root_scene_id(self):
        self.assertEqual(normalized_scene(scene()),normalized_scene(scene('local://PackedScene_zy987')))
        self.assertNotEqual(normalized_scene(scene()),normalized_scene(scene(tail=b'changed')))
        for raw in (scene(external_uid=17),scene(internal_count=2),scene(tail=b'local://PackedScene_abc12')):
            with self.assertRaises(ValueError):normalized_scene(raw)

    def test_exact_uid_cache_association(self):
        path='assets/a.png.import'
        raw=b'uid="uid://b"\npath="res://.godot/a.ctex"\n'
        other=raw.replace(b'uid://b',b'uid://c')
        self.assertEqual(uid_number(b'b'),1)
        a=uid_cache(cache([('res://assets/a.png',1)]))
        b=uid_cache(cache([('res://assets/a.png',2)]))
        self.assertEqual(normalize_import(raw,path,a),normalize_import(other,path,b))
        with self.assertRaises(ValueError):normalize_import(other,path,a)
        for malformed in (cache([('res://a',1),('res://b',1)]),cache([('res://a',1)])+b'x',cache([('res://a',0)])):
            with self.assertRaises(ValueError):uid_cache(malformed)


@unittest.skipUnless(os.getenv('TARVOKA_ARM_RELEASE_ARCHIVE') and os.getenv('TARVOKA_X86_RELEASE_ARCHIVE'),'exact real artifacts not supplied')
class ActualCrossAbiTests(unittest.TestCase):
    def test_all_real_resources(self):
        with tempfile.TemporaryDirectory() as tmp:
            paths=[]
            for env,pin in [('TARVOKA_ARM_RELEASE_ARCHIVE','b41f632213fd801ea54fe022dddbfe025a5f0b92f52d6df1c6baefdaadecdc70'),('TARVOKA_X86_RELEASE_ARCHIVE','ae567cfc1ff8089edb23635ee25092303b6c95d4e96caa5b05d263ebcb75894a')]:
                source=Path(os.environ[env]);self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(),pin)
                dest=Path(tmp)/(env+'.aab')
                with zipfile.ZipFile(source) as z:dest.write_bytes(z.read('TARVOKA-api36-release-qa.aab'))
                paths.append(dest)
            row=audit(*paths)
            self.assertEqual(row['resource_entries'],1301)
            self.assertEqual(row['remap_entries'],648)
            self.assertEqual(row['uid_cache_entries'],14)
            self.assertEqual(row['counts'],{'identical':796,'unused_tokenizer_header_only':438,'validated_import_uid_only':14,'single_root_scene_id_only':52,'uid_cache_same_paths':1})
