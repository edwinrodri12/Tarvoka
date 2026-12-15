#!/usr/bin/env python3
"""A03 distribution checks: source identity and compiled package presence only."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile

UI = Path('scripts/ui')
ART = 'A03LoiteringArtV1'
PLAYBACK = 'A03InspectionPlaybackV1'
ACTIONS = 'A03BattleActionsV1'
WEB_STEMS = (ART, PLAYBACK, 'UnitModels3D', 'BastionStudioAdapter')
APK_STEMS = (ART, ACTIONS, 'UnitModels3D', 'BattleTerrain3D', 'Battle3DMapView')


def need(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def source_identity(root, *, assembled_studio=False):
    ui = Path(root) / UI
    model = (ui / 'UnitModels3D.gd').read_bytes()
    adapter = (ui / 'BastionStudioAdapter.gd').read_bytes()
    paths = [ui / (stem + '.gd') for stem in (ART, PLAYBACK, ACTIONS)]
    if not any(p.exists() for p in paths) and b'A03Art' not in model and b'A03PreviewArt' not in adapter:
        return {}
    need(all(p.is_file() for p in paths), 'Incomplete A03 source inventory')
    art, playback, actions = (p.read_bytes() for p in paths)
    revisions = re.findall(rb'const REVISION:String="([0-9]+\.[0-9]+\.[0-9]+)"', art)
    need(len(revisions) == 1, 'Missing or ambiguous A03 revision')
    need(b'A03Art.build(faction,art_level)' in model and b'"loitering"' in model,
         'Missing A03 shared model factory')
    for marker in (b'A03PreviewArt', b'A03Playback', b'"a03","loitering","municion_merodeadora"', b'func _a03_rebuild('):
        need(marker in adapter, 'Missing A03 Studio entry: ' + marker.decode())
    terrain = (ui / 'BattleTerrain3D.gd').read_bytes()
    need(b'A03Actions' in terrain, 'Missing A03 tactical wiring in terrain')
    identity = {'a03': 'V' + revisions[0].decode() + ' EN REVISION',
            'a03_entry': '?unidad=a03', 'a03_source_sha256': digest(art),
            'a03_playback_sha256': digest(playback), 'a03_actions_sha256': digest(actions),
            'a03_factory_sha256': digest(model), 'a03_adapter_sha256': digest(adapter),
            'a03_terrain_sha256': digest(terrain)}
    if assembled_studio:
        identity['a03_source_scope'] = 'assembled_studio'
    else:
        battle = (ui / 'Battle3DMapView.gd').read_bytes()
        need(b'A03Actions' in battle, 'Missing A03 tactical wiring in map')
        identity['a03_map_sha256'] = digest(battle)
    return identity


def web_identity(root, pack, *, assembled_studio=False):
    identity = source_identity(root, assembled_studio=assembled_studio)
    if not identity:
        return {}
    from review_a08_pck import inspect_pack
    result = inspect_pack(pack, False, WEB_STEMS)
    resources = result['resources']
    paths = ['res://scripts/ui/' + stem + suffix for stem in WEB_STEMS for suffix in ('.gdc', '.gd.remap')]
    need(all(p in resources for p in paths), 'Incomplete A03 compiled Web Studio')
    identity['a03_web_resources'] = {p: resources[p] for p in paths}
    return identity


def audit_apk(root, apk):
    identity = source_identity(root)
    if not identity:
        return {'status': 'a03_not_present'}
    resources = {}
    with ZipFile(apk) as archive:
        names = archive.namelist()
        need(len(names) == len(set(names)), 'Duplicate APK entries')
        project = {}
        for name in names:
            if not name.startswith('assets/') or name.endswith('/'):
                continue
            path = name[len('assets/'):].removeprefix('res://')
            need('\\' not in path and all(part not in ('', '.', '..') for part in path.split('/')),
                 'Ambiguous APK resource: ' + path)
            need(path not in project, 'Duplicate normalized APK resource: ' + path)
            need(not path.rsplit('/', 1)[-1].startswith(PLAYBACK + '.'),
                 'A03 inspection controller leaked into APK')
            project[path] = name
        for stem in APK_STEMS:
            base = 'scripts/ui/' + stem
            need(base + '.gd' not in project, 'Unexpected raw A03 gameplay script: ' + base)
            compiled = base + '.gdc'
            remap = base + '.gd.remap'
            for path in (compiled, remap):
                need(path in project, 'Missing A03 gameplay resource: ' + path)
                entry = archive.getinfo(project[path])
                need(0 < entry.file_size <= 16 * 1024 * 1024, 'Invalid A03 resource size: ' + path)
                data = archive.read(entry)
                if path == compiled:
                    need(len(data) > 12 and data[:4] == b'GDSC', 'Invalid compiled A03 script: ' + path)
                else:
                    need(data == ('[remap]\n\npath="res://' + compiled + '"\n').encode(), 'Invalid A03 remap: ' + path)
                resources[path] = {'bytes': len(data), 'sha256': digest(data)}
    return {'status': 'a03_package_pass', **identity, 'compiled_resources': resources,
            'android_runtime_tested': False, 'artistic_approval': False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=Path('.'))
    parser.add_argument('--apk', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    args.output.unlink(missing_ok=True)
    try:
        result = audit_apk(args.root, args.apk)
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(result, indent=2) + '\n')
        print(result['status'])
    except (ValueError, OSError, RuntimeError) as error:
        parser.exit(1, str(error) + '\n')


if __name__ == '__main__':
    main()
