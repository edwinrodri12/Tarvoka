#!/usr/bin/env python3
"""Validate pinned OST43 native/loudness evidence; no trust in summary alone."""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
import zipfile

SUITES = {
    'test_ost43': 'PASS OST43:',
    'test_sfx_master_bus_order': 'Master bus order: legacy=false checks=50 failures=0',
    'test_campaign_prologue': 'PASS MERIDIAN PROLOGUE:',
    'test_ost43_masters': 'PASS OST43 MASTERS:',
    'test_ost43_playback_catalog': 'PASS OST43 PLAYBACK:',
    'test_ost43_native_mix': 'PASS OST43 PCM:',
    'test_ost43_lifecycle': 'PASS OST43 LIFECYCLE:',
    'test_ost43_mix_stress': 'PASS OST43 STRESS:',
    'test_sfx_ost43_joint_reentry': 'Joint OST/SFX reentry: checks=25 failures=0',
    'test_sfx_m08_native_hit_wreck': 'M08 native hit/wreck: checks=24 failures=0',
    'test_sfx_native_wrecks': 'SFX native wrecks: failures=0',
    'test_a03_loitering_art_v1': 'PASS A03 NATIVE ART:',
}
NEGATIVE = re.compile(r'SCRIPT ERROR:|ERROR:|Parse Error:|Assertion failed|ObjectDB instances leaked|resources still in use at exit')


def need(ok, label):
    if not ok:
        raise ValueError(label)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def index(rows):
    result = {row['id']: row for row in rows}
    need(len(rows) == len(result) == 43, 'Expected 43 unique track IDs')
    return result


def read_zip(path, expected):
    need(re.fullmatch(r'[0-9a-f]{64}', expected) is not None, 'Invalid archive pin')
    need(path.stat().st_size <= 32 * 1024 * 1024, 'Oversized evidence archive')
    need(digest(path.read_bytes()) == expected, 'Archive digest mismatch')
    z = zipfile.ZipFile(path)
    names = z.namelist()
    if len(names) != len(set(names)) or len(names) > 200 or sum(i.file_size for i in z.infolist()) > 64 * 1024 * 1024:
        z.close()
        raise ValueError('Unexpected evidence archive inventory')
    return z


def payload(log, prefix):
    rows = [line[len(prefix):] for line in log.splitlines() if line.startswith(prefix)]
    need(len(rows) == 1, 'Missing or duplicate '+prefix)
    return json.loads(rows[0])


def pcm(row, silent=False, rms=True):
    need(type(row['frames']) is int and row['frames'] >= 2048, 'Insufficient PCM frames')
    peak = float(row['peak'])
    need(math.isfinite(peak) and 0 <= peak < 1, 'Invalid PCM peak')
    need(peak == 0 if silent else peak > 0.00001, 'PCM audibility mismatch')
    if rms:
        level = float(row['rms'])
        need(math.isfinite(level) and 0 <= level <= peak+1e-9, 'Invalid PCM RMS')
        need(level == 0 if silent else level > 0.00001, 'PCM RMS mismatch')


