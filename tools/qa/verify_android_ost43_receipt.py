#!/usr/bin/env python3
"""Fail closed on actual Android audio lifecycle receipts; local simulation never qualifies."""
import argparse
import json
import math
from pathlib import Path


def require(value, message):
    if not value:
        raise ValueError(message)


def pcm(row, silent):
    require(isinstance(row, dict) and type(row.get('frames')) is int and row['frames'] >= 2048, 'Insufficient captured PCM')
    peak, rms = row.get('peak'), row.get('rms')
    require(type(peak) in (float, int) and type(rms) in (float, int), 'Invalid PCM types')
    require(math.isfinite(peak) and math.isfinite(rms) and 0 <= rms <= peak < 1.0, 'Invalid or clipped PCM')
    require(peak < 0.0001 if silent else rms > 0.00001, 'Unexpected PCM silence/audibility')


def verify(receipt, mode, events):
    require(receipt.get('status') == 'PASS' and receipt.get('failures') == [], 'Runner did not pass')
    require(receipt.get('runtime_os') == 'Android' and receipt.get('android_feature') is True, 'Not Android runtime')
    require(receipt.get('notification_source') == 'android_os' and receipt.get('physical_phone') is False, 'Not emulator OS lifecycle evidence')
    require(mode in ('originals', 'fixtures') and receipt.get('asset_mode') == mode, 'Asset provenance mismatch')
    phases = ['battle', 'intro', 'manual_pause']
    rows = receipt.get('results', [])
    require(isinstance(rows, list) and [r.get('phase') for r in rows] == phases, 'Missing or reordered lifecycle phases')
    expected = [f'OST43_ANDROID_{event} {phase}' for phase in phases for event in ('READY', 'PAUSE', 'RESUMED')]
    require(events == expected, 'Missing, duplicated or reordered OS events')
    for row in rows:
        delta = row.get('position_difference')
        require(type(delta) in (int, float) and math.isfinite(delta) and 0 <= delta < 1.2, 'Playback position drift')
        for key in ('before', 'after'):
            pcm(row.get(key), row['phase'] == 'manual_pause')
    pcm(receipt.get('master_silent'), True)
    return True


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('receipt', type=Path)
    p.add_argument('events', type=Path)
    p.add_argument('--mode', required=True, choices=('originals', 'fixtures'))
    a = p.parse_args()
    try:
        verify(json.loads(a.receipt.read_text()), a.mode, a.events.read_text().splitlines())
    except (ValueError, OSError, TypeError, AttributeError) as exc:
        p.exit(1, 'FAIL OST43 Android receipt: ' + str(exc) + '\n')
    print('PASS OST43 Android OS lifecycle: three phases, PCM and mode=' + a.mode + '; not physical-device validation')


if __name__ == '__main__':
    main()
