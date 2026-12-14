#!/usr/bin/env python3
"""Inspect Godot 4.3's exact V2 Android audio package, without extraction.

Restricted parser for the observed uncompressed, mono PCM AudioStreamWAV
RSRC format 6. Unknown serialization layouts fail closed. Reconstructing the
canonical RIFF header proves equality to the pinned source WAV Git blobs;
script remaps and Main scene path bytes do not prove runtime or bytecode
semantics. This is neither an APK signing nor an audible-quality test.
"""
import argparse
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

SOURCE_HEAD = '178135f3d583a4ee2fd8af66cc1629b800cc222e'
# Exact source blob IDs from the certified audio V2 candidate, not from APK.
EXPECTED = {
    'attack': (7938, '07cc867dec32c253624de6514f69a3ad8c796cea'),
    'battle_loop': (352800, 'dbca5e752e8f4a1c165041be3e1018c0be6e3b4b'),
    'campaign_loop': (705600, 'd35936f50aa78594f84468c823579fa3dce51090'),
    'defeat': (35280, '47e092f065d9edc2f0cc70af2660040f0b4a6a00'),
    'impact': (10584, 'be10ae390c4e4fde66e0b72c720e9ebdf5ed3af0'),
    'menu_loop': (352800, '2ec63dc60ccc43fcfbd4ca327f3fb1478995d378'),
    'move': (6174, '2beeff7f7a3e6f591bb3e12e4cd2fbae502f2abf'),
    'turn': (9482, '1219ab0c82d6d4db4cee081fee71ea39c06e43cd'),
    'ui_accept': (3528, '0749ba5057c3686c4ca7f75e6ead3cd30d127425'),
    'ui_cancel': (3969, '66a965ad75e01cb91a99057ba751a1dcc77f6d0b'),
    'ui_denied': (5513, '69597e3247d0c78fc95d75e4a7ee6139eab5d9dc'),
    'victory': (35280, '3c01f31078e177000923ec167a1cace350f854de'),
}
AUDIO_SCRIPTS = ('AudioDirector', 'AudioPreferences', 'AudioSettingsPanel',
                 'CampaignAudioRouter', 'MainAudioBridge')
STRINGS = ('resource_local_to_scene', 'resource_name', 'data', 'format',
           'loop_mode', 'loop_begin', 'loop_end', 'mix_rate', 'stereo', 'script')
RATE = 22050
MIB = 1024 * 1024


def require(ok, message):
    if not ok:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(f'blob {len(data)}\0'.encode('ascii') + data).hexdigest()


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def take(self, n):
        require(0 <= n <= len(self.data) - self.pos, 'Truncated binary resource')
        result = self.data[self.pos:self.pos+n]
        self.pos += n
        return result

    def u32(self):
        return struct.unpack('<I', self.take(4))[0]

    def u64(self):
        return struct.unpack('<Q', self.take(8))[0]

    def string(self):
        n = self.u32()
        require(1 <= n <= 256, 'Unsupported resource string length')
        raw = self.take(n)
        require(raw.endswith(b'\0') and b'\0' not in raw[:-1], 'Invalid resource string')
        return raw[:-1].decode('ascii')

    def end(self):
        require(self.pos == len(self.data), 'Unexpected trailing binary bytes')


