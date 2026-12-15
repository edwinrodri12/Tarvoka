#!/usr/bin/env python3
"""Negative tests on actual binary XML; no rewritten APK is installed or signed."""
import argparse
import io
import struct
import unittest
import zipfile
from pathlib import Path
import audit_api36_manifest_identity as audit


def chunks(raw):
    pos=8
    while pos<len(raw):
        kind,header,size=struct.unpack_from('<HHI',raw,pos)
        yield kind,pos,header,size
        pos+=size


def attributes(raw,name):
    index=list(audit.RESOURCE_MAP).index(name)
    for kind,pos,header,size in chunks(raw):
        if kind!=0x102:continue
        start,width,count=struct.unpack_from('<HHH',raw,pos+24)
        for i in range(count):
            at=pos+16+start+width*i
            if struct.unpack_from('<I',raw,at+4)[0]==index:
                yield at


class IdentityTests(unittest.TestCase):
    def mutate(self,at,fmt,value,reason):
        changed=bytearray(self.raw)
        struct.pack_into(fmt,changed,at,value)
        with self.assertRaisesRegex(ValueError,reason):
            audit.identity(changed)

    def test_all_actual_apks(self):
        report=audit.audit_archives(self.paths)
        self.assertEqual(report['status'],'PASS')
        self.assertEqual(len({r['manifest_sha256'] for r in report['candidates'].values()}),1)
        for row in report['candidates'].values():
            self.assertEqual(row['framework_resource_ids'],41)
            self.assertEqual(row['typed_attributes'],72)
            self.assertTrue(row['launcher_back_enabled'])
        self.assertFalse(report['production_approved'])
        self.assertFalse(report['runtime_certified'])

    def test_resource_id_corruption_without_text_change(self):
        pos=next(p+h for k,p,h,s in chunks(self.raw) if k==0x180)
        for name in ('targetSdkVersion','debuggable','name','value','enableOnBackInvokedCallback'):
            with self.subTest(name=name):
                self.mutate(pos+4*list(audit.RESOURCE_MAP).index(name),'<I',0x01010000,'Framework resource map identity differs')

    def test_namespace_start_and_end_mismatch(self):
        for kind in (0x100,0x101):
            pos=next(p for k,p,h,s in chunks(self.raw) if k==kind)
            self.mutate(pos+20,'<I',0,'Wrong Android namespace identity')

    def test_android_attribute_removed_from_namespace(self):
        at=next(attributes(self.raw,'targetSdkVersion'))
        self.mutate(at,'<I',audit.NONE,'Unexpected unqualified')

    def test_wrong_attribute_type(self):
        for name,value_type in [('targetSdkVersion',0x11),('debuggable',0x10),('name',0x10)]:
            with self.subTest(name=name):
                self.mutate(next(attributes(self.raw,name))+15,'<B',value_type,'Wrong typed attribute')

    def test_noncanonical_bool_and_wrong_back_value(self):
        self.mutate(next(attributes(self.raw,'debuggable'))+16,'<I',1,'Noncanonical boolean')
        self.mutate(next(attributes(self.raw,'enableOnBackInvokedCallback'))+16,'<I',0,'Wrong launcher-only Back')

    def test_raw_string_index_mismatch(self):
        self.mutate(next(attributes(self.raw,'name'))+8,'<I',audit.NONE,'Raw string index differs')

    def test_actual_sdk_value_and_debug_policy(self):
        self.mutate(next(attributes(self.raw,'targetSdkVersion'))+16,'<I',35,'Wrong package or SDK')
        self.mutate(next(attributes(self.raw,'debuggable'))+16,'<I',0,'Not disposable debug')

    def test_bad_attribute_special_index(self):
        pos=next(p for k,p,h,s in chunks(self.raw) if k==0x102)
        self.mutate(pos+30,'<H',1,'Unsupported typed attribute layout')

    def test_truncation_and_wrong_archive(self):
        with self.assertRaises(ValueError):audit.identity(self.raw[:-1])
        with self.assertRaisesRegex(ValueError,'Wrong exact APK archive'):
            audit.audit_archives({**self.paths,'hud':self.paths['menu']})


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for role in audit.PINS:p.add_argument(role,type=Path)
    IdentityTests.paths=vars(p.parse_args())
    with zipfile.ZipFile(IdentityTests.paths['resize']) as z:
        with zipfile.ZipFile(io.BytesIO(z.read(audit.APK))) as a:
            IdentityTests.raw=a.read('AndroidManifest.xml')
    unittest.main(argv=[__file__],verbosity=2)
