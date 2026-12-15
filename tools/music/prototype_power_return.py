#!/usr/bin/env python3
"""Offline audition of two power return timings; never change a production master."""
import argparse
import csv
import hashlib
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import wave
import zipfile

import numpy as np

RATE = 44100
FRAMES = 10 * RATE
FADE = int(.55 * RATE)
SAVED = 20 * RATE
KIT_SHA256 = '7f5721e9e81cbc39c60eec3fd03c9411d71f6787d4fadf67324c34c268f908d5'
METRICS_SHA256 = 'd90d2f6660762410d879495543dd273e2e7891bbaa1990c26386bbd87393673a'


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def require(ok, label):
    if not ok:
        raise ValueError(label)


def longest_silence(samples):
    block = RATE // 50
    levels = np.sqrt(np.mean(np.square(samples[:len(samples)//block*block].reshape(-1, block, 2)), axis=(1,2), dtype=np.float64))
    run = best = 0
    for value in levels:
        run = run + 1 if value <= 10**(-65/20) else 0
        best = max(best, run)
    return round(best*block/RATE, 3)


def variants(power, base, tail_seconds):
    require(power.ndim == base.ndim == 2 and power.shape[1] == base.shape[1] == 2 and np.isfinite(power).all() and np.isfinite(base).all(), 'Invalid stereo PCM')
    require(len(power) >= 6*RATE and len(base) >= SAVED+FRAMES and 1 <= tail_seconds <= 2.5, 'Invalid source length or tail')
    end = 6*RATE
    early = end - round(tail_seconds*RATE)
    require(early + FADE < end, 'Insufficient fade room')
    part = power[-end:]
    actual = np.zeros((FRAMES,2), dtype=np.float32)
    actual[:end] = part
    actual[end:] = base[SAVED:SAVED+FRAMES-end]
    proposal = np.zeros_like(actual)
    proposal[:early] = part[:early]
    ramp = np.linspace(0,1,FADE,endpoint=False,dtype=np.float32)[:,None]
    proposal[early:early+FADE] = part[early:early+FADE]*(1-ramp)+base[SAVED:SAVED+FADE]*ramp
    proposal[early+FADE:] = base[SAVED+FADE:SAVED+FRAMES-early]
    return actual, proposal, early


def wav(samples):
    require(np.isfinite(samples).all() and np.max(np.abs(samples)) < 1, 'Invalid output PCM')
    out = io.BytesIO()
    with wave.open(out,'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(np.rint(samples*32767).astype('<i2').tobytes())
    return out.getvalue()


def build(kit, measurements, output):
    require(sha(kit.read_bytes()) == KIT_SHA256 and sha(measurements.read_bytes()) == METRICS_SHA256, 'Unverified audition inputs')
    with measurements.open(encoding='utf-8', newline='') as f:
        tails = {r['id']:float(r['trailing_below_floor_s']) for r in csv.DictReader(f,delimiter='\t')}
    require(len(tails) == 43, 'Wrong metrics inventory')
    rows, members = [], {}
    with zipfile.ZipFile(kit) as z, tempfile.TemporaryDirectory() as td:
        tracks = {t['id']:t for t in json.loads(z.read('manifest.json'))['tracks']}
        require(len(tracks)==43 and set(tracks)==set(tails), 'Wrong original inventory')
        pairs = [(x,x.removeprefix('poder_')) for x in tracks if x.startswith('poder_')]+[('superpoder','estandarte_de_acero_v3_battle')]
        require(len(pairs)==9, 'Wrong power inventory')
        def load(name):
            track=tracks[name]
            raw=z.read('music/'+name+'.ogg')
            require(sha(raw)==track['sha256'], 'Master changed: '+name)
            src=Path(td)/(name+'.ogg'); src.write_bytes(raw)
            pcm=subprocess.check_output(['ffmpeg','-nostdin','-v','error','-xerror','-threads','1','-i',str(src),'-map','0:a:0','-f','f32le','-acodec','pcm_f32le','-'])
            src.unlink()
            require(len(pcm)%8==0, 'Truncated decoded signal')
            return np.frombuffer(pcm,dtype='<f4').reshape(-1,2)*10**((track['gain_db']-8)/20)
        for power,base in pairs:
            a,b,early=variants(load(power),load(base),tails[power])
            row=dict(power=power,base=base,power_sha256=tracks[power]['sha256'],base_sha256=tracks[base]['sha256'],saved_position_s=20,actual_tail_s=tails[power],normal_return_s=6,proposed_return_s=early/RATE,fade_s=.55,normal_low_level_gap_s=longest_silence(a),proposed_low_level_gap_s=longest_silence(b),peak_normal=float(np.max(np.abs(a))),peak_proposed=float(np.max(np.abs(b))),clips={})
            for key,samples in [('A_actual',a),('B_propuesta',b)]:
                data=wav(samples); path=f'wav/{power}_{key}.wav'; members[path]=data
                row['clips'][key]=dict(path=path,sha256=sha(data))
            rows.append(row)
    receipt=dict(schema=1,scope='Offline linear-amplitude simulation; not native Godot capture or approval',source_archive_sha256=KIT_SHA256,metrics_sha256=METRICS_SHA256,release_approved=False,rows=rows)
    members['receipt.json']=(json.dumps(receipt,indent=2,allow_nan=False)+'\n').encode()
    members['LEEME.txt']=('TARVOKA - retorno musical de poder, prueba A/B\nA: espera al fin del tema de poder.\nB: fundido lineal de 0,55 s al empezar la cola medida.\nAmbas recuperan el segundo 20 del mismo tema base; no se normalizan.\nLa entrada de A ocurre al segundo 6. Simulacion PCM, no grabacion del motor.\n').encode()
    members['TARVOKA_poderes_AB.m3u8']=('#EXTM3U\n'+'\n'.join(row['clips'][key]['path'] for row in rows for key in ('A_actual','B_propuesta'))+'\n').encode()
    output.parent.mkdir(parents=True,exist_ok=True)
    if output.exists() or output.is_symlink():
        raise FileExistsError(output)
    fd,tmp=tempfile.mkstemp(prefix='.power-ab-',suffix='.zip',dir=output.parent); os.close(fd); stage=Path(tmp)
    try:
        with zipfile.ZipFile(stage,'w') as z:
            for name,data in members.items():
                info=zipfile.ZipInfo(name,(1980,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,data)
        with zipfile.ZipFile(stage) as z:
            require(len(z.namelist())==21 and z.testzip() is None and all(sha(z.read(name))==sha(data) for name,data in members.items()), 'Invalid audition archive')
        os.link(stage,output)
    finally:
        stage.unlink(missing_ok=True)
    return receipt


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('kit',type=Path); p.add_argument('measurements',type=Path); p.add_argument('output',type=Path)
    a=p.parse_args(); r=build(a.kit,a.measurements,a.output)
    print('PASS: 9 power return pairs, 18 actual-master simulation clips; no approval')
