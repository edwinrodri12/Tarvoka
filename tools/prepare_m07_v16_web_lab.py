"""Prepare M07 V1.6 in a disposable Web Studio checkout; never publish.

Stage emits an overlay, not a replacement of the shared Studio. Copy its
scripts/ui files into the disposable assembled checkout before Godot export.
Stamp emits only the two updated web files after validating the actual PCK.
The caller must retain the assembled tree and use the existing browser gate.
"""
import argparse
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

from review_m07_v16_package import (
    MAX_PACK, SOURCES, identity, need,
    unique_json, verify_candidate,
)

HOST_TEMPLATE = 'scripts/publishing/CampUnifiedStudioAdapterV1.gd.txt'
LINK = ('<a style="color:inherit" href="?unidad=m07" '
        'aria-label="Revisar M07 buque de desembarco en el mismo visor">'
        'M07 Desembarco V1.5</a>')
INSPECTION_LINK = LINK.replace('Desembarco V1.5', 'Desembarco V1.6')


def fresh_output(destination, roots, writer):
    target = Path(destination).resolve()
    need(not target.exists(), 'output already exists')
    need(all(not target.is_relative_to(Path(root).resolve()) for root in roots),
         'output must be outside input trees')
    need(target.parent.is_dir(), 'output parent must exist')
    tmp = Path(tempfile.mkdtemp(prefix='.m07-lab-', dir=target.parent))
    try:
        result = writer(tmp)
        need(not target.exists(), 'output appeared during preparation')
        tmp.rename(target)
        return result
    finally:
        if tmp.exists():
            shutil.rmtree(tmp)


def checkout(source):
    commit = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    need(re.fullmatch("[a-f0-9]{40}", commit), "invalid checkout commit")
    for path in (*SOURCES[:2], HOST_TEMPLATE, *SOURCES[3:], "tools/prepare_m07_v16_studio_overlay.cjs"):
        data = subprocess.check_output(["git", "-C", str(source), "show", f"{commit}:{path}"])
        need((source / path).read_bytes() == data, "dirty candidate source: " + path)
    return commit


def stage(source, assembled, destination):
    source, assembled = Path(source).resolve(), Path(assembled).resolve()
    need(source != assembled, 'use a disposable assembled checkout')
    commit = checkout(source)
    # Guard against silently replacing a newer M03/A08/shared host or
    # mixing the stable M07 dependencies with an unrelated snapshot.
    for path in SOURCES[:2]:
        need((source / path).read_bytes() == (assembled / path).read_bytes(),
             'assembled base source differs: ' + path)
    need((source / HOST_TEMPLATE).read_bytes() == (assembled / SOURCES[2]).read_bytes(),
         'assembled host differs from reviewed template')
    for path in SOURCES[3:]:
        existing = assembled / path
        need(not existing.exists() or existing.read_bytes() == (source / path).read_bytes(),
             'assembled candidate source differs: ' + path)

    def write(tmp):
        for path in SOURCES:
            (tmp / path).parent.mkdir(parents=True, exist_ok=True)
            if path == SOURCES[2]:
                subprocess.run(['node', str(source / 'tools/prepare_m07_v16_studio_overlay.cjs'),
                                str(assembled / path), str(tmp / path)], check=True)
            else:
                shutil.copyfile(source / path, tmp / path)
        result = {"source_commit": commit, **identity(tmp)}
        (tmp / 'm07-overlay-identity.json').write_text(json.dumps(result, indent=2) + '\n')
        return result

    return fresh_output(destination, (source, assembled), write)


def stamp(assembled, exported, destination, source_commit, overlay_receipt):
    assembled, exported = Path(assembled).resolve(), Path(exported).resolve()
    need(re.fullmatch('[a-f0-9]{40}', source_commit), 'invalid source commit')
    expected = identity(assembled)
    need(unique_json(Path(overlay_receipt).read_bytes()) == {"source_commit": source_commit, **expected},
         "assembled sources differ from pre-export overlay receipt")
    pack_path = exported / 'index.pck'
    need(100 <= pack_path.stat().st_size <= MAX_PACK, "invalid PCK size")
    pack = pack_path.read_bytes()
    manifest = unique_json((exported / 'studio-version.json').read_bytes())
    need(not any(k in manifest for k in expected), 'manifest already has inspection fields')
    # Never relabel a stable pack: validate actual compiled resource
    # inventory and existing base/source/bundle identity before writing.
    candidate = dict(manifest, **expected)
    receipt = verify_candidate(pack, candidate, expected, source_commit)
    html = (exported / 'index.html').read_bytes()
    old, new = LINK.encode(), INSPECTION_LINK.encode()
    need(html.count(old) == 1 and new not in html, 'missing/ambiguous M07 HTML link')
    updated = html.replace(old, new, 1)
    need(updated.replace(new, old, 1) == html, 'HTML replacement not reversible')

    def write(tmp):
        (tmp / 'studio-version.json').write_text(json.dumps(candidate, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
        (tmp / 'index.html').write_bytes(updated)
        (tmp / 'm07-web-lab-receipt.json').write_text(json.dumps(receipt, indent=2) + '\n')
        return receipt

    return fresh_output(destination, (assembled, exported), write)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='mode', required=True)
    p = sub.add_parser('stage')
    p.add_argument('source', type=Path)
    p.add_argument('assembled', type=Path)
    p.add_argument('output', type=Path)
    p = sub.add_parser('stamp')
    p.add_argument('assembled', type=Path)
    p.add_argument('exported', type=Path)
    p.add_argument('output', type=Path)
    p.add_argument('--source-commit', required=True)
    p.add_argument('--overlay-receipt', type=Path, required=True)
    a = parser.parse_args()
    result = (stage(a.source, a.assembled, a.output) if a.mode == 'stage'
              else stamp(a.assembled, a.exported, a.output, a.source_commit, a.overlay_receipt))
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
