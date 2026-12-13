#!/usr/bin/env python3
"""Audit original Godot Movie Maker MP4/log pairs without altering media.
Requires ffmpeg and ffprobe. First onset is measured, individual marker
windows are audibility checks (not proof of isolated cue identity).
"""
import argparse
import array
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zipfile
from sfx_movie_contract import CONTRACTS, validate

THRESHOLD = 10 ** (-55 / 20)
ONSET_TOLERANCE = 0.12  # 3.6 frames at 30fps, includes encoding/envelope
MAX_DURATION_DELTA = 0.15


def command(*args):
    return subprocess.check_output(args, stderr=subprocess.PIPE, timeout=90)


def db(value):
    return round(20 * math.log10(max(value, 1e-12)), 2)


def audit(movie, log):
    meta = json.loads(command('ffprobe', '-v', 'error', '-show_streams', '-of', 'json', str(movie)))
    video, = [s for s in meta['streams'] if s['codec_type'] == 'video']
    audio, = [s for s in meta['streams'] if s['codec_type'] == 'audio']
    rate, channels = int(audio['sample_rate']), int(audio['channels'])
    vd, ad = float(video['duration']), float(audio['duration'])
    fps_a, fps_b = map(int, video['avg_frame_rate'].split('/'))
    fps = fps_a / fps_b
    if not 0 < vd <= 20 or not 0 < ad <= 20 or not 1 <= channels <= 2 or not 8000 <= rate <= 96000:
        raise ValueError('unexpected media dimensions or duration')
    samples = array.array('f')
    samples.frombytes(command('ffmpeg', '-v', 'error', '-i', str(movie), '-map', '0:a:0', '-f', 'f32le', '-'))
    if sys.byteorder != 'little':
        samples.byteswap()
    if not samples or len(samples) % channels or not all(map(math.isfinite, samples)):
        raise ValueError('invalid decoded PCM')
    levels = [max(abs(v) for v in samples[i:i+channels]) for i in range(0, len(samples), channels)]
    active = [i for i, value in enumerate(levels) if value > THRESHOLD]
    log_bytes = log.read_bytes()
    text = log_bytes.decode('utf-8')
    completion = re.findall(r'^PASS native SFX capture:.*$', text, re.M)
    markers = re.findall(r'^SFX_CAPTURE_EVENTS (\[.*\])$', text, re.M)
    events = json.loads(markers[0]) if len(markers) == 1 else []
    errors = []
    if len(markers) != 1 or not re.search(r'^PASS native SFX capture:', text, re.M) or re.search(r'SCRIPT ERROR:|ERROR:', text):
        errors.append('missing unique marker record/PASS or native errors')
    # APC deliberately uses the legacy native audio player, not bank markers.
    if not events and movie.stem != 'apc_attack':
        errors.append('no bank events')
    if abs(vd - ad) > MAX_DURATION_DELTA or abs(fps - 30) > 0.01:
        errors.append('audio/video duration mismatch or incorrect fps')
    if not active:
        errors.append('silent track')
    clips = sum(v >= 1.0 for v in levels)
    if clips:
        errors.append('decoded samples at or above full scale')
    onset = active[0] / rate if active else None
    end = active[-1] / rate if active else None
    checked = []
    prior = -1
    for event in events:
        frame = event['frame']
        if not isinstance(frame, int) or isinstance(frame, bool) or not prior <= frame < vd * fps or frame < 0 or not isinstance(event['cue'], str):
            raise ValueError('invalid marker frame/cue/order')
        prior = frame
        time = frame / fps
        low = max(0, int((time - ONSET_TOLERANCE) * rate))
        high = min(len(levels), int((time + ONSET_TOLERANCE) * rate) + 1)
        audible = any(v > THRESHOLD for v in levels[low:high])
        if not audible:
            errors.append(f'no audible energy near {event["cue"]} frame {frame}')
        checked.append({'cue': event['cue'], 'frame': frame, 'window_audible': audible})
    first_offset = onset - events[0]['frame'] / fps if active and events else None
    if first_offset is not None and abs(first_offset) > ONSET_TOLERANCE:
        errors.append('first onset outside timing tolerance')
    peak = db(max(levels))
    rms = db(math.sqrt(sum(v*v for v in samples) / len(samples)))
    return {'name': movie.stem, 'sha256': hashlib.sha256(movie.read_bytes()).hexdigest(),
            'duration_video_s': round(vd, 4), 'duration_audio_s': round(ad, 4),
            'fps': fps, 'resolution': [video['width'], video['height']],
            'peak_dbfs': peak, 'rms_dbfs': rms, 'clipped_frames': clips,
            'first_audible_s': None if onset is None else round(onset, 4),
            'last_audible_s': None if end is None else round(end, 4),
            'first_marker_offset_ms': None if first_offset is None else round(first_offset*1000, 1),
            'log_sha256': hashlib.sha256(log_bytes).hexdigest(),
            'native_pass_lines': completion, 'markers': checked, 'errors': errors}


def audit_zip(path):
    with zipfile.ZipFile(path) as z, tempfile.TemporaryDirectory() as temp:
        if z.testzip() is not None:
            raise ValueError('ZIP CRC failed')
        entries = z.namelist()
        if len(entries) != len(set(entries)):
            raise ValueError('duplicate ZIP names')
        movies = sorted(n for n in entries if n.endswith('.mp4'))
        if not movies:
            raise ValueError('no MP4 in ZIP')
        rows = []
        for i, name in enumerate(movies):
            log = name[:-4] + '.log'
            if log not in entries:
                raise ValueError('missing paired native log: ' + name)
            # Never extract arbitrary archive paths.
            folder = Path(temp) / str(i)
            folder.mkdir()
            movie_path = folder / Path(name).name
            log_path = folder / Path(log).name
            for entry, dest in [(name, movie_path), (log, log_path)]:
                if z.getinfo(entry).file_size > 30 * 1024 * 1024:
                    raise ValueError('oversized archive entry')
                dest.write_bytes(z.read(entry))
            rows.append(audit(movie_path, log_path))
        return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('inputs', nargs='+', type=Path, help='artifact ZIP or directory with paired MP4/log files')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--contract', choices=tuple(CONTRACTS), help='require exact native clip identities and cue order')
    args = parser.parse_args()
    rows = []
    for path in args.inputs:
        if path.is_dir():
            rows.extend(audit(movie, movie.with_suffix('.log')) for movie in sorted(path.glob('*.mp4')))
        else:
            rows.extend(audit_zip(path))
    if not rows or len({row['name'] for row in rows}) != len(rows):
        raise ValueError('empty audit or duplicate clip names')
    inventory_errors = validate(rows, args.contract) if args.contract else []
    report = {'schema': 2, 'threshold_dbfs': -55, 'onset_tolerance_ms': 120,
              'contract': args.contract, 'inventory_errors': inventory_errors,
              'clip_count': len(rows), 'failed': sum(bool(r['errors']) for r in rows) + len(inventory_errors),
              'note': 'First onset is measured; overlapping marker windows cannot isolate cue identity. APC has no bank markers by design.',
              'clips': rows}
    args.output.write_text(json.dumps(report, indent=2)+'\n', encoding='utf-8')
    for r in rows:
        print(r['name'], r['peak_dbfs'], r['first_marker_offset_ms'], r['errors'])
    for error in inventory_errors:
        print(error)
    print(f"SFX movie audit: {len(rows)} clips; failures={report['failed']}")
    return bool(report['failed'])


if __name__ == '__main__':
    sys.exit(main())