def pcm_sample(data, frames):
    r = Reader(data)
    require(r.take(4) == b'RSRC', 'Expected uncompressed RSRC')
    require(tuple(r.u32() for _ in range(5)) == (0, 0, 4, 3, 6), 'Unsupported RSRC version/endianness')
    require(r.string() == 'AudioStreamWAV', 'Wrong resource class')
    require(r.u64() == 0 and r.u32() == 3, 'Unexpected resource flags')
    require(r.u64() == 0xffffffffffffffff and r.take(44) == bytes(44), 'Unexpected resource header fields')
    require(r.u32() == len(STRINGS), 'Unexpected resource string table size')
    require(tuple(r.string() for _ in STRINGS) == STRINGS, 'Unexpected resource string table')
    require(r.u32() == 0 and r.u32() == 1, 'Unexpected external/internal resources')
    require(re.fullmatch(r'local://AudioStreamWAV_[a-z0-9]+', r.string()), 'Invalid internal resource ID')
    offset = r.u64()
    require(offset == r.pos and r.string() == 'AudioStreamWAV', 'Invalid resource payload offset/class')
    require(r.u32() == 4, 'Unexpected audio property count')
    require((r.u32(), r.u32()) == (2, 31), 'Expected PackedByteArray data property')
    size = r.u32()
    require(size == frames * 2, 'Unexpected PCM frame count')
    pcm = r.take(size)
    require(r.take((-size) % 4) == bytes((-size) % 4), 'Nonzero PCM padding')
    require((r.u32(), r.u32(), r.u32()) == (3, 3, 1), 'Expected 16-bit PCM format')
    require((r.u32(), r.u32(), r.u32()) == (7, 3, RATE), 'Unexpected sample rate')
    require((r.u32(), r.u32()) == (9, 1), 'Unexpected attached script')
    require(r.take(4) == b'RSRC', 'Missing RSRC end marker')
    r.end()
    return pcm


def canonical_wave(pcm):
    return struct.pack('<4sI4s4sIHHIIHH4sI', b'RIFF', len(pcm)+36, b'WAVE',
                       b'fmt ', 16, 1, 1, RATE, RATE*2, 2, 16, b'data', len(pcm)) + pcm


def string_variant(value):
    raw = value.encode('ascii')
    return struct.pack('<II', 4, len(raw)) + raw + bytes((-len(raw)) % 4)


def project_values(data):
    r = Reader(data)
    require(r.take(4) == b'ECFG', 'Expected compiled project configuration')
    count = r.u32()
    require(1 <= count <= 4096, 'Invalid project setting count')
    result = {}
    for _ in range(count):
        n = r.u32()
        require(1 <= n <= 4096, 'Invalid project setting name length')
        key = r.take(n).decode('utf-8')
        require('\0' not in key and key not in result, 'Duplicate or invalid project setting')
        n = r.u32()
        require(4 <= n <= MIB, 'Invalid project setting value length')
        result[key] = r.take(n)
    r.end()
    return result


