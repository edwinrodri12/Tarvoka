#!/usr/bin/env python3
"""Recognize the certified Home, Settings and Command headers at the fixed QA viewport.

Masks are downsampled text-color silhouettes from run 49048222073, offline
artifact 16648442957, cycle-01/resume.png and cycle-01/settings.png.
Command markers: run 49059251980, artifact 16652728937, android/command.png.
This is a visual regression gate, not OCR, gameplay or device certification.
An intentional branding/layout change requires reviewed replacement masks.
Audio V1 is an explicit opt-in profile, not automatic fallback. Its reviewed
reference is run 49137552667, normal artifact 16687374194, cycle-01/settings.png
(checkout 6b63ac26661f824fc50d2997b85350bcdeb5dc99). The five-tab layout retains
the legacy title and translated PANTALLA silhouette; four additional masks
require all remaining tabs. The offline artifact 16687688941 is a holdout.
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
# Same original PANTALLA mask, shifted 57 physical pixels for five equal tabs.
_title, _screen = TEMPLATES['settings']
TEMPLATES['settings_audio_v1'] = (
    _title,
    ('screen_tab', (172, 128, 297, 153), *_screen[2:]),
    ('performance_tab', (592, 128, 786, 153), 'white', (48, 6), 'CYWARo5AHfX+/t7wHf0+/tWQFT1//PWwF+XdfrTgAAAAAAAA'),
    ('controls_tab', (1060, 128, 1223, 153), 'white', (41, 6), 'CIDIQMgf7f/0/Ayft852BmrapTGB3W1u/4AAAAAAAA=='),
    ('information_tab', (1484, 128, 1694, 153), 'white', (52, 6), 'AARMgBCAAHv+7bddsAf/Lv9HfwB/ku/8V/AHuer89dsAAAAAAAAA'),
    ('audio_tab', (1998, 128, 2090, 153), 'white', (23, 6), 'EBggJfrw69dh167G+9cAAAAA'),
)
SETTINGS_LAYOUTS = {'legacy': 'settings', 'audio-v1': 'settings_audio_v1'}


def layout_target(target, settings_layout='legacy'):
    if settings_layout not in SETTINGS_LAYOUTS:
        raise ValueError(f'Unknown Settings layout: {settings_layout}')
    return SETTINGS_LAYOUTS[settings_layout] if target == 'settings' else target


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


def audit(directory, settings_layout='legacy'):
    if settings_layout not in SETTINGS_LAYOUTS:
        raise ValueError(f'Unknown Settings layout: {settings_layout}')
    settings_target = SETTINGS_LAYOUTS[settings_layout]
    directory = Path(directory)
    frames = [('launch.png', 'home'), ('relaunch.png', 'home')]
    for cycle in range(1, 4):
        frames.extend((f'cycle-{cycle:02d}/{stage}.png', target)
                      for stage, target in (('resume', 'home'), ('settings', settings_target), ('return', 'home')))
    return {'status': 'PASS', 'viewport': list(VIEWPORT), 'minimum_dice': MIN_DICE,
            'settings_layout': settings_layout,
            'frames': {name: {'target': target, 'scores': check(directory / name, target)}
                       for name, target in frames}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--settings-layout', choices=SETTINGS_LAYOUTS, default='legacy',
                        help='Explicit expected Settings layout; never auto-detect')
    args = parser.parse_args()
    try:
        print(json.dumps(audit(args.directory, args.settings_layout), indent=2))
    except (OSError, ValueError) as error:
        parser.exit(1, f'Menu identity failed: {error}\n')


if __name__ == '__main__':
    main()
