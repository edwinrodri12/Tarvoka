import io
import struct
import unittest
import warnings
import zipfile

import audit_godot43_export_variability as qa


def u32(x):
    return struct.pack('<I', x)


def u64(x):
    return struct.pack('<Q', x)


def string(x):
    raw = x.encode()+b'\0'
    return u32(len(raw))+raw


def scene(name='a1234', body=b'fixture'):
    raw = b'RSRC'+struct.pack('<5I',0,0,4,3,6)+string('PackedScene')+u64(0)+u32(3)+u64(2**64-1)+b'\0'*44
    raw += u32(1)+string('script')+u32(1)+string('Script')+string('res://scripts/Main.gd')+u64(2**64-1)
    raw += u32(1)+string('local://PackedScene_'+name)
    return raw+u64(len(raw)+8)+string('PackedScene')+body+b'RSRC'


def gdc(word=1, body=b'tokens fixture'):
    return b'GDSC'+u32(100)+u32(0)+struct.pack('<5I',1,1,1,word,1)+body


def cache(uid, path='res://assets/texture.png'):
    raw=path.encode()
    return u32(1)+u64(uid)+u32(len(raw))+raw


def metadata(uid, path='res://.godot/imported/texture.ctex'):
    return ('[remap]\nimporter="texture"\ntype="CompressedTexture2D"\nuid="'+qa.uid_text(uid)+'"\npath="'+path+'"\n').encode()+b'\0'


def archive(rows):
    raw=io.BytesIO()
    with zipfile.ZipFile(raw,'w') as z:
        for n,v in rows.items():z.writestr(n,v)
    return zipfile.ZipFile(raw)


class VariabilityTests(unittest.TestCase):
    def fixture(self):
        a={'assets/scripts/Main.gdc':gdc(1),'assets/scripts/Main.gd.remap':b'remap',
           'assets/Main.scn':scene('a1234'),'assets/assets/texture.png.import':metadata(123),
           qa.UID_CACHE:cache(123),'assets/.godot/imported/texture.ctex':b'texture',
           'AndroidManifest.xml':b'manifest'}
        a.update({n:b'old signature' for n in qa.SIGNATURES})
        b=dict(a,**{'assets/scripts/Main.gdc':gdc(2),'assets/Main.scn':scene('b5678'),
                    'assets/assets/texture.png.import':metadata(456),qa.UID_CACHE:cache(456)})
        b.update({n:b'new signature' for n in qa.SIGNATURES})
        return a,b

    def compare(self,a,b):
        with archive(a) as x, archive(b) as y:return qa.compare(x,y)

    def test_classification(self):
        row=self.compare(*self.fixture())
        self.assertEqual(row['changed_entries'],7)
        self.assertEqual(row['categories'],{'signature_metadata':3,'tokenizer_unused_word':1,'sole_internal_scene_name':1,'texture_uid':1,'uid_cache':1})

    def test_token_payload_changes_rejected(self):
        a,b=self.fixture();b['assets/scripts/Main.gdc']=gdc(2,b'changed')
        with self.assertRaisesRegex(ValueError,'tokenizer content'):self.compare(a,b)
        for raw in (b'GDSC',b'GDSC'+u32(101)+u32(0)+b'x'*20,b'GDSC'+u32(100)+u32(20)+b'invalid'):
            with self.assertRaises(ValueError):qa.gdc(raw)

    def test_scene_changes_rejected(self):
        a,b=self.fixture();b['assets/Main.scn']=scene('b5678',b'changed')
        with self.assertRaisesRegex(ValueError,'scene content'):self.compare(a,b)
        for raw in (scene('INVALID'),scene()[:-4],scene().replace(b'local://',b'other://')):
            with self.assertRaises(ValueError):qa.scene(raw)

    def test_uid_mapping_rejected(self):
        a,b=self.fixture();b['assets/assets/texture.png.import']=metadata(789)
        with self.assertRaisesRegex(ValueError,'UID/cache mismatch'):self.compare(a,b)
        b['assets/assets/texture.png.import']=metadata(456,'res://.godot/imported/other.ctex')
        with self.assertRaisesRegex(ValueError,'mapping changed'):self.compare(a,b)
        b['assets/assets/texture.png.import']=metadata(456)
        b[qa.UID_CACHE]=cache(456,'res://assets/other.png')
        with self.assertRaisesRegex(ValueError,'path inventory'):self.compare(a,b)
        with self.assertRaises(ValueError):qa.uid_cache(cache(123)+b'extra')
        with self.assertRaises(ValueError):qa.uid_cache(u32(2)+cache(123)[4:]*2)

    def test_unknown_content_or_inventory_rejected(self):
        for name in ('AndroidManifest.xml','assets/.godot/imported/texture.ctex'):
            a,b=self.fixture();b[name]=b'changed'
            with self.assertRaisesRegex(ValueError,'Unclassified'):self.compare(a,b)
        a,b=self.fixture();b['assets/other']=b'x'
        with self.assertRaisesRegex(ValueError,'inventory differs'):self.compare(a,b)

    def test_unsafe_archive_rejected(self):
        a,b=self.fixture();b['assets/../escape']=b'x'
        with self.assertRaisesRegex(ValueError,'Unsafe'):self.compare(a,b)
        raw=io.BytesIO()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore',UserWarning)
            with zipfile.ZipFile(raw,'w') as z:z.writestr('one',b'x');z.writestr('one',b'y')
        with zipfile.ZipFile(raw) as z:
            with self.assertRaisesRegex(ValueError,'Invalid APK ZIP'):qa.inventory(z)


if __name__=='__main__':unittest.main()
