import hashlib
import json
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import unittest

from prepare_m07_v16_web_lab import HOST_TEMPLATE, LINK, INSPECTION_LINK, stage, stamp
from review_m07_v16_package import BASE, FINISH, SOURCES, PREFIX, sha


def fixture_pack(stems):
    table, payload, count = bytearray(), bytearray(), 0
    for stem in stems:
        base = 'res://' + PREFIX + stem
        for path, data in ((base + '.gd.remap', ('[remap]\n\npath="' + base + '.gdc"\n').encode()),
                           (base + '.gdc', b'GDSC' + stem.encode())):
            raw = path.encode() + b'\0'
            raw += b'\0' * (-len(raw) % 4)
            table += struct.pack('<I', len(raw)) + raw
            table += struct.pack('<QQ16sI', len(payload), len(data), hashlib.md5(data).digest(), 0)
            payload += data
            count += 1
    header = struct.pack('<4sIIIIIQ', b'GDPC', 2, 4, 3, 0, 0, 100 + len(table))
    return header + bytes(96 - len(header)) + struct.pack('<I', count) + table + payload


class Lab(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.source, self.assembled, self.exported = [self.root / n for n in ('source', 'assembled', 'exported')]
        for root in (self.source, self.assembled, self.exported):
            root.mkdir()
        for path in (SOURCES[0], SOURCES[1], HOST_TEMPLATE, *SOURCES[3:]):
            target = self.source / path
            target.parent.mkdir(parents=True, exist_ok=True)
            data = 'source ' + path
            if path == SOURCES[0]:
                data = 'root.set_meta("m07_art_revision","1.5")'
            elif path == SOURCES[3]:
                data = '\n'.join('res://' + PREFIX + x + '.gd' for x in FINISH[1:4])
            target.write_text(data)
        script = self.source / 'tools/prepare_m07_v16_studio_overlay.cjs'
        script.parent.mkdir()
        addition = '\n'.join('res://' + PREFIX + x + '.gd' for x in (FINISH[0], FINISH[-1]))
        script.write_text('const fs=require("fs"); fs.writeFileSync(process.argv[3],fs.readFileSync(process.argv[2],"utf8")+' + json.dumps(addition) + ',{flag:"wx"});')
        for path in SOURCES[:3]:
            target = self.assembled / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(self.source / (HOST_TEMPLATE if path == SOURCES[2] else path), target)
        for args in (['init', '-q'], ['add', '.'], ['-c', 'user.name=QA', '-c', 'user.email=qa@example.invalid', 'commit', '-qm', 'fixture']):
            subprocess.run(['git', '-C', str(self.source), *args], check=True)
        self.commit = subprocess.check_output(['git', '-C', str(self.source), 'rev-parse', 'HEAD'], text=True).strip()
        self.overlay, self.output = self.root / 'overlay', self.root / 'stamped'

    def tearDown(self):
        self.tmp.cleanup()

    def install(self):
        original = (self.assembled / SOURCES[2]).read_bytes()
        result = stage(self.source, self.assembled, self.overlay)
        self.assertEqual(result['source_commit'], self.commit)
        self.assertEqual((self.assembled / SOURCES[2]).read_bytes(), original)
        for path in SOURCES:
            shutil.copyfile(self.overlay / path, self.assembled / path)
        return result

    def export(self, stems=BASE + FINISH):
        pack = fixture_pack(stems)
        (self.exported / 'index.pck').write_bytes(pack)
        manifest = {'source_commit': self.commit, 'bundle_sha256': sha(pack), 'm07': 'V1.5', 'm07_status': 'EN REVISION',
                    'm07_entry': '?unidad=m07', 'm07_source_sha256': sha((self.assembled / SOURCES[0]).read_bytes()),
                    'm07_controls_sha256': sha((self.assembled / SOURCES[1]).read_bytes()), 'a08': 'preserved'}
        (self.exported / 'studio-version.json').write_text(json.dumps(manifest))
        (self.exported / 'index.html').write_text('<html>' + LINK + '<a>M03</a></html>')

    def do_stamp(self):
        return stamp(self.assembled, self.exported, self.output, self.commit, self.overlay / 'm07-overlay-identity.json')

    def test_stage_and_stamp(self):
        expected = self.install()
        self.export()
        original = {p.name: p.read_bytes() for p in self.exported.iterdir()}
        receipt = self.do_stamp()
        self.assertEqual(len(receipt['compiled']), 16)
        result = json.loads((self.output / 'studio-version.json').read_text())
        self.assertEqual(result['m07_inspection_sources_sha256'], expected['m07_inspection_sources_sha256'])
        self.assertEqual(result['m07'], 'V1.5')
        self.assertEqual(result['a08'], 'preserved')
        self.assertEqual((self.output / 'index.html').read_text(), '<html>' + INSPECTION_LINK + '<a>M03</a></html>')
        self.assertEqual(original, {p.name: p.read_bytes() for p in self.exported.iterdir()})
        with self.assertRaisesRegex(ValueError, 'already exists'):
            self.do_stamp()

    def test_reject_dirty_source_and_wrong_host(self):
        p = self.source / SOURCES[0]
        original = p.read_bytes()
        p.write_bytes(original + b'dirty')
        with self.assertRaisesRegex(ValueError, 'dirty candidate'):
            stage(self.source, self.assembled, self.overlay)
        p.write_bytes(original)
        (self.assembled / SOURCES[2]).write_text('new unrelated host')
        with self.assertRaisesRegex(ValueError, 'host differs'):
            stage(self.source, self.assembled, self.overlay)
        self.assertFalse(self.overlay.exists())

    def test_reject_nested_output_and_mixed_module(self):
        with self.assertRaisesRegex(ValueError, 'outside input'):
            stage(self.source, self.assembled, self.assembled / 'overlay')
        (self.assembled / SOURCES[-1]).write_text('wrong module')
        with self.assertRaisesRegex(ValueError, 'candidate source differs'):
            stage(self.source, self.assembled, self.overlay)

    def test_reject_legacy_pack(self):
        self.install()
        self.export(BASE)
        with self.assertRaisesRegex(ValueError, 'missing compiled resource'):
            self.do_stamp()
        self.assertFalse(self.output.exists())

    def test_reject_changed_sources(self):
        self.install()
        self.export()
        p = self.assembled / SOURCES[-1]
        p.write_bytes(p.read_bytes() + b'late change')
        with self.assertRaisesRegex(ValueError, 'pre-export overlay receipt'):
            self.do_stamp()
        self.assertFalse(self.output.exists())

    def test_reject_duplicate_link_and_manifest(self):
        self.install()
        self.export()
        (self.exported / 'index.html').write_text(LINK + LINK)
        with self.assertRaisesRegex(ValueError, 'HTML link'):
            self.do_stamp()
        p = self.exported / 'studio-version.json'
        p.write_text(p.read_text().replace('{', '{"m07":"V1.5",', 1))
        with self.assertRaisesRegex(ValueError, 'duplicate JSON key'):
            self.do_stamp()
        self.assertFalse(self.output.exists())


if __name__ == '__main__':
    unittest.main()
