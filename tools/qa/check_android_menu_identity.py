#!/usr/bin/env python3
"""Recognize the certified Home and Settings headers at the fixed QA viewport.

Masks are downsampled text-color silhouettes from run 49048222073, offline
artifact 16648442957, cycle-01/resume.png and cycle-01/settings.png. The
settings screen_tab mask was replaced after the integrated 15-dec settings
layout (tabs PANTALLA..SONIDO): run 50332285034, artifact 17242483811,
cycle-01/settings.png; it scores 1.0 on all six settings captures of that
run (normal and offline) and 0.0 on their home frames.
Both home masks were replaced on 25-dec, when the slogan grew from 11 to 13
px. Source: a local render of the start screen at this viewport and stretch.
That render gives the previous masks the very scores of the emulator capture
of run 51805192696 (title .9198, subtitle .6240), and .996/.981 with the old
letters. The new subtitle mask rejects the old letters (.59) and settings (.52).
This is a visual regression gate, not OCR, gameplay or device certification.
An intentional branding/layout change requires reviewed replacement masks.
"""
import argparse
import base64
import json
from pathlib import Path

from PIL import Image

VIEWPORT = (2280, 1080)
MIN_DICE = .82
# (name, crop, color, mask size, packed bits in row-major order)
TEMPLATES = {
    'home': (
        ('title', (136, 45, 344, 80), 'white', (52, 9), '/nH2M/Mxgwcb42M2PDDxmyY7w8MNnzbhvGwx+eNuG8fjH5scYzZ+MY2xx/N8YzDZnD4zwwAAAAAAAAA='),
        ('subtitle', (136, 100, 492, 120), 'gold', (89, 6), 'AAAAAAAAAAAAAAB/9vtYDWruB//7+7TbLqxHt1kBb+t9WW2XdiPbrIC21b6t96t/gf/fwFraf3AAAAAAAAAAAAAAAA=='),
    ),
    'settings': (
        ('title', (14, 39, 389, 75), 'gold', (94, 9), '+IcjOJmAEBiRO+875z7N8sYAwGbF773jHMtsazwCA9sWCMQMW+2xuPAYD2xeI9wz7xzG48BgfbEcjBjPtnMy34EB/swyMDNjzMfJ5gwEefeI94AAAAAAAAAAYAAAAAAAAAAAAAADgAAAAA=='),
        # PANTALLA tab label of the settings layout integrated on 15-dec
        # (5a3ad25f); see the module docstring for its source capture.
        ('screen_tab', (168, 127, 300, 152), 'white', (33, 6), 'AAAAAByX2SMK706Th3enScJu1r+wAAAAAA=='),
    ),
}


def unpack_mask(encoded, size):
    raw = base64.b64decode(encoded, validate=True)
    n = size[0] * size[1]
    if len(raw) != (n + 7) // 8:
        raise ValueError('Invalid mask length')
    return {(i % size[0], i // size[0]) for i in range(n) if raw[i // 8] & (128 >> (i % 8))}


def color_mask(image, crop, color, size):
    region = image.crop(crop)
    if color == 'white':
        pixels = bytes(255 if min(r, g, b) >= 135 and max(r, g, b) - min(r, g, b) < 65 else 0
                       for r, g, b in region.getdata())
    elif color == 'gold':
        pixels = bytes(255 if r >= 150 and g >= 100 and r >= b + 45 and g >= b + 20 else 0
                       for r, g, b in region.getdata())
    else:
        raise ValueError('Unknown mask color')
    reduced = Image.frombytes('L', region.size, pixels).resize(size, Image.Resampling.BOX)
    return {(i % size[0], i // size[0]) for i, p in enumerate(reduced.getdata()) if p >= 48}


def mask_score(actual, expected):
    # Tolerate one reduced cell of antialiasing/position variation, without
    # allowing a large translation or a solid filled region to pass.
    if not actual or not expected:
        return 0.0
    return max(2 * len({(x + dx, y + dy) for x, y in actual} & expected) / (len(actual) + len(expected))
               for dx in (-1, 0, 1) for dy in (-1, 0, 1))


def scores(path, target):
    with Image.open(path) as image:
        if image.format != 'PNG' or image.size != VIEWPORT:
            raise ValueError(f'Unexpected PNG viewport: {path}')
        rgb = image.convert('RGB')
    return {name: mask_score(color_mask(rgb, crop, color, size), unpack_mask(encoded, size))
            for name, crop, color, size, encoded in TEMPLATES[target]}


def check(path, target):
    values = scores(path, target)
    if min(values.values()) < MIN_DICE:
        raise ValueError(f'Unexpected {target} header in {path}: {values}')
    return values


def audit(directory):
    directory = Path(directory)
    frames = [('launch.png', 'home'), ('relaunch.png', 'home')]
    for cycle in range(1, 4):
        frames.extend((f'cycle-{cycle:02d}/{stage}.png', target)
                      for stage, target in (('resume', 'home'), ('settings', 'settings'), ('return', 'home')))
    return {'status': 'PASS', 'viewport': list(VIEWPORT), 'minimum_dice': MIN_DICE,
            'frames': {name: {'target': target, 'scores': check(directory / name, target)}
                       for name, target in frames}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.directory), indent=2))
    except (OSError, ValueError) as error:
        parser.exit(1, f'Menu identity failed: {error}\n')


if __name__ == '__main__':
    main()
