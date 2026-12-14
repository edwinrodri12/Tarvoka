import hashlib
import io
import json
import os
import struct
import tempfile
import unittest
import zipfile
import zlib
from pathlib import Path
import audit_api36_dex_delivery as a

BASE = b'''<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.edwinrodri12.tarvoka.releaseqa" android:versionCode="1" android:versionName="0.1.0"><uses-sdk android:minSdkVersion="23" android:targetSdkVersion="36"/><application android:extractNativeLibs="false" android:allowBackup="false"><activity android:name="com.godot.game.GodotApp" android:exported="true"><intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter></activity></application></manifest>'''
PACK = b'''<manifest xmlns:dist="http://schemas.android.com/apk/distribution" package="com.edwinrodri12.tarvoka.releaseqa" split="installTime"><dist:module dist:type="asset-pack"><dist:delivery><dist:install-time/></dist:delivery><dist:fusing dist:include="true"/></dist:module></manifest>'''
CONFIG = {'optimizations':{'uncompressNativeLibraries':{'enabled':True,'alignment':'PAGE_ALIGNMENT_16K'}}}


def dex(payload=b'fixture'):
    raw=bytearray(112)+payload;raw[:8]=b'dex\n035\0'
    struct.pack_into('<III',raw,32,len(raw),112,0x12345678)
    raw[12:32]=hashlib.sha1(raw[32:]).digest()
    struct.pack_into('<I',raw,8,zlib.adler32(raw[12:]))
    return bytes(raw)


def archive(rows):
    buf=io.BytesIO()
    with zipfile.ZipFile(buf,'w') as z:
        for k,v in rows.items():z.writestr(k,v)
    buf.seek(0);return buf


class DeliveryTests(unittest.TestCase):
    def test_release_identity_and_debug_rejection(self):
        self.assertFalse(a.identity(BASE,'release')['debuggable'])
        for old,new in ((b'releaseqa',b'bundleqa'),(b'versionCode="1"',b'versionCode="2"'),(b'targetSdkVersion="36"',b'targetSdkVersion="35"'),(b'minSdkVersion="23"',b'minSdkVersion="21"'),(b'allowBackup="false"',b'allowBackup="true"'),(b'extractNativeLibs="false"',b'extractNativeLibs="true"'),(b'<application ',b'<application android:debuggable="true" '),(b'<application ',b'<application android:testOnly="true" '),(b'exported="true"',b'exported="false"'),(b'GodotApp',b'OtherApp')):
            with self.subTest(old=old,new=new),self.assertRaises(ValueError):a.identity(BASE.replace(old,new),'release')

    def test_delivery_policy(self):
        self.assertTrue(a.delivery(PACK,CONFIG,'release')['fused'])
        for raw in (PACK.replace(b'install-time',b'on-demand'),PACK.replace(b'include="true"',b'include="false"'),PACK.replace(b'<dist:install-time/>',b'<dist:install-time><dist:removable dist:value="true"/></dist:install-time>'),PACK.replace(b'releaseqa',b'bundleqa')):
            with self.assertRaises(ValueError):a.delivery(raw,CONFIG,'release')
        for flag in (False,'true'):
            with self.assertRaises(ValueError):a.delivery(PACK,{'optimizations':{'uncompressNativeLibraries':{'enabled':flag,'alignment':'PAGE_ALIGNMENT_16K'}}},'release')

    def test_dex_header_integrity(self):
        data=dex();self.assertEqual(a.dex_receipt(data)['sha256'],a.sha(data))
        for bad in (data[:-1],data[:-1]+b'X',b'bad'+data[3:]):
            with self.assertRaises(ValueError):a.dex_receipt(bad)

    def test_dex_parity_and_valid_mutation(self):
        aab=archive({'base/dex/classes.dex':dex(),'base/dex/classes2.dex':dex(b'two')})
        apk=archive({'classes.dex':dex(),'classes2.dex':dex(b'two')})
        self.assertEqual(a.compare(aab,apk)['dex_entries'],2)
        for other in ({'classes.dex':dex(),'classes2.dex':dex(b'changed')},{'classes.dex':dex()},{'classes.dex':dex(),'classes3.dex':dex(b'two')}):
            with self.assertRaises(ValueError):a.compare(aab,archive(other))
        with self.assertRaisesRegex(ValueError,'Non-base'):a.compare(aab,apk,[archive({'classes.dex':dex()})])

    def test_unexpected_dex_placement(self):
        for entries in ({'feature/dex/classes.dex':dex()},{'base/dex/classes1.dex':dex()},{'base/dex/classes2.dex':dex()},{'base/dex/classes.dex':dex(),'base/dex/other.dex':dex()}):
            with zipfile.ZipFile(archive(entries)) as z,self.assertRaises(ValueError):a.dex_inventory(z,True)


@unittest.skipUnless(os.environ.get('TARVOKA_DEBUG_BUNDLE_ARCHIVE'),'Explicit real artifact fixtures not provided')
class RealDeliveryTests(unittest.TestCase):
    def test_actual_bundle_universal_and_selected_splits(self):
        p=Path(os.environ['TARVOKA_DEBUG_BUNDLE_ARCHIVE']);e=Path(os.environ['TARVOKA_DEBUG_BUNDLE_EVIDENCE']);s=Path(os.environ['TARVOKA_DEBUG_SPLIT_ARCHIVE'])
        for path,pin in ((p,'d6c17f5a635af3192bb78e73af040d5c0a1007ca8254552a1e8bfd9f6822281a'),(e,'018167b5fb7c5c7b92654ad34c5831b7ec4d56f5b3c33fbcca62e0eb11141692'),(s,'a00436ad710030f0722fe0e4b3092406ace518123775fe610fb2f239ccc4a023')):
            self.assertEqual(a.sha(path.read_bytes()),pin)
        with zipfile.ZipFile(p) as z,zipfile.ZipFile(e) as evidence,zipfile.ZipFile(s) as splits:
            bundle=io.BytesIO(z.read('TARVOKA-api36-debug-qa.aab'));universal=io.BytesIO(z.read('universal.apk'))
            base=io.BytesIO(splits.read('selected/base-master.apk'));others=[io.BytesIO(splits.read(n)) for n in splits.namelist() if n.endswith('.apk') and n!='selected/base-master.apk']
            one=a.compare(bundle,universal);two=a.compare(bundle,base,others)
            self.assertEqual(one,two);self.assertEqual(one['dex_entries'],3);self.assertEqual(one['dex_bytes'],6127676)
            self.assertTrue(a.identity(evidence.read('base-manifest.xml'),'debug')['debuggable'])
            with self.assertRaises(ValueError):a.identity(evidence.read('base-manifest.xml'),'release')
            self.assertEqual(a.delivery(evidence.read('installTime-manifest.xml'),json.loads(evidence.read('bundle-config.json')),'debug')['alignment'],'PAGE_ALIGNMENT_16K')


if __name__=='__main__':unittest.main()
