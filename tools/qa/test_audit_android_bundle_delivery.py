"""Synthetic manifest/ZIP fixtures, not generated AABs or Play delivery evidence."""
import tempfile
import unittest
import zipfile
from pathlib import Path

import audit_android_bundle_delivery as qa

PACKAGE='com.edwinrodri12.tarvoka'


def manifest(delivery='install-time', package=PACKAGE, split='installTime', module_type='asset-pack', extra='', content=''):
    return (f'<manifest xmlns:dist="http://schemas.android.com/apk/distribution" package="{package}" split="{split}">'
            f'<dist:module dist:type="{module_type}"><dist:delivery><dist:{delivery}>{content}</dist:{delivery}>'
            f'</dist:delivery>{extra}</dist:module></manifest>').encode()


class DeliveryTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory();self.addCleanup(self.tmp.cleanup)
        self.path=Path(self.tmp.name)/'fixture.aab'
        target='.godot/exported/123/export-'+'a'*32+'-Main.scn'
        self.rows={'base/manifest/AndroidManifest.xml':b'base protobuf',
                   'installTime/manifest/AndroidManifest.xml':b'asset protobuf',
                   'installTime/assets/project.binary':b'project',
                   'installTime/assets/scenes/Main.tscn.remap':f'[remap]\n\npath="res://{target}"\n'.encode(),
                   'installTime/assets/'+target:b'scene','installTime/assets/data.bin':b'data',
                   'base/assets/sdk.txt':b'sdk'}
        self.write(self.rows)

    def write(self, rows):
        with zipfile.ZipFile(self.path,'w') as z:
            for name,raw in rows.items():z.writestr(name,raw)

    def audit(self,raw=None):return qa.audit_delivery(self.path,raw if raw is not None else manifest(),PACKAGE)

    def test_valid_and_stable_inventory(self):
        a=self.audit();self.assertEqual(a['module_counts'],{'base':1,'installTime':4})
        self.assertEqual(a['asset_entries'],5);self.assertEqual(a['delivery'],'install-time')
        self.write(dict(reversed(list(self.rows.items()))));self.assertEqual(a,self.audit())
        self.write(dict(self.rows,**{'installTime/assets/data.bin':b'changed'}));self.assertNotEqual(a['asset_inventory_sha256'],self.audit()['asset_inventory_sha256'])

    def test_wrong_module_and_delivery_rejected(self):
        for raw in (manifest('on-demand'),manifest('fast-follow'),manifest(package='other'),manifest(split='other'),manifest(module_type='feature'),manifest(content='<dist:conditions/>'),manifest(content='<dist:removable dist:value="true"/>'),manifest(extra='<dist:fusing dist:include="false"/>'),manifest(extra='<dist:delivery><dist:install-time/></dist:delivery>')):
            with self.subTest(raw=raw),self.assertRaises(ValueError):self.audit(raw)
        self.assertEqual(self.audit(manifest(extra='<dist:fusing dist:include="true"/>'))['module'],'installTime')

    def test_malformed_and_entity_xml_rejected(self):
        for raw in (b'',b'<manifest>',b'<!DOCTYPE x [<!ENTITY a "x">]><manifest/>',b'x'*(qa.MAX_XML+1),manifest().decode().encode('utf-16')):
            with self.assertRaises(ValueError):self.audit(raw)

    def test_unknown_modules_and_missing_assets_rejected(self):
        for name in ('feature/manifest/AndroidManifest.xml','other/assets/file','base/assets/data.bin'):
            self.write(dict(self.rows,**{name:b'other'}))
            with self.assertRaises(ValueError):self.audit()
        for name in ('installTime/manifest/AndroidManifest.xml','installTime/assets/project.binary','installTime/assets/scenes/Main.tscn.remap'):
            self.write({n:v for n,v in self.rows.items() if n!=name})
            with self.assertRaises(ValueError):self.audit()

    def test_optional_removable_flag(self):
        self.assertEqual(self.audit(manifest(content='<dist:removable dist:value="false"/>'))['delivery'],'install-time')


if __name__=='__main__':unittest.main()
