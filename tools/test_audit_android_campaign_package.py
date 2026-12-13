"""Synthetic ZIP fixtures plus native CLI exit checks; no runtime claims."""
import hashlib
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from audit_android_campaign_package import SCENES, inspect


def fixture():
    files = {'AndroidManifest.xml': b'fixture', 'assets/project.binary': b'ECFGfixture'}
    for scene, script in SCENES.items():
        target = f'.godot/exported/123/export-{hashlib.md5(scene.encode()).hexdigest()}-{scene}.scn'
        files[f'assets/scenes/{scene}.tscn.remap'] = f'[remap]\n\npath="res://{target}"\n'.encode()
        files['assets/' + target] = b'RSRC' + bytes(8) + bytes([4,0,0,0,3,0,0,0]) + bytes(16) + f'res://scripts/ui/{script}.gd'.encode() + b'\0'
        stem = f'assets/scripts/ui/{script}'
        files[stem + '.gd.remap'] = f'[remap]\n\npath="res://scripts/ui/{script}.gdc"\n'.encode()
        files[stem + '.gdc'] = b'GDSC' + bytes(20)
    return files


class CampaignPackage(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.apk = Path(self.tmp.name) / 'fixture.apk'
        self.files = fixture()

    def write(self, duplicate=None):
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(self.apk, 'w', compression=zipfile.ZIP_DEFLATED) as z:
                for name, data in self.files.items():
                    z.writestr(name, data)
                if duplicate:
                    z.writestr(duplicate, self.files[duplicate])
        return self.apk

    def reject(self, message):
        with self.assertRaisesRegex(ValueError, message):
            inspect(self.write())

    def test_complete_campaign(self):
        r = inspect(self.write())
        self.assertEqual(r['campaign_scenes'], 50)
        self.assertEqual(r['script_count_including_main'], 31)
        self.assertEqual(len(r['scenes']), 51)
        self.assertEqual(r['apk_sha256'], hashlib.sha256(self.apk.read_bytes()).hexdigest())
        self.assertFalse(r['runtime_certified'])
        self.assertFalse(r['source_equivalence_certified'])

    def test_missing_chapter(self):
        del self.files['assets/scenes/CampaignChapter50.tscn.remap']
        self.reject('Missing packaged resource')

    def test_wrong_chapter_remap(self):
        self.files['assets/scenes/CampaignChapter50.tscn.remap'] = self.files['assets/scenes/CampaignChapter49.tscn.remap']
        self.reject('Invalid scene remap')

    def test_missing_binary(self):
        del self.files[next(k for k in self.files if k.endswith('CampaignChapter01.scn'))]
        self.reject('Missing packaged resource')

    def test_invalid_scene_header(self):
        self.files[next(k for k in self.files if k.endswith('CampaignChapter01.scn'))] = b'not a scene'
        self.reject('Invalid Godot 4.3 binary scene')

    def test_wrong_scene_engine(self):
        k = next(k for k in self.files if k.endswith('CampaignChapter01.scn'))
        self.files[k] = self.files[k][:16] + bytes([4,0,0,0]) + self.files[k][20:]
        self.reject('Invalid Godot 4.3 binary scene')

    def test_wrong_scene_script(self):
        k = next(k for k in self.files if k.endswith('CampaignChapter50.scn'))
        self.files[k] = self.files[k].replace(b'CampaignOperationScreen.gd', b'CampaignChapter29.gd')
        self.reject('Expected script path absent')

    def test_missing_common_script(self):
        del self.files['assets/scripts/ui/CampaignOperationScreen.gdc']
        self.reject('Missing packaged resource')

    def test_wrong_script_remap(self):
        self.files['assets/scripts/ui/CampaignChapter01.gd.remap'] = self.files['assets/scripts/ui/CampaignChapter02.gd.remap']
        self.reject('Invalid script remap')

    def test_invalid_bytecode_header(self):
        self.files['assets/scripts/ui/Main.gdc'] = b'not bytecode'
        self.reject('Invalid compiled script')

    def test_duplicate_entry(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate archive entry'):
            inspect(self.write('assets/project.binary'))

    def test_path_alias(self):
        self.files['assets/scenes/../Main.tscn'] = b'x'
        self.reject('Ambiguous archive path')

    def test_extra_chapter(self):
        self.files['assets/scenes/CampaignChapter51.tscn.remap'] = b'x'
        self.reject('Unexpected campaign scene inventory')

    def test_bad_project_config(self):
        self.files['assets/project.binary'] = b'wrong'
        self.reject('Invalid compiled project configuration')

    def test_cli_optimized_python(self):
        script = Path(__file__).with_name('audit_android_campaign_package.py')
        for valid in (True, False):
            if not valid:
                del self.files['assets/scripts/ui/Main.gdc']
            r = subprocess.run([sys.executable, '-O', str(script), str(self.write())], capture_output=True, text=True)
            self.assertEqual(r.returncode, 0 if valid else 1, r.stderr)
            self.assertEqual('PASS Android packaged campaign' in r.stdout, valid)


if __name__ == '__main__':
    unittest.main(verbosity=2)
