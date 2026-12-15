#!/usr/bin/env python3
"""Original TARVOKA narrative, battle and ending scores; no third-party samples."""
import argparse, hashlib, json, math, subprocess, wave
from pathlib import Path
import numpy as np
from compose_factions_v1 import SR, MIN, DOR, PHR, LYD, CHORDS, degree, voice, drum

MAJ=(0,2,4,5,7,9,11)
# Each score owns an eight-bar melody, eight-bar harmony and independent arrangement.
# Motif rows use eighth-note onset, scale degree, and duration in eighth notes.
SCORES=(
 ('campaign','Cartas desde el frente',64,92,DOR,40,True,'reed','strings','story',
  ((0,'m'),(3,'M'),(6,'M'),(2,'M'),(0,'m'),(1,'m'),(3,'M'),(4,'m')),
  (((0,0,3),(3,2,1),(4,4,3)),((0,5,2),(2,4,2),(4,3,4)),((0,6,3),(3,4,1),(4,2,3)),((0,2,2),(2,3,2),(4,4,4)),((0,7,4),(4,5,2),(6,4,2)),((0,3,3),(3,1,1),(4,2,4)),((0,5,2),(2,4,2),(4,3,2),(6,1,2)),((0,2,4),(4,1,2),(6,0,2)))),
 ('intense_battle','Fuego cruzado',62,146,MIN,40,True,'brass','pulse','intense',
  ((0,'m'),(1,'dim'),(5,'M'),(4,'M'),(0,'m'),(6,'M'),(3,'m'),(4,'M')),
  (((0,0,1),(1,0,1),(3,2,1),(4,4,2),(6,3,2)),((0,1,1),(2,3,1),(3,5,1),(5,4,1),(6,1,2)),((0,5,2),(2,7,1),(3,5,1),(4,3,2),(7,2,1)),((0,4,2),(2,6,1),(3,4,1),(5,2,1),(6,1,2)),((0,7,1),(1,5,1),(3,4,2),(5,2,1),(6,0,2)),((0,6,2),(2,4,1),(3,6,1),(4,8,2),(6,6,2)),((0,3,1),(1,4,1),(3,5,1),(4,7,2),(7,5,1)),((0,4,2),(2,3,1),(3,2,1),(4,1,3),(7,0,1)))),
 ('final_battle','El último estandarte',59,132,MIN,48,True,'horn','brass','final',
  ((0,'m'),(5,'M'),(3,'m'),(4,'M'),(2,'M'),(6,'M'),(1,'dim'),(4,'M')),
  (((0,0,2),(2,4,2),(4,7,3),(7,6,1)),((0,5,2),(2,7,2),(4,9,2),(6,7,2)),((0,3,2),(2,5,2),(4,8,4)),((0,4,1),(1,6,1),(2,7,2),(4,6,2),(6,4,2)),((0,9,3),(3,8,1),(4,7,3)),((0,6,2),(2,8,2),(4,10,2),(6,9,2)),((0,8,2),(2,6,2),(4,5,2),(6,3,2)),((0,4,3),(3,2,1),(4,1,2),(6,0,2)))),
 ('victory','La bandera en pie',65,116,MAJ,8,False,'brass','horn','victory',
  ((0,'M'),(3,'M'),(4,'M'),(0,'M'),(5,'m'),(3,'M'),(4,'M'),(0,'M')),
  (((0,0,2),(2,2,2),(4,4,4)),((0,5,2),(2,7,2),(4,9,4)),((0,8,1),(1,7,1),(2,6,2),(4,4,4)),((0,7,4),(4,4,4)),((0,5,2),(2,7,2),(4,9,4)),((0,10,2),(2,9,2),(4,7,4)),((0,8,2),(2,6,2),(4,4,4)),((0,7,8),))),
 ('defeat','Cenizas del honor',57,76,MIN,8,False,'strings','reed','elegy',
  ((0,'m'),(5,'M'),(3,'m'),(2,'M'),(0,'m'),(1,'dim'),(4,'m'),(0,'m')),
  (((0,4,4),(4,2,4)),((0,0,3),(3,2,1),(4,3,4)),((0,3,4),(4,1,4)),((0,2,6),),((0,7,3),(3,5,1),(4,4,4)),((0,3,4),(4,1,4)),((0,2,3),(3,1,1),(4,-1,4)),((0,0,8),))),
 ('credits','Después de la tormenta',60,100,MAJ,48,False,'reed','horn','credits',
  ((0,'M'),(4,'M'),(5,'m'),(3,'M'),(0,'M'),(1,'m'),(3,'M'),(4,'M')),
  (((0,0,2),(2,2,2),(4,4,4)),((0,6,3),(3,4,1),(4,2,4)),((0,5,2),(2,7,2),(4,9,4)),((0,8,2),(2,7,2),(4,5,4)),((0,7,4),(4,4,2),(6,2,2)),((0,3,3),(3,4,1),(4,5,4)),((0,7,2),(2,5,2),(4,3,4)),((0,4,3),(3,2,1),(4,1,2),(6,0,2)))),
)


