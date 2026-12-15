#!/usr/bin/env python3
"""Measure exact decoded music signals; flag seams for listening, never rewrite masters."""
import argparse
import json
import math
from pathlib import Path
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

import numpy as np

RATE = 44100
EDGE = RATE // 10
BLOCK = RATE // 50
SILENCE_DBFS = -65.0
SEAM_LEVEL_DBFS = -50.0
SEAM_RATIO = 4.0


def dbfs(value):
    return round(20.0 * math.log10(max(float(value), 1e-12)), 3)


def measure(samples, gain_db, loop):
    if samples.ndim != 2 or samples.shape[1] != 2 or len(samples) < RATE or not np.isfinite(samples).all():
        raise ValueError('Invalid decoded stereo signal')
    gain = 10.0 ** (gain_db / 20.0)
    peak = float(np.max(np.abs(samples)))
    if peak >= 1.0:
        raise ValueError('Decoded master reaches digital full scale')
    first, last = samples[:EDGE], samples[-EDGE:]
    # Compare the actual wrap jump to ordinary nearby intersample differences.
    jump = float(np.max(np.abs(samples[0] - samples[-1])))
    local = np.concatenate((np.abs(np.diff(first, axis=0)), np.abs(np.diff(last, axis=0))))
    typical = float(np.percentile(local, 95))
    ratio = jump / max(typical, 1e-9)
    blocks = samples[:len(samples) // BLOCK * BLOCK].reshape(-1, BLOCK, 2)
    rms = np.sqrt(np.mean(np.square(blocks), axis=(1, 2), dtype=np.float64)) * gain
    audible = np.flatnonzero(rms > 10.0 ** (SILENCE_DBFS / 20.0))
    if not len(audible):
        raise ValueError('Entire decoded track below inspection floor')
    flags = []
    if loop and dbfs(jump * gain) > SEAM_LEVEL_DBFS and ratio > SEAM_RATIO:
        flags.append('loop_boundary_listening')
    return {
        'frames': len(samples), 'duration_seconds': round(len(samples) / RATE, 6),
        'raw_peak_dbfs': dbfs(peak), 'playback_peak_dbfs': dbfs(peak * gain),
        'playback_rms_dbfs': dbfs(np.sqrt(np.mean(np.square(samples), dtype=np.float64)) * gain),
        'max_dc_dbfs': dbfs(np.max(np.abs(np.mean(samples, axis=0, dtype=np.float64))) * gain),
        'boundary_jump_dbfs': dbfs(jump * gain), 'boundary_to_local_p95_ratio': round(ratio, 5),
        'leading_below_floor_seconds': round(int(audible[0]) * BLOCK / RATE, 3),
        'trailing_below_floor_seconds': round((len(rms) - 1 - int(audible[-1])) * BLOCK / RATE, 3),
        'listening_flags': flags,
    }


def audit(repo, jobs):
    with tempfile.TemporaryDirectory() as work:
        receipt = Path(work) / 'verified.json'
        subprocess.run([sys.executable, str(repo / 'tools/music/verify_ost43.py'), str(repo), '--receipt', str(receipt)], check=True)
        identities = {t['id']: t for t in json.loads(receipt.read_text())['tracks']}
    manifest = json.loads((repo / 'assets/audio/music/soundtrack_manifest.json').read_text())
    def decode(track):
        name = track['id']
        raw = subprocess.check_output(['ffmpeg', '-nostdin', '-v', 'error', '-xerror', '-i', str(repo / 'assets/audio/music' / (name + '.ogg')), '-map', '0:a:0', '-f', 'f32le', '-acodec', 'pcm_f32le', '-'])
        if len(raw) % 8:
            raise ValueError('Truncated stereo frame: ' + name)
        stats = measure(np.frombuffer(raw, dtype='<f4').reshape(-1, 2), float(track['gain_db']) - 8.0, bool(track['loop']))
        if abs(stats['duration_seconds'] - identities[name]['seconds']) > 0.08:
            raise ValueError('Decoded duration mismatch: ' + name)
        return {'id': name, 'sha256': identities[name]['sha256'], 'loop': bool(track['loop']), **stats}
    with ThreadPoolExecutor(max_workers=max(1, min(jobs, 4))) as pool:
        tracks = list(pool.map(decode, manifest['tracks']))
    return {'schema': 1, 'scope': 'Decoded PCM inspection only; listening flags are heuristic, not perceptual approval',
            'rate': RATE, 'silence_floor_dbfs': SILENCE_DBFS, 'seam_level_dbfs': SEAM_LEVEL_DBFS,
            'seam_ratio_threshold': SEAM_RATIO, 'count': len(tracks), 'loop_count': sum(t['loop'] for t in tracks),
            'tracks': tracks, 'flagged_loops': [t['id'] for t in tracks if t['listening_flags']]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('repo', type=Path)
    parser.add_argument('--receipt', type=Path, required=True)
    parser.add_argument('--jobs', type=int, default=2)
    args = parser.parse_args()
    result = audit(args.repo.resolve(), args.jobs)
    args.receipt.parent.mkdir(parents=True, exist_ok=True)
    args.receipt.write_text(json.dumps(result, indent=2) + '\n')
    print(f"PASS decoded signal: {result['count']} originals, {result['loop_count']} loops; listening flags: {result['flagged_loops']}")


if __name__ == '__main__':
    main()