def inspect(apk, require_credits=False):
    apk = Path(apk)
    require(0 < apk.stat().st_size <= 256*MIB, 'Invalid APK size')
    with zipfile.ZipFile(apk) as z:
        entries = z.infolist()
        require(0 < len(entries) <= 20000 and sum(e.file_size for e in entries) <= 512*MIB, 'Invalid archive inventory/size')
        require(all(e.file_size <= 128*MIB and not e.flag_bits & 1 for e in entries), 'Oversized or encrypted entry')
        names = {e.filename for e in entries}
        require(len(names) == len(entries), 'Duplicate archive entry')
        require(all(not n.startswith('/') and '\\' not in n and all(p not in ('', '.', '..') for p in n.rstrip('/').split('/')) for n in names), 'Ambiguous archive path')
        require(z.testzip() is None, 'Archive CRC failure')
        require('AndroidManifest.xml' in names, 'Missing Android manifest')

        def read(name):
            require(name in names, 'Missing packaged resource: ' + name)
            data = z.read(name)
            require(bool(data), 'Empty packaged resource: ' + name)
            return data

        config = project_values(read('assets/project.binary'))
        for key, value in {'application/run/main_scene': 'res://scenes/Main.tscn',
                           'autoload/CampaignAudioRouter': '*res://scripts/audio/CampaignAudioRouter.gd'}.items():
            require(config.get(key) == string_variant(value), 'Wrong or absent project setting: ' + key)
        clip_receipts, targets = {}, set()
        expected_imports = {f'assets/assets/audio/v1/{name}.wav.import' for name in EXPECTED}
        actual_imports = {n for n in names if n.startswith('assets/assets/audio/v1/') and n.endswith('.wav.import')}
        require(actual_imports == expected_imports, 'Unexpected audio import inventory')
        for name, (frames, blob) in sorted(EXPECTED.items()):
            source = f'res://assets/audio/v1/{name}.wav'
            target = f'.godot/imported/{name}.wav-{hashlib.md5(source.encode()).hexdigest()}.sample'
            remap = read(f'assets/assets/audio/v1/{name}.wav.import')
            pattern = (rb'\[remap\]\n\nimporter="wav"\ntype="AudioStreamWAV"\nuid="uid://[a-z0-9]+"\npath="res://' + re.escape(target.encode()) + rb'"\n\x00?')
            require(re.fullmatch(pattern, remap), 'Invalid audio import remap: ' + name)
            target = 'assets/' + target
            require(target not in targets, 'Duplicate audio target')
            targets.add(target)
            binary = read(target)
            pcm = pcm_sample(binary, frames)
            wave = canonical_wave(pcm)
            require(git_blob(wave) == blob, 'PCM does not match pinned source WAV: ' + name)
            clip_receipts[name] = {'target': target, 'frames': frames, 'sample_rate': RATE,
                                   'channels': 1, 'bits': 16, 'source_wav_git_blob': blob,
                                   'pcm_sha256': sha(pcm), 'resource_sha256': sha(binary)}
        actual_targets = {n for n in names if re.fullmatch(r'assets/\.godot/imported/[^/]+\.wav-[0-9a-f]{32}\.sample', n)}
        require(actual_targets == targets, 'Unexpected imported WAV sample inventory')
        scripts = [f'audio/{name}' for name in AUDIO_SCRIPTS] + ['ui/SettingsHomeScreen']
        if require_credits:
            scripts.extend(('ui/CreditsHomeScreen', 'ui/EngineLegalNotices'))
        code_receipts = {}
        for script in scripts:
            stem = 'assets/scripts/' + script
            remap = read(stem + '.gd.remap')
            require(re.fullmatch(rb'\[remap\]\s+path="res://scripts/' + re.escape(script.encode()) + rb'\.gdc"\s*', remap), 'Wrong script remap: ' + script)
            code = read(stem + '.gdc')
            require(len(code) > 12 and code.startswith(b'GDSC'), 'Invalid compiled script: ' + script)
            code_receipts[script] = {'bytes': len(code), 'sha256': sha(code)}
        main = re.fullmatch(rb'\[remap\]\s+path="res://(\.godot/exported/[0-9]+/export-[0-9a-f]{32}-Main\.scn)"\s*', read('assets/scenes/Main.tscn.remap'))
        require(main is not None, 'Wrong Main scene remap')
        main_scene = read('assets/' + main.group(1).decode('ascii'))
        require(len(main_scene) >= 32 and main_scene.startswith(b'RSRC') and struct.unpack_from('<II', main_scene, 12) == (4, 3), 'Invalid Main binary scene')
        require(b'res://scripts/audio/MainAudioBridge.gd\0' in main_scene, 'Main audio bridge path absent')
    with apk.open('rb') as stream:
        checksum = hashlib.sha256()
        for chunk in iter(lambda: stream.read(MIB), b''):
            checksum.update(chunk)
    return {'scope': 'pinned_audio_pcm_and_packaged_resource_contract', 'source_wav_head': SOURCE_HEAD,
            'apk_sha256': checksum.hexdigest(), 'archive_entries': len(entries),
            'clips': clip_receipts, 'scripts': code_receipts, 'credits_required': require_credits,
            'project_autoload_verified': True, 'main_audio_bridge_path_present': True,
            'runtime_certified': False, 'limits': ['Restricted Godot 4.3 RSRC PCM layout; no general resource parser.',
            'Canonical WAV Git blobs match pinned source; script bytecode equivalence is not asserted.',
            'No signing, physical audio listening, licensing approval, or gameplay certification.']}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('apk', type=Path)
    parser.add_argument('--require-credits', action='store_true')
    parser.add_argument('--out', type=Path)
    args = parser.parse_args()
    try:
        result = inspect(args.apk, args.require_credits)
        if args.out:
            args.out.write_text(json.dumps(result, indent=2) + '\n', encoding='utf-8')
        print(f"PASS Android audio package: {len(result['clips'])} exact PCM source WAVs, {len(result['scripts'])} compiled scripts and autoload")
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, struct.error) as error:
        parser.exit(1, f'Audio package audit failed: {error}\n')


if __name__ == '__main__':
    main()