def render(score):
    key,title,tonic,bpm,scale,bars,loop,lead,reply,style,progress,melody=score
    rng=np.random.default_rng(91823+sum(map(ord,key))); beat=60/bpm; step=beat/2
    music_n=round(bars*4*beat*SR); n=music_n+(0 if loop else round(1.5*SR)); mix=np.zeros((n,2),np.float32)
    cache={}; drums={k:drum(k,rng) for k in ('kick','snare','hat','timp')}
    def add(at,y,gain,pan=0):
        start=round(at*SR)
        if start>=n: return
        end=min(len(y),n-start); stereo=y[:,None]*np.array([math.sqrt((1-pan)/2),math.sqrt((1+pan)/2)],np.float32)*gain
        mix[start:start+end]+=stereo[:end]
        if loop and end<len(y): mix[:len(y)-end]+=stereo[end:]
    def note(at,pitch,duration,kind,gain,pan=0):
        k=(pitch,round(duration,6),kind)
        if k not in cache: cache[k]=voice(pitch,duration,kind,rng)
        add(at,cache[k],gain,pan)
    for bar in range(bars):
        i=bar%8; section=bar//8; t=bar*4*beat; root,quality=progress[i]
        if not loop and bar==bars-1: root,quality=0,('m' if style=='elegy' else 'M')
        chord=tonic+degree(scale,root); intervals=CHORDS[quality]
        if style in ('intense','final'): intensity=(.66,.84,.72,1,.96,1)[section]
        elif style=='credits': intensity=(.55,.68,.8,1,.79,.58)[section]
        else: intensity=(.72,.62,.88,1,.8)[section]
        if style in ('victory','elegy'): intensity=(.78+.20*bar/(bars-1)) if style=='victory' else (.76-.17*bar/(bars-1))
        for j,x in enumerate(intervals):
            note(t+j*.017,chord+x-12,3.80*beat,'strings',.14*intensity,(-.54,0,.54)[j])
            if style in ('final','victory') and (section>=2 or style=='victory'): note(t,chord+x,3.4*beat,'horn',.065*intensity,(-.35,0,.35)[j])
        if style in ('intense','final'):
            for j in range(8):
                note(t+j*step,chord-24+(intervals[2] if j in (3,7) else 0),step*.86,'bass',.24*intensity)
                if section!=2 or j%2==0: note(t+j*step,chord+intervals[j%3],step*.67,'pluck',.11*intensity,-.45)
            for s in (0,3,4,6): add(t+s*step,drums['kick'],.19*intensity)
            for s in (2,6,7) if style=='intense' else (2,6): add(t+s*step,drums['snare'],.15*intensity,.08)
            for s in range(8): add(t+s*step,drums['hat'],.047*intensity,.46)
            if i in (0,3,7): add(t,drums['timp'],.18*intensity,-.22)
        else:
            note(t,chord-24,3.8*beat,'bass',.16*intensity)
            for j,s in enumerate((0,2,4,6)): note(t+s*step,chord+intervals[j%3],step*1.65,'pluck',.12*intensity,-.36)
            if style in ('story','credits') and section in (2,3):
                add(t,drums['timp'],.10*intensity,-.18); add(t+2*beat,drums['snare'],.055*intensity,.18)
            if style=='victory':
                add(t,drums['timp'],.18*intensity,-.18)
                for s in (2,4,6): add(t+s*step,drums['snare'],.11*intensity,.15)
        phrase=melody[i]
        if section in (1,4) and loop: phrase=tuple((s,d-2 if j%2==0 else d,length) for j,(s,d,length) in enumerate(phrase))
        if not loop and bar==bars-1: phrase=((0,7 if style=='victory' else 0,8),)
        for j,(s,d,length) in enumerate(phrase):
            pitch=tonic+degree(scale,d+(7 if section in (3,5) and style in ('intense','final') else 0))
            while pitch>88: pitch-=12
            note(t+s*step,pitch,length*step*.94,lead,.29*intensity,.06)
            if style in ('victory','final') or section==3:
                note(t+s*step,pitch-12,length*step*.87,reply,.11*intensity,-.3)
        if i in (1,3,5,7) and style not in ('elegy','victory'):
            note(t+2.5*beat,chord+intervals[1]+12,beat,'bell',.085*intensity,.48)
    wet=mix.copy()
    for delay,g in ((.049,.11),(.093,.075),(.151,.05),(.229,.035)):
        shift=round(delay*SR)
        if loop: mix+=np.roll(wet[:,::-1],shift,axis=0)*g
        else: mix[shift:]+=wet[:-shift,::-1]*g
    mix-=mix.mean(axis=0); mix=np.tanh(mix*1.4); mix*=.84/np.max(np.abs(mix))
    if not loop:
        edge=round(.04*SR); mix[:edge]*=np.linspace(0,1,edge)[:,None]
        fade=round(1.3*SR); mix[-fade:]*=np.linspace(1,0,fade)[:,None]
    return mix.astype(np.float32)


