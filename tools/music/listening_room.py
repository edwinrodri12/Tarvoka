"""Produce an offline listening room for the exact OST43 catalog."""
import argparse
import json
from pathlib import Path
from zipfile import ZipFile

from audit_ost43_artistic_review import catalog


def page(tracks):
    template = Path(__file__).with_suffix('.html').read_text(encoding='utf-8')
    data = json.dumps(tracks, ensure_ascii=False).replace('<', r'\u003c')
    return template.replace('/*TRACKS*/[]', data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    repo = Path(__file__).resolve().parents[2]
    tracks = list(catalog(repo).values())
    with ZipFile(args.output, 'x') as bundle:
        for track in tracks:
            filename = track['id'] + '.ogg'
            track['files'] = [filename]
            bundle.write(repo/'assets/audio/music'/filename, filename)
        bundle.writestr('Escuchar.html', page(tracks))


if __name__ == '__main__':
    main()
