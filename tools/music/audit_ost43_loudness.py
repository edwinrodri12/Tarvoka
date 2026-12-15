#!/usr/bin/env python3
"""Measure exact master playback gain without re-encoding any audio."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import math
import os
from pathlib import Path
import re
import subprocess
import sys
from verify_ost43 import verify

TARGET = -26.0  # -18 LUFS normalization plus the fixed -8 dB player headroom
TOLERANCE = 0.4
PEAK_CEILING = -9.0  # individual music stream, before user volume; not SFX mix


def parse_summary(log):
    text = log[log.rfind('Summary:'):]
    loud = re.search(r'\bI:\s*([-+\d.]+) LUFS', text)
    peak = re.search(r'Peak:\s*([-+\d.]+) dBFS', text)
    if not loud or not peak:
        raise ValueError('Missing ebur128 summary/true peak')
    return float(loud.group(1)), float(peak.group(1))


def audit(repo, jobs=4):
    verify(repo)  # refuse missing, altered or placeholder masters
    folder = repo/'assets/audio/music'
    tracks = json.loads((folder/'soundtrack_manifest.json').read_text(encoding='utf-8'))['tracks']
    def measure(track):
        gain = float(track['gain_db']) - 8.0
        proc = subprocess.run(['ffmpeg','-hide_banner','-nostats','-i',str(folder/(track['id']+'.ogg')),
                               '-af',f'volume={gain}dB,ebur128=peak=true:framelog=verbose','-f','null','-'],
                              capture_output=True,text=True,check=True,env={**os.environ,'LC_ALL':'C'})
        lufs, peak = parse_summary(proc.stderr)
        if not math.isfinite(lufs) or not math.isfinite(peak) or abs(lufs-TARGET)>TOLERANCE or peak>PEAK_CEILING:
            raise ValueError(f"Playback loudness/peak out of range: {track['id']} {lufs} LUFS {peak} dBTP")
        return {'id':track['id'],'sha256':track['sha256'],'gain_db':gain,'lufs':lufs,'true_peak_dbtp':peak}
    with ThreadPoolExecutor(max_workers=max(1,min(jobs,8))) as executor:
        rows=list(executor.map(measure,tracks))
    return {'count':len(rows),'target_lufs':TARGET,'tolerance_lufs':TOLERANCE,
            'max_deviation_lufs':round(max(abs(row['lufs']-TARGET) for row in rows),3),
            'max_true_peak_dbtp':max(row['true_peak_dbtp'] for row in rows),
            'scope':'Exact music stream playback gain, before user controls and SFX; not artistic or Android audio output validation',
            'tracks':rows}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo',nargs='?',type=Path,default=Path('.'))
    p.add_argument('--receipt',type=Path,required=True)
    p.add_argument('--jobs',type=int,default=4)
    a=p.parse_args()
    try:
        result=audit(a.repo.resolve(),a.jobs)
    except (OSError,ValueError,KeyError,subprocess.CalledProcessError) as e:
        print('FAIL OST43 loudness:',e,file=sys.stderr)
        return 1
    a.receipt.parent.mkdir(parents=True,exist_ok=True)
    a.receipt.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print(f"PASS OST43 loudness: {result['count']} original tracks; max deviation {result['max_deviation_lufs']} LU; peak {result['max_true_peak_dbtp']} dBTP")
    return 0


if __name__=='__main__':
    sys.exit(main())