def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('out',type=Path); p.add_argument('--only'); a=p.parse_args(); a.out.mkdir(parents=True,exist_ok=True); rows=[]
    for score in SCORES:
        key,title,_,bpm,_,bars,loop=score[:7]
        if a.only and a.only!=key: continue
        y=render(score); wav=a.out/(key+'.wav'); ogg=a.out/(key+'.ogg'); pcm=np.rint(y*32767).astype('<i2')
        with wave.open(str(wav),'wb') as f: f.setnchannels(2); f.setsampwidth(2); f.setframerate(SR); f.writeframes(pcm.tobytes())
        subprocess.run(['ffmpeg','-nostdin','-y','-loglevel','error','-i',str(wav),'-c:a','libvorbis','-q:a','5',str(ogg)],check=True)
        decoded=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(ogg),'-f','f32le','-acodec','pcm_f32le','-']),dtype='<f4').reshape(-1,2)
        peak=float(np.max(np.abs(decoded))); rms=float(np.sqrt(np.mean(decoded**2))); seam=float(np.max(np.abs(decoded[0]-decoded[-1])))
        if len(decoded)!=len(y) or not .035<rms<.35 or peak>=1 or seam>(.08 if loop else .004): raise ValueError(f'Invalid render {key}: {len(decoded)} {peak} {rms} {seam}')
        rows.append(dict(key=key,title=title,bpm=bpm,bars=bars,loop=loop,seconds=len(y)/SR,rate=SR,channels=2,peak=peak,rms=rms,seam=seam,pcm_sha256=hashlib.sha256(pcm.tobytes()).hexdigest(),ogg_sha256=hashlib.sha256(ogg.read_bytes()).hexdigest(),bytes=ogg.stat().st_size)); wav.unlink(); print(key,rows[-1],flush=True)
    if not rows: raise ValueError('Unknown score')
    (a.out/'receipt.json').write_text(json.dumps(rows,indent=2,ensure_ascii=False)+'\n')
if __name__=='__main__': main()
