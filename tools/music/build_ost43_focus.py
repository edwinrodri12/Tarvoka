#!/usr/bin/env python3
"""Verified PCM seam/entry/tail review excerpts; never change or approve OST43."""
import argparse
import csv
import hashlib
import io
import json
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import wave
import zipfile

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'qa'))
from audit_ost43_signal import measure, RATE
from verify_ost43 import verify
from audit_ost43_artistic_review import documented, APPROVED_IDS

FOCUS = {
    'principal': 'identidad central, entrada al menu y continuidad',
    'faccion': 'motivo propio, instrumentacion y diferencia frente a las otras facciones',
    'terrestre': 'pulso tactico, espacio para blindados y armas',
    'naval': 'identidad maritima, espacio para motores y ambiente',
    'aereo': 'tension y claridad frente a motores y combate',
    'campana': 'coherencia narrativa, fatiga y continuidad',
    'critica': 'urgencia sin ocultar informacion sonora del combate',
    'menu': 'navegacion prolongada sin fatiga',
    'resultado': 'resolucion emocional, entrada y final',
    'creditos': 'cierre narrativo y cola final',
    'especial': 'contexto de presentacion y ritmo',
    'poder': 'ataque del motivo, identidad y retorno a la pista base',
    'extra': 'transicion y adecuacion al contexto',
}


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def excerpts(samples, loop, gain_db):
    if samples.ndim != 2 or samples.shape[1] != 2 or not np.isfinite(samples).all():
        raise ValueError('Invalid stereo PCM')
    if type(loop) is not bool or not math.isfinite(gain_db) or gain_db > 0:
        raise ValueError('Invalid excerpt gain/loop')
    gain = 10.0 ** (gain_db / 20.0)
    if loop:
        side = 3 * RATE
        if len(samples) < side * 2:
            raise ValueError('Loop too short for exact two-sided excerpt')
        return {'seam': (np.concatenate((samples[-side:], samples[:side])) * gain, side)}
    side = min(6 * RATE, len(samples) // 2)
    if side <= 0:
        raise ValueError('Empty one-shot')
    return {'entry': (samples[:side] * gain, None), 'tail': (samples[-side:] * gain, None)}


def wav_bytes(samples):
    if not np.isfinite(samples).all() or np.max(np.abs(samples)) >= 1.0:
        raise ValueError('Invalid playback PCM')
    data = np.rint(samples * 32767).astype('<i2').tobytes()
    out = io.BytesIO()
    with wave.open(out, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(RATE)
        w.writeframes(data)
    return out.getvalue()


def focus(track, stats):
    category = track['category']
    if category not in FOCUS:
        raise ValueError('Unknown review category')
    flags = list(stats['listening_flags'])
    if track['loop'] and stats['trailing_below_floor_seconds'] >= .25:
        flags.append('listen_to_low_level_loop_tail')
    if track['loop'] and stats['leading_below_floor_seconds'] >= .25:
        flags.append('listen_to_low_level_loop_entry')
    if not track['loop'] and stats['trailing_below_floor_seconds'] >= 1.0:
        flags.append('check_intentional_ending_and_return_timing')
    return dict(artistic_status='documented_approval' if track['id'] in APPROVED_IDS else 'pending_documented_approval',
                listening_focus=FOCUS[category], technical_review_flags=flags,
                review_verdict=None, release_approved=False)


def build(repo, output):
    repo = repo.resolve()
    receipt = verify(repo)
    manifest = json.loads((repo/'assets/audio/music/soundtrack_manifest.json').read_text())
    tracks = manifest['tracks']
    verified = {t['id']: t for t in receipt['tracks']}
    documented(repo, {t['id']: t for t in tracks})
    if len(verified) != 43 or set(verified) != {t['id'] for t in tracks}:
        raise ValueError('Incorrect original catalog')
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists() or output.is_symlink():
        raise FileExistsError(output)
    fd, name = tempfile.mkstemp(prefix='.ost43-focus-', suffix='.zip', dir=output.parent)
    os.close(fd)
    stage = Path(name)
    rows, expected = [], {}
    def put(z, path, data):
        if path in expected:
            raise ValueError('Duplicate archive member')
        item = zipfile.ZipInfo(path, date_time=(1980,1,1,0,0,0))
        item.compress_type = zipfile.ZIP_DEFLATED
        z.writestr(item, data)
        expected[path] = sha(data)
    try:
        with zipfile.ZipFile(stage,'w') as z:
            for track in tracks:
                ident = track['id']
                src = repo/'assets/audio/music'/(ident+'.ogg')
                if sha(src.read_bytes()) != verified[ident]['sha256']:
                    raise ValueError('Master changed: '+ident)
                raw = subprocess.check_output(['ffmpeg','-nostdin','-v','error','-xerror','-i',str(src),'-map','0:a:0','-f','f32le','-acodec','pcm_f32le','-'])
                if len(raw) % 8:
                    raise ValueError('Truncated stereo PCM')
                samples = np.frombuffer(raw,dtype='<f4').reshape(-1,2)
                # Exact runtime gain, including eight dB shared headroom.
                gain = float(track['gain_db']) - 8.0
                stats = measure(samples,gain,track['loop'])
                if abs(stats['duration_seconds']-verified[ident]['seconds']) > .08:
                    raise ValueError('Decoded duration mismatch: '+ident)
                if sha(src.read_bytes()) != verified[ident]['sha256']:
                    raise ValueError('Master changed during decode: '+ident)
                clips=[]
                for kind,(segment,join) in excerpts(samples,track['loop'],gain).items():
                    path='wav/'+ident+'_'+kind+'.wav'
                    data=wav_bytes(segment)
                    put(z,path,data)
                    clips.append(dict(kind=kind,path=path,frames=len(segment),join_frame=join,sha256=sha(data),gain_db=gain))
                rows.append(dict(id=ident,title=track['title'],category=track['category'],context=track['context'],sha256=track['sha256'],loop=track['loop'],clips=clips,**stats,**focus(track,stats)))
            report=dict(schema=1,scope='Exact decoded PCM and listening preparation only; no listening verdict or release approval',tracks=rows,track_count=len(rows),loop_count=sum(r['loop'] for r in rows),clip_count=sum(len(r['clips']) for r in rows),release_approved=False)
            put(z,'receipt.json',(json.dumps(report,ensure_ascii=False,indent=2,allow_nan=False)+'\n').encode())
            table=io.StringIO(newline='')
            writer=csv.writer(table,delimiter='\t',lineterminator='\n')
            writer.writerow(['id','sha256','category','context','artistic_status','listening_focus','technical_review_flags','notes'])
            for row in rows:
                writer.writerow([row[k] for k in ('id','sha256','category','context','artistic_status','listening_focus')]+[','.join(row['technical_review_flags']),''])
            put(z,'review_focus.tsv',table.getvalue().encode())
            order=['#EXTM3U']
            for row in rows:
                for clip in row['clips']:
                    order += [f"#EXTINF:{clip['frames']/RATE:.3f},{row['title']} - {clip['kind']}",clip['path']]
            put(z,'TARVOKA_OST43_focused.m3u8',('\n'.join(order)+'\n').encode())
            put(z,'README.txt',('TARVOKA OST43 - escucha focalizada\n'
                'Seam: ultimos tres segundos + primeros tres segundos, union exacta en el segundo 3.\n'
                'Entry/tail: clips separados de hasta seis segundos, no se inventa una transicion.\n'
                'PCM16 estereo 44100 Hz, ganancia de catalogo menos 8 dB, sin normalizacion ni fades.\n'
                'Los cortes externos de un fragmento no representan un defecto del master.\n'
                'Contrastar con el master completo y Godot. Las banderas son indicaciones de escucha, no veredictos.\n').encode())
        with zipfile.ZipFile(stage) as z:
            if len(z.namelist())!=len(expected) or set(z.namelist())!=set(expected) or z.testzip() is not None:
                raise ValueError('Incomplete excerpt archive')
            if any(sha(z.read(path))!=digest for path,digest in expected.items()):
                raise ValueError('Excerpt identity mismatch')
        os.link(stage,output)
    finally:
        stage.unlink(missing_ok=True)
    return report


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo',type=Path)
    p.add_argument('output',type=Path)
    a=p.parse_args()
    result=build(a.repo,a.output)
    print(f"PASS OST43 focused excerpts: {result['track_count']} masters, {result['loop_count']} seams, {result['clip_count']} WAV clips")
