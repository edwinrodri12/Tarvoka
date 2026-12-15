#!/usr/bin/env python3
"""Make labeled, non-authoritative review sheets from audited A06 renders."""
import argparse
import hashlib
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps

ANGLES = ('front', 'rear', 'left', 'right', 'top', 'bottom', 'three_quarter')
GROUPS = (
    ('Canonical comparison (top A06 / bottom Bastion)', 7,
     [f'{role}_{angle}' for role in ('a06', 'bastion') for angle in ANGLES]),
    ('Eight factions and restored faction 0', 3,
     [f'faction_{n}' for n in range(8)] + ['faction_restored']),
    ('360-degree orbit', 4, [f'orbit_{n:03d}' for n in range(0, 360, 45)]),
    ('Mechanical macro views', 2, [f'macro_{n}' for n in ('rotor', 'gear', 'nose', 'ramp')]),
    ('LOD 6 / 8 / 13 at identical distance', 3, [f'lod_{n}' for n in (6, 8, 13)]),
)


def render(folder, result, output, tile_width=360, tile_height=240):
    folder, output = Path(folder), Path(output)
    tags = [tag for _, _, group in GROUPS for tag in group]
    if result.get('status') != 'coverage_pass' or set(result.get('rgba_sha256', {})) != set(tags):
        raise ValueError('Successful complete art coverage audit required')
    if tile_width < 160 or tile_height < 100:
        raise ValueError('Tiles too small for meaningful review')
    if folder.resolve() == output.resolve() or output.suffix.lower() != '.png':
        raise ValueError('Separate PNG output required')
    if output.resolve().parent == folder.resolve():
        raise ValueError('Write review sheet outside original evidence folder')
    gap, header, label_h = 12, 34, 24
    font = ImageFont.load_default()
    width = max(cols for _, cols, _ in GROUPS) * (tile_width + gap) + gap
    height = 54 + sum(header + ((len(group)+cols-1)//cols)*(tile_height+label_h+gap) for _, cols, group in GROUPS) + gap
    sheet = Image.new('RGB', (width, height), '#19212a')
    draw = ImageDraw.Draw(sheet)
    draw.text((gap, 10), 'TARVOKA A06 | source ' + result['source_commit'], font=font, fill='white')
    draw.text((gap, 30), 'Review only - no artistic approval or measured Android FPS', font=font, fill='#bfcad4')
    y = 54
    for title, cols, group in GROUPS:
        draw.text((gap, y+8), title, font=font, fill='#f2d68c')
        y += header
        for i, tag in enumerate(group):
            x = gap + (i % cols)*(tile_width+gap)
            top = y + (i // cols)*(tile_height+label_h+gap)
            with Image.open(folder / (tag+'.png')) as raw:
                original = raw.convert('RGBA')
                if hashlib.sha256(original.tobytes()).hexdigest() != result['rgba_sha256'][tag]:
                    raise ValueError('Frame changed after audit: '+tag)
                preview = ImageOps.contain(original, (tile_width, tile_height), Image.Resampling.LANCZOS)
                sheet.paste(preview, (x+(tile_width-preview.width)//2, top+(tile_height-preview.height)//2), preview)
            label = tag
            if tag.startswith('lod_'):
                budget = result['budgets'][tag.split('_')[1]]
                label += ' | %d triangles' % budget['triangles']
            draw.text((x, top+tile_height+4), label, font=font, fill='white')
        y += ((len(group)+cols-1)//cols)*(tile_height+label_h+gap)
    # Do not put derived PNGs into the exact-frame evidence directory.
    output.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(output, format='PNG')
    return {'source_commit': result['source_commit'], 'frames': len(tags),
            'identical_lod_images': len({result['rgba_sha256'][f'lod_{n}'] for n in (6, 8, 13)}) < 3,
            'artistic_approval': False, 'output': str(output)}


def main():
    from review_a06_art_coverage import audit
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('folder', type=Path)
    parser.add_argument('--source', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    print(render(args.folder, audit(args.folder, args.source), args.output))


if __name__ == '__main__':
    main()
