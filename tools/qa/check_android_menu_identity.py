#!/usr/bin/env python3
"""Recognize the certified Home, Settings and Command headers at the fixed QA viewport.

Masks are downsampled text-color silhouettes from run 49048222073, offline
artifact 16648442957, cycle-01/resume.png and cycle-01/settings.png.
Command markers are from run 49059251980, artifact 16652728937,
android/command.png, after the first real turn.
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
        ('title', (136, 45, 344, 80), 'white', (52, 9), '/GHmEcIxj8cfY383GDDxmjYz48MNG7ZhvDww2fNuG8ZDH542Ybx+MfmxxjNn4xjbnH83xjMNmMPjPDA='),
        ('subtitle', (136, 103, 437, 120), 'gold', (75, 5), 'VoegAICQGpMIHv7/YFf/A9/933/XbA79onv2/u++/4H//A9+t3QACAAAAAAgAAA='),
    ),
    'settings': (
        ('title', (14, 39, 389, 75), 'gold', (94, 9), '+IcjOJmAEBiRO+875z7N8sYAwGbF773jHMtsazwCA9sWCMQMW+2xuPAYD2xeI9wz7xzG48BgfbEcjBjPtnMy34EB/swyMDNjzMfJ5gwEefeI94AAAAAAAAAAYAAAAAAAAAAAAAADgAAAAA=='),
        ('screen_tab', (229, 128, 354, 153), 'white', (31, 6), 'YkcAAOz+2RHd6bJzO9fk5N2p72AAAAAA'),
    ),
    'command': (
        ('title', (18, 32, 615, 70), 'gold', (149, 10), 'AAAAAAAAAAAAAAAAAAAAAAAAA+Y9icZEAIDnsf/Dg8eGMYieHB8x7N82cAQPvZ//Ph88MYzm+fAhzabN44BgYQ7M2xDNgZznNkzBHn2sbhQCBg9WZ9jGbw7lvbPGCPPPY3nwMDBy8zzGM3h3fb2eME/eORtPgYCCE5m2MZsC++3s0YJm2Y+bRggH3JzNnw+eFtHnfPgSFEw4zjBAHPRmZHB48LKNE8OAAAAAAAAAAAAAAAAAAAAAAAAAAA=='),
        ('save_label', (73, 598, 350, 644), 'white', (69, 12), 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAADw/be9vPb/vYeEbfUtp/elLjwvb+n/O7kpceHv/3/5n+l/jwc066VImUumAAAAAAAAAAAAAAAAAAAAAAAA='),
        ('resume_label', (73, 342, 375, 383), 'white', (76, 10), 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAYDubcvZz2+kxh4Ljvyl1NcnTOHw7uvKXc9ydM4cCvu/v1T9Lf6xAJ8ZM6VGgo95AAAAAAAAAAAAAAAAAAAAAAAAAA='),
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
