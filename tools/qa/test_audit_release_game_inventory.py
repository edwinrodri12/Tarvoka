import io
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
import audit_release_game_inventory as a


ROWS={'project.binary':b'project','scenes/Main.tscn.remap':b'[remap]\n\npath="res://.godot/Main.scn"\n','scripts/ui/Main.gd.remap':b'[remap]\n\npath="res://scripts/ui/Main.gdc"\n','.godot/Main.scn':b'scene','scripts/ui/Main.gdc':b'script'}


def make(rows,bundle):
    raw=io.BytesIO()
    with zipfile.ZipFile(raw,'w') as z:
        for key,data in rows.items():z.writestr(('installTime/' if bundle else '')+'assets/'+key,data)
    raw.seek(0);return zipfile.ZipFile(raw)


class InventoryTests(unittest.TestCase):
    def test_byte_difference_reported_not_equivalence(self):
        with make(ROWS|{'_cl_':b'old'},False) as old,make(ROWS|{'scripts/ui/Main.gdc':b'new'},True) as new:
            row=a.compare(old,new);self.assertEqual(row['asset_entries'],5);self.assertEqual(row['changed_bytes'],['scripts/ui/Main.gdc'])

    def test_missing_and_extra_rejected(self):
        for rows in (ROWS|{'extra':b'x'},{k:v for k,v in ROWS.items() if k!='project.binary'}):
            with make(ROWS,False) as old,make(rows,True) as new,self.assertRaises(ValueError):a.compare(old,new)

    def test_unresolved_and_redirected_remap(self):
        for target in ('missing.gdc','.godot/Main.scn'):
            rows=ROWS|{'scripts/ui/Main.gd.remap':f'[remap]\n\npath="res://{target}"\n'.encode()}
            with make(ROWS,False) as old,make(rows,True) as new,self.assertRaises(ValueError):a.compare(old,new)

    def test_wrong_module(self):
        raw=io.BytesIO()
        with zipfile.ZipFile(raw,'w') as z:z.writestr('base/assets/project.binary',b'project')
        with zipfile.ZipFile(raw) as z,self.assertRaisesRegex(ValueError,'outside install-time'):a.collect(z,True)


@unittest.skipUnless(os.environ.get('TARVOKA_LIFECYCLE_APK_ARCHIVE'),'Explicit actual artifact not provided')
class ActualReferenceTests(unittest.TestCase):
    def test_actual_reference_topology_and_synthetic_repack(self):
        archive=Path(os.environ['TARVOKA_LIFECYCLE_APK_ARCHIVE'])
        with tempfile.TemporaryDirectory() as tmp,zipfile.ZipFile(archive) as outer,zipfile.ZipFile(io.BytesIO(outer.read(a.APK))) as old:
            dest=Path(tmp)/'synthetic.aab'
            with zipfile.ZipFile(dest,'w',compression=zipfile.ZIP_DEFLATED) as z:
                for n in old.namelist():
                    if n.startswith('assets/') and not n.endswith('/'):z.writestr('installTime/'+n,old.read(n))
            pin=a.sha(dest.read_bytes());row=a.audit(archive,dest,pin,a.TREE)
            self.assertEqual((row['asset_entries'],row['remap_entries'],row['identical_bytes']),(1301,648,1301))
            self.assertEqual(row['changed_bytes'],[])
            with self.assertRaisesRegex(ValueError,'Wrong source tree'):a.audit(archive,dest,pin,'wrong')
            with self.assertRaisesRegex(ValueError,'Wrong archive or AAB digest'):a.audit(archive,dest,'0'*64,a.TREE)


if __name__=='__main__':unittest.main()