def verify(repo, native, loudness, source, native_sha, loudness_sha, *, suites=None, native_root="ost43-composed/"):
    suites = SUITES if suites is None else suites
    need(re.fullmatch(r'[0-9a-f]{40}', source) is not None, 'Invalid source commit')
    manifest = index(json.loads((repo/'assets/audio/music/soundtrack_manifest.json').read_text())['tracks'])
    hashes = {}
    for line in (repo/'docs/OST43_MASTERS.sha256').read_text().splitlines():
        if not line:
            continue
        match = re.fullmatch(r'([0-9a-f]{64})  assets/audio/music/([a-z0-9_]+)\.ogg', line)
        need(match is not None and match[2] not in hashes, 'Invalid checksum inventory')
        hashes[match[2]] = match[1]
    need(hashes == {k:v['sha256'] for k,v in manifest.items()}, 'Canonical manifest/checksum mismatch')
    with read_zip(native, native_sha) as n, read_zip(loudness, loudness_sha) as l:
        root = native_root
        need(n.read(root+'source_commit.txt').decode().strip() == source == l.read('source_commit.txt').decode().strip(), 'Evidence source mismatch')
        summary = n.read(root+'suite-results.tsv').decode().splitlines()
        need(len(summary)==len(suites) and set(summary)=={s+'\t0\tPASS' for s in suites}, 'Suite receipt mismatch')
        logs = {s:n.read(root+s+'.log').decode() for s in suites}
        need(not NEGATIVE.search(n.read(root+'import.log').decode()), 'Import diagnostics')
        for s, marker in suites.items():
            need(not NEGATIVE.search(logs[s]) and sum(line.startswith(marker) for line in logs[s].splitlines())==1, 'Native suite log mismatch: '+s)
        masters = json.loads(n.read(root+'master-receipt.json'))
        volume = json.loads(l.read('receipt.json'))
        actual, levels = index(masters['tracks']), index(volume['tracks'])
        playback = index(payload(logs['test_ost43_playback_catalog'], 'CATALOG PCM RECEIPT: '))
        need(set(manifest)==set(actual)==set(levels)==set(playback), 'Track inventory mismatch')
        for name, t in manifest.items():
            a, v, p = actual[name], levels[name], playback[name]
            need(a['sha256']==v['sha256']==hashes[name] and a['bytes']==t['bytes'], 'Track identity mismatch: '+name)
            need(a['channels']==2 and a['rate']==44100 and abs(a['seconds']-t['seconds'])<0.08, 'Track format mismatch: '+name)
            need(abs(v['gain_db']-(t['gain_db']-8))<0.001 and abs(v['lufs']+26)<=0.4 and -100<v['true_peak_dbtp']<=-9, 'Track gain/loudness mismatch: '+name)
            need(type(p['loop']) is bool and p['loop']==t['loop'] and abs(p['duration']-t['seconds'])<0.12, 'Playback route mismatch: '+name)
            need(p['finished_delta']==(0 if t['loop'] else 1) and (0<=p['end_position']<2 if t['loop'] else p['end_position']==0), 'Natural loop/end mismatch: '+name)
            pcm(p['pcm'])
        need(masters['count']==volume['count']==43 and masters['bytes']==sum(t['bytes'] for t in actual.values()), 'Master summary mismatch')
        need(abs(masters['duration']-sum(t['seconds'] for t in actual.values()))<0.001, 'Master duration mismatch')
        deviation=round(max(abs(v['lufs']+26) for v in levels.values()),3)
        peak=max(v['true_peak_dbtp'] for v in levels.values())
        need(volume['target_lufs']==-26 and volume['tolerance_lufs']==0.4 and volume['max_deviation_lufs']==deviation and volume['max_true_peak_dbtp']==peak, 'Loudness summary mismatch')
        mix=payload(logs['test_ost43_native_mix'],'PCM RECEIPT: ')
        muted={'both_muted','master_muted','music_muted'}
        need(set(mix)==muted|{'music_crossfade_and_native_effect','music_only','native_effect_only'}, 'Mix receipt inventory')
        for k,v in mix.items():
            pcm(v,k in muted)
        lifecycle=payload(logs['test_ost43_lifecycle'],'LIFECYCLE RECEIPT: ')
        need([c['cycle'] for c in lifecycle['cycles']]==[1,2,3], 'Lifecycle cycle inventory')
        for c in lifecycle['cycles']:
            pcm(c['silence'],True,False)
            pcm(c['resume'],False,False)
        for key in ('intro_silent','master_silent'):
            pcm(lifecycle[key],True,False)
        art=json.loads(n.read('a03-v1/receipt.json'))
        need(art['source_commit']==source and art['failures']==0 and art['variants']==27 and art['artistic_approval'] is False, 'A03 source/status mismatch')
        need(len(art['frames'])==28 and {p for p in n.namelist() if p.startswith('a03-v1/') and p.endswith('.png')}=={'a03-v1/'+k+'.png' for k in art['frames']}, 'A03 frame inventory mismatch')
        for key, row in art['frames'].items():
            data=n.read('a03-v1/'+key+'.png')
            need(data[:8]==b'\x89PNG\r\n\x1a\n' and digest(data)==row['png_sha256'], 'A03 frame hash mismatch: '+key)
            need(int.from_bytes(data[16:20],'big')==row['width'] and int.from_bytes(data[20:24],'big')==row['height'], 'A03 frame dimensions mismatch: '+key)
        return {'source_commit':source,'native_archive_sha256':native_sha,'loudness_archive_sha256':loudness_sha,'native_suites':len(suites),'original_tracks':43,'loops':sum(t['loop'] for t in manifest.values()),'duration_seconds':masters['duration'],'max_deviation_lufs':deviation,'max_true_peak_dbtp':peak,'combined_pcm_peak':mix['music_crossfade_and_native_effect']['peak'],'lifecycle_cycles':3,'a03_verified_frames':28,'scope':'Native decoded signal and evidence consistency; not Android ARM64 or artistic approval'}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo',type=Path); p.add_argument('native',type=Path); p.add_argument('loudness',type=Path)
    p.add_argument('--source',required=True); p.add_argument('--native-sha',required=True); p.add_argument('--loudness-sha',required=True); p.add_argument('--receipt',type=Path,required=True)
    a=p.parse_args()
    result=verify(a.repo,a.native,a.loudness,a.source,a.native_sha,a.loudness_sha)
    a.receipt.parent.mkdir(parents=True,exist_ok=True)
    a.receipt.write_text(json.dumps(result,indent=2)+'\n')
    print('PASS OST43 native evidence: 12 suites, 43 originals, 28 A03 frames')


if __name__=='__main__':
    main()
