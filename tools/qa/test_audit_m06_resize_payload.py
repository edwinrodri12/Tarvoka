#!/usr/bin/env python3
"""Exercise actual pinned APK payload comparison and controlled mutations."""
import argparse
import struct
import unittest
from pathlib import Path
import audit_m06_resize_payload as audit


class PayloadTests(unittest.TestCase):
    def test_exact_actual_pair(self):
        r=audit.audit(self.old_path,self.new_path,self.evidence_path)
        self.assertEqual(r['members'],1421)
        self.assertEqual(set(r['changed_ui']),audit.UI)
        self.assertEqual(r['counts']['expected_ui_tokenizer_change'],3)
        self.assertEqual(r['counts']['unused_tokenizer_header_only'],435)
        self.assertTrue(r['references_identical'])
        self.assertFalse(r['runtime_certified'])
        self.assertFalse(r['production_approved'])

    def rejected(self,path,value,reason):
        altered=dict(self.new)
        altered[path]=value
        with self.assertRaisesRegex(ValueError,reason):
            audit.compare(self.old,altered)

    def test_extra_member(self):
        self.rejected('assets/foreign.bin',b'not expected','member inventory changed')

    def test_non_ui_tokenizer_change(self):
        path='assets/scripts/core/AIInfluence.gdc'
        # Rebuild a valid uncompressed tokenizer buffer but change its actual
        # payload, outside the narrowly exempted four unused header bytes.
        data=audit.normalized_gdc(self.new[path]);data=data[:12]+bytes(4)+data[12:]
        data=data[:-1]+bytes([data[-1]^1])
        self.rejected(path,b'GDSC'+struct.pack('<II',100,0)+data,'Unexpected tokenizer payload change')

    def test_scene_change_outside_internal_id(self):
        path=next(n for n in self.old if n.endswith('.scn') and self.old[n]!=self.new[n])
        raw=self.new[path]
        self.rejected(path,raw[:-1]+bytes([raw[-1]^1]),'Scene bytes changed outside root ID')

    def test_import_uid_change_without_cache(self):
        path=next(n for n in self.new if n.endswith('.import') and self.new[n]!=self.old[n])
        import re
        changed=re.sub(rb'uid="uid://[a-y0-8]+"',b'uid="uid://b"',self.new[path],count=1)
        self.rejected(path,changed,'Import UID/cache mismatch')

    def test_native_or_resource_change_rejected(self):
        for path in ('lib/x86_64/libgodot_android.so','assets/project.binary'):
            with self.subTest(path=path):
                raw=self.new[path]
                self.rejected(path,raw[:-1]+bytes([raw[-1]^1]),'Unexplained member change')

    def test_required_ui_changes_cannot_be_missing(self):
        with self.assertRaisesRegex(ValueError,'Expected exact three compiled UI changes'):
            audit.compare(self.old,self.old)


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    for name in ('old','new','evidence'):p.add_argument(name,type=Path)
    args=p.parse_args()
    PayloadTests.old_path,PayloadTests.new_path,PayloadTests.evidence_path=args.old,args.new,args.evidence
    PayloadTests.old=audit.archive(audit.pinned(args.old,audit.BASELINE)[audit.APK])
    PayloadTests.new=audit.archive(audit.pinned(args.new,audit.CANDIDATE)[audit.APK])
    unittest.main(argv=[__file__],verbosity=2)
