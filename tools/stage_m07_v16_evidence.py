"""Stage only digest-verified M07 Actions evidence; never certify a deployment."""
import argparse
import hashlib
import json
import re
import shutil
import stat
from pathlib import Path
from zipfile import ZipFile

STEMS = ('M07LandingShipV1', 'M07StudioControlsV1', 'CampUnifiedStudioAdapterV1',
         'M07InspectionFinishV16', 'M07InspectionDamageV16', 'M07InspectionMechanismsV16',
         'M07InspectionSurfaceV16', 'M07StudioFrameV16')
BROWSER = {'report.json'} | {f'm07-{w}-D{d}.png' for w in (1280, 844) for d in (0, 3)}
PRE = BROWSER | {'studio-version.json', 'check-m07.cjs'} | {
    f'{s}.gd' for s in STEMS[:2]} | {f'scripts/ui/{s}.gd' for s in STEMS}
NATIVE = {f'{m}-{v}.png' for m in ('baseline', 'candidate') for v in (
    '0', '1', '2', '3', '4', 'ramp', 'damage', 'repair', 'bridge-macro', 'stern-macro',
    'deck-macro', 'ramp-macro')} | {'receipt.json', 'rgb-audit.json', 'native.log',
    'checkout.txt', 'source-sha256.txt', 'import.log'}
LIMIT = 16_000_000
TOTAL = 100_000_000


def need(ok, message):
    if not ok:
        raise ValueError(message)


def strict_json(data):
    def pairs(items):
        result = {}
        for k, v in items:
            need(k not in result, 'duplicate JSON key: ' + k)
            result[k] = v
        return result
    def constant(v):
        raise ValueError('nonfinite JSON constant: ' + v)
    return json.loads(data, object_pairs_hook=pairs, parse_constant=constant)


def read_verified(path, digest, expected):
    need(re.fullmatch(r'[a-f0-9]{64}', digest), 'invalid expected SHA256')
    dirs = {str(p) + '/' for n in expected for p in Path(n).parents if str(p) != '.'}
    with Path(path).open('rb') as f:
        h = hashlib.sha256()
        size = 0
        while chunk := f.read(1024 * 1024):
            size += len(chunk)
            need(size <= TOTAL, 'oversized ZIP')
            h.update(chunk)
        need(h.hexdigest() == digest, 'ZIP SHA256 mismatch')
        f.seek(0)
        with ZipFile(f) as z:
            seen, files, total = set(), {}, 0
            for info in z.infolist():
                n = info.filename
                need(n == info.orig_filename and n not in seen, 'duplicate or truncated ZIP path')
                seen.add(n)
                kind = stat.S_IFMT(info.external_attr >> 16)
                if info.is_dir():
                    need(n in dirs and kind in (0, stat.S_IFDIR) and info.file_size == 0,
                         'unexpected ZIP directory: ' + n)
                    continue
                need(n in expected and kind in (0, stat.S_IFREG), 'unexpected ZIP file: ' + n)
                total += info.file_size
                need(0 < info.file_size <= LIMIT and total <= TOTAL, 'invalid ZIP entry size: ' + n)
                data = z.read(info)  # includes CRC validation
                if n.endswith('.json'):
                    value = strict_json(data)
                    need(isinstance(value, list if n == 'report.json' else dict), 'invalid JSON root: ' + n)
                files[n] = data
            need(set(files) == expected, 'missing ZIP files: ' + ', '.join(sorted(expected - files.keys())))
        return files


def stage(output, native, pre, public=None):
    # Validate every archive before creating any output directory.
    groups = {'native': read_verified(*native, NATIVE), 'predeploy': read_verified(*pre, PRE)}
    if public is not None:
        groups['public'] = read_verified(*public, BROWSER)
    output = Path(output)
    output.mkdir(exist_ok=False)
    try:
        for role, files in groups.items():
            for name, data in files.items():
                target = output / role / name
                target.parent.mkdir(parents=True, exist_ok=True)
                with target.open('xb') as f:
                    f.write(data)
        receipt = {'native_sha256': native[1], 'predeploy_sha256': pre[1],
                   'public_sha256': public[1] if public else None,
                   'files': {role: {n: hashlib.sha256(b).hexdigest() for n, b in sorted(files.items())}
                             for role, files in groups.items()},
                   'scope': 'ZIP identity, inventory and CRC only; no rendering or publication approval'}
        (output / 'stage-receipt.json').write_text(json.dumps(receipt, indent=2) + '\n', encoding='utf-8')
    except BaseException:
        shutil.rmtree(output)
        raise
    return receipt


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('output', type=Path)
    p.add_argument('--native', nargs=2, required=True, metavar=('ZIP', 'SHA256'))
    p.add_argument('--predeploy', nargs=2, required=True, metavar=('ZIP', 'SHA256'))
    p.add_argument('--public', nargs=2, metavar=('ZIP', 'SHA256'))
    a = p.parse_args()
    print(json.dumps(stage(a.output, a.native, a.predeploy, a.public), indent=2))


if __name__ == '__main__':
    main()
