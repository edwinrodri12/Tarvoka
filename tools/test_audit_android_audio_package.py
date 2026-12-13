"""Synthetic format/denial tests; real APK replay is separate evidence."""
import hashlib
import struct
import tempfile
import unittest
import warnings
import zipfile
from pathlib import Path
from unittest.mock import patch

import audit_android_audio_package as audit


def u32(*values):
    return struct.pack('<' + 'I'*len(values), *values)


def text(value):
    data = value.encode('ascii') + b'\0'
    return u32(len(data)) + data


def sample(pcm, rate=22050, fmt=1, offset_delta=0, uid='fixture'):
    header = (b'RSRC' + u32(0, 0, 4, 3, 6) + text('AudioStreamWAV')
              + struct.pack('<QI Q', 0, 3, 0xffffffffffffffff) + bytes(44)
              + u32(len(audit.STRINGS)) + b''.join(map(text, audit.STRINGS))
              + u32(0, 1) + text('local://AudioStreamWAV_' + uid))
    payload = (text('AudioStreamWAV') + u32(4, 2, 31, len(pcm)) + pcm
               + bytes((-len(pcm)) % 4) + u32(3, 3, fmt, 7, 3, rate, 9, 1) + b'RSRC')
    return header + struct.pack('<Q', len(header)+8+offset_delta) + payload


def config(items):
    return b'ECFG' + u32(len(items)) + b''.join(u32(len(k.encode())) + k.encode() + u32(len(v)) + v for k, v in items)


def script_files(name):
    return {f'assets/scripts/{name}.gd.remap': f'[remap]\n\npath="res://scripts/{name}.gdc"\n'.encode(),
            f'assets/scripts/{name}.gdc': b'GDSC' + bytes(20)}


class AudioPackageTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.apk = Path(self.temp.name)/'fixture.apk'
        self.pcm = {name: struct.pack('<3h', 0, 100+i, 0) for i, name in enumerate(audit.EXPECTED)}
        self.expected = {name: (3, audit.git_blob(audit.canonical_wave(pcm))) for name, pcm in self.pcm.items()}
        mock = patch.dict(audit.EXPECTED, self.expected, clear=True)
        mock.start()
        self.addCleanup(mock.stop)
        self.settings = [('application/run/main_scene', audit.string_variant('res://scenes/Main.tscn')),
                         ('autoload/CampaignAudioRouter', audit.string_variant('*res://scripts/audio/CampaignAudioRouter.gd'))]
        self.main = 'assets/.godot/exported/123/export-' + 'a'*32 + '-Main.scn'
        self.files = {'AndroidManifest.xml': b'manifest', 'assets/project.binary': config(self.settings),
                      'assets/scenes/Main.tscn.remap': ('[remap]\n\npath="res://' + self.main[7:] + '"\n').encode(),
                      self.main: b'RSRC' + u32(0, 0, 4, 3, 6) + b'res://scripts/audio/MainAudioBridge.gd\0'}
        self.targets = {}
        for name, pcm in self.pcm.items():
            source = f'res://assets/audio/v1/{name}.wav'
            target = f'.godot/imported/{name}.wav-{hashlib.md5(source.encode()).hexdigest()}.sample'
            self.targets[name] = 'assets/' + target
            self.files[self.targets[name]] = sample(pcm)
            self.files[f'assets/assets/audio/v1/{name}.wav.import'] = ('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\nuid="uid://abc123"\npath="res://' + target + '"\n\0').encode()
        for name in [f'audio/{n}' for n in audit.AUDIO_SCRIPTS] + ['ui/SettingsHomeScreen']:
            self.files.update(script_files(name))

    def save(self):
        with zipfile.ZipFile(self.apk, 'w', zipfile.ZIP_STORED) as z:
            for name, data in self.files.items():
                z.writestr(name, data)
        return self.apk

    def deny(self, pattern):
        with self.assertRaisesRegex(ValueError, pattern):
            audit.inspect(self.save())

    def test_valid(self):
        result = audit.inspect(self.save())
        self.assertEqual(len(result['clips']), 12)
        self.assertEqual(len(result['scripts']), 6)
        self.assertEqual(result['apk_sha256'], hashlib.sha256(self.apk.read_bytes()).hexdigest())
        self.assertFalse(result['runtime_certified'])
        self.assertTrue(result['project_autoload_verified'])

    def test_require_credits_explicit(self):
        with self.assertRaisesRegex(ValueError, 'Missing packaged resource'):
            audit.inspect(self.save(), True)
        self.files.update(script_files('ui/CreditsHomeScreen'))
        self.files.update(script_files('ui/EngineLegalNotices'))
        self.assertEqual(len(audit.inspect(self.save(), True)['scripts']), 8)

    def test_corrupt_pcm(self):
        self.files[self.targets['attack']] = sample(struct.pack('<3h', 0, 999, 0))
        self.deny('PCM does not match')

    def test_invalid_format_and_rate(self):
        for kw, message in [({'fmt': 2}, '16-bit'), ({'rate': 44100}, 'sample rate'), ({'offset_delta': 1}, 'offset')]:
            with self.subTest(kw=kw):
                self.files[self.targets['attack']] = sample(self.pcm['attack'], **kw)
                self.deny(message)

    def test_wrong_frame_count(self):
        self.files[self.targets['attack']] = sample(self.pcm['attack'] + b'\0\0')
        self.deny('frame count')

    def test_truncation_and_trailing_bytes(self):
        original = self.files[self.targets['attack']]
        for data in [original[:-1], original+b'x']:
            with self.subTest(length=len(data)):
                self.files[self.targets['attack']] = data
                self.deny('Truncated|trailing')

    def test_wrong_import_target(self):
        path = 'assets/assets/audio/v1/attack.wav.import'
        self.files[path] = self.files[path].replace(b'attack.wav-', b'other.wav-')
        self.deny('Invalid audio import remap')

    def test_missing_extra_imports(self):
        path = 'assets/assets/audio/v1/attack.wav.import'
        previous = self.files.pop(path)
        self.deny('Unexpected audio import inventory')
        self.files[path] = previous
        self.files['assets/assets/audio/v1/extra.wav.import'] = previous
        self.deny('Unexpected audio import inventory')

    def test_missing_extra_sample(self):
        previous = self.files.pop(self.targets['attack'])
        self.deny('Missing packaged resource')
        self.files[self.targets['attack']] = previous
        self.files['assets/.godot/imported/extra.wav-'+'b'*32+'.sample'] = previous
        self.deny('Unexpected imported WAV sample inventory')

    def test_missing_script_or_wrong_remap(self):
        path = 'assets/scripts/audio/AudioDirector.gd.remap'
        old = self.files.pop(path)
        self.deny('Missing packaged resource')
        self.files[path] = old.replace(b'AudioDirector.gdc', b'AudioPreferences.gdc')
        self.deny('Wrong script remap')

    def test_wrong_or_duplicate_autoload(self):
        self.files['assets/project.binary'] = config(self.settings[:1])
        self.deny('Wrong or absent project setting')
        self.files['assets/project.binary'] = config(self.settings + self.settings[1:])
        self.deny('Duplicate or invalid project setting')

    def test_main_without_bridge(self):
        self.files[self.main] = self.files[self.main].replace(b'MainAudioBridge', b'OtherAudioBridge')
        self.deny('Main audio bridge path absent')

    def test_unsafe_archive_path(self):
        self.files['assets/../oops'] = b'x'
        self.deny('Ambiguous archive path')

    def test_duplicate_archive_entry(self):
        self.save()
        with warnings.catch_warnings(), zipfile.ZipFile(self.apk, 'a') as z:
            warnings.simplefilter('ignore', UserWarning)
            z.writestr('AndroidManifest.xml', b'duplicate')
        with self.assertRaisesRegex(ValueError, 'Duplicate archive entry'):
            audit.inspect(self.apk)

    def test_crc_error(self):
        self.save()
        with zipfile.ZipFile(self.apk) as z:
            entry = z.getinfo('AndroidManifest.xml')
        data = bytearray(self.apk.read_bytes())
        off = entry.header_offset
        name_len, extra_len = struct.unpack_from('<HH', data, off+26)
        data[off+30+name_len+extra_len] ^= 1
        self.apk.write_bytes(data)
        with self.assertRaisesRegex(ValueError, 'CRC'):
            audit.inspect(self.apk)


if __name__ == '__main__':
    unittest.main(verbosity=2)
