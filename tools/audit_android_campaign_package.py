"""Read-only Godot 4.3 APK campaign inventory; not a runtime certification."""
import argparse
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

MAX_ARCHIVE = 256 * 1024 * 1024
MAX_UNPACKED = 512 * 1024 * 1024
MAX_ENTRY = 128 * 1024 * 1024
MAX_FILES = 20000
SCENES = {"Main": "Main"}
SCENES.update({f"CampaignChapter{i:02d}": f"CampaignChapter{i:02d}" if i <= 29 else "CampaignOperationScreen" for i in range(1, 51)})


def need(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def inspect(apk):
    apk = Path(apk)
    need(0 < apk.stat().st_size <= MAX_ARCHIVE, "Invalid APK size")
    with zipfile.ZipFile(apk) as z:
        entries = z.infolist()
        need(0 < len(entries) <= MAX_FILES, "Invalid archive inventory")
        need(sum(e.file_size for e in entries) <= MAX_UNPACKED, "Oversized archive expansion")
        need(all(e.file_size <= MAX_ENTRY and not (e.flag_bits & 1) for e in entries), "Oversized or encrypted entry")
        names = {e.filename for e in entries}
        need(len(names) == len(entries), "Duplicate archive entry")
        for name in names:
            need(not name.startswith('/') and '\\' not in name and all(p not in ('', '.', '..') for p in name.rstrip('/').split('/')), "Ambiguous archive path: " + name)
        need(z.testzip() is None, "Archive CRC failure")
        need('AndroidManifest.xml' in names, 'Missing Android manifest')
        def read(name):
            need(name in names, 'Missing packaged resource: ' + name)
            data = z.read(name)
            need(bool(data), 'Empty packaged resource: ' + name)
            return data
        need(read('assets/project.binary').startswith(b'ECFG'), 'Invalid compiled project configuration')
        scenes, scripts, targets = {}, {}, set()
        for scene, script in SCENES.items():
            scene_path = f'assets/scenes/{scene}.tscn.remap'
            remap = read(scene_path)
            match = re.fullmatch(rb'\[remap\]\s+path="res://(\.godot/exported/[0-9]+/export-[0-9a-f]{32}-' + scene.encode('ascii') + rb'\.scn)"\s*', remap)
            need(match is not None, 'Invalid scene remap: ' + scene_path)
            target = 'assets/' + match.group(1).decode('ascii')
            need(target not in targets, 'Duplicate scene target: ' + target)
            targets.add(target)
            data = read(target)
            need(len(data) >= 32 and data[:4] == b'RSRC' and struct.unpack_from('<II', data, 12) == (4, 3), 'Invalid Godot 4.3 binary scene: ' + target)
            script_path = f'res://scripts/ui/{script}.gd'
            need(script_path.encode('ascii') + b'\0' in data, 'Expected script path absent from binary scene: ' + scene)
            scenes[scene] = {'remap': scene_path, 'binary': target, 'bytes': len(data), 'sha256': digest(data), 'script_path_present': script_path}
            if script in scripts:
                continue
            stem = f'assets/scripts/ui/{script}'
            compiled = stem + '.gdc'
            script_remap = read(stem + '.gd.remap')
            need(re.fullmatch(rb'\[remap\]\s+path="res://scripts/ui/' + script.encode('ascii') + rb'\.gdc"\s*', script_remap) is not None, 'Invalid script remap: ' + script)
            code = read(compiled)
            need(len(code) > 12 and code.startswith(b'GDSC'), 'Invalid compiled script: ' + compiled)
            scripts[script] = {'binary': compiled, 'bytes': len(code), 'sha256': digest(code)}
        actual = {n for n in names if re.fullmatch(r'assets/scenes/CampaignChapter[^/]*\.tscn\.remap', n)}
        need(actual == {v['remap'] for k, v in scenes.items() if k != 'Main'}, 'Unexpected campaign scene inventory')
    with apk.open('rb') as stream:
        h = hashlib.sha256()
        for chunk in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(chunk)
        sha = h.hexdigest()
    return {'scope': 'packaged_campaign_resource_presence_and_headers', 'apk_sha256': sha, 'archive_entries': len(entries), 'campaign_scenes': len(scenes)-1, 'script_count_including_main': len(scripts), 'scenes': scenes, 'scripts': scripts, 'runtime_certified': False, 'source_equivalence_certified': False, 'limitations': ['Exact remap targets, binary headers, expected script path bytes and CRC only.', 'Does not parse scene property values, establish bytecode equivalence, execute a chapter, or validate signing.']}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('apk', type=Path)
    p.add_argument('--out', type=Path)
    a = p.parse_args()
    try:
        r = inspect(a.apk)
        if a.out:
            a.out.write_text(json.dumps(r, indent=2) + '\n', encoding='utf-8')
        print(f"PASS Android packaged campaign: {r['campaign_scenes']} chapters, Main, {r['script_count_including_main']} distinct script resources")
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, struct.error) as e:
        p.exit(1, 'Campaign package audit failed: ' + str(e) + '\n')


if __name__ == '__main__':
    main()
