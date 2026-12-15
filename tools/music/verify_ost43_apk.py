"""Verify soundtrack import remaps and resource bytes inside an Android ZIP."""
import hashlib
import re
import zipfile


def require(ok, message):
    if not ok:
        raise ValueError(message)


def mapping(text, name):
    paths = re.findall(r'^path="res://([^"\r\n]+)"$', text, re.M)
    require(len(paths) == 1, 'Expected one Vorbis remap: ' + name)
    path = paths[0]
    pattern = r'\.godot/imported/' + re.escape(name) + r'\.ogg-[0-9a-f]{32}\.oggvorbisstr'
    require(re.fullmatch(pattern, path) is not None, 'Wrong Vorbis remap: ' + name)
    return path


def verify_apk(repo, apk, receipt):
    repo = repo.resolve()
    result = {}
    ids = [t['id'] for t in receipt['tracks']]
    require(len(ids) == len(set(ids)) and len(ids) > 0, 'Invalid soundtrack receipt inventory')
    with zipfile.ZipFile(apk) as z:
        names = z.namelist()
        require(len(names) == len(set(names)), 'Duplicate APK entries')
        inventory = set(names)
        expected = set()
        for name in ids:
            require(re.fullmatch(r'[a-z0-9_]+', name) is not None, 'Invalid track ID')
            sidecar = 'assets/audio/music/' + name + '.ogg.import'
            source = repo / sidecar
            require(source.is_file() and not source.is_symlink(), 'Missing source remap: ' + name)
            rel = mapping(source.read_text(encoding='utf-8'), name)
            packed_sidecar = 'assets/' + sidecar
            require(packed_sidecar in inventory, 'Missing APK remap: ' + name)
            require(z.getinfo(packed_sidecar).file_size <= 65536, 'Oversized APK remap: ' + name)
            require(mapping(z.read(packed_sidecar).decode('utf-8'), name) == rel, 'APK remap mismatch: ' + name)
            member = 'assets/' + rel
            require(member not in expected and member in inventory, 'Missing or duplicate APK resource: ' + name)
            expected.add(member)
            local = repo / rel
            require(local.is_file() and not local.is_symlink(), 'Missing local import: ' + name)
            size = local.stat().st_size
            require(0 < size <= 16 * 1024 * 1024 and z.getinfo(member).file_size == size, 'APK imported music size mismatch: ' + name)
            data = local.read_bytes()
            require(z.read(member) == data, 'APK imported music bytes differ: ' + name)
            result[name] = {'member': member, 'bytes': size, 'sha256': hashlib.sha256(data).hexdigest()}
        actual = {n for n in names if n.startswith('assets/.godot/imported/') and n.endswith('.oggvorbisstr') and any(n.startswith('assets/.godot/imported/' + name + '.ogg-') for name in ids)}
        require(actual == expected, 'APK soundtrack remap inventory mismatch')
        remaps = {n for n in names if n.startswith('assets/assets/audio/music/') and n.endswith('.ogg.import')}
        require(remaps == {'assets/assets/audio/music/' + name + '.ogg.import' for name in ids}, 'APK soundtrack sidecar inventory mismatch')
    return result
