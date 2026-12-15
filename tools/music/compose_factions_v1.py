#!/usr/bin/env python3
"""Original TARVOKA faction music; procedural instruments, no third-party samples."""
import argparse, hashlib, json, math, subprocess, wave
from pathlib import Path
import numpy as np
from scipy.signal import butter, sosfilt

SR=44100
MIN=(0,2,3,5,7,8,10); DOR=(0,2,3,5,7,9,10); PHR=(0,1,3,5,7,8,10); LYD=(0,2,4,6,7,9,11)
# key, title, tonic, bpm, scale, chord progression (degree/quality), motif (eighth-note onset, degree, length), lead, response, groove
THEMES=(
 ('alianza_norte','Horizonte de acero',62,116,MIN,((0,'m'),(5,'M'),(2,'M'),(6,'M'),(0,'m'),(3,'m'),(5,'M'),(4,'M')),((0,0,2),(2,2,1),(3,4,1),(4,7,2),(6,6,2)),'horn','strings','march'),
 ('pacto_escarlata','Corona de fuego',60,138,PHR,((0,'m'),(1,'M'),(0,'m'),(5,'M'),(3,'m'),(1,'M'),(6,'m'),(4,'M')),((0,0,1),(1,0,1),(3,1,1),(4,2,2),(6,1,1),(7,-1,1)),'brass','reed','charge'),
 ('union_verde','Raíces de hierro',64,104,DOR,((0,'m'),(3,'M'),(0,'m'),(6,'M'),(2,'M'),(3,'M'),(1,'m'),(4,'m')),((0,0,3),(3,3,1),(4,5,1),(5,4,1),(6,2,2)),'reed','pluck','grove'),
 ('confederacion_solar','El primer amanecer',65,124,LYD,((0,'M'),(1,'M'),(5,'m'),(4,'M'),(0,'M'),(2,'m'),(1,'M'),(4,'M')),((0,0,1),(1,2,1),(2,4,2),(4,7,1),(5,8,1),(6,9,2)),'horn','bell','sun'),
 ('sindicato_violeta','Geometría del silencio',61,120,MIN,((0,'m'),(2,'M'),(3,'m'),(1,'dim'),(0,'m'),(5,'M'),(6,'M'),(4,'M')),((0,0,1),(2,4,1),(3,2,2),(5,6,1),(7,3,1)),'pulse','pluck','sync'),
 ('legion_ambar','Aliento del dragón',57,132,MIN,((0,'m'),(5,'M'),(6,'M'),(0,'m'),(3,'m'),(2,'M'),(5,'M'),(4,'M')),((0,0,1),(1,3,2),(3,4,1),(4,2,1),(5,4,1),(6,7,2)),'brass','strings','gallop'),
 ('dominio_turquesa','Mareas de conquista',62,108,DOR,((0,'m'),(6,'M'),(3,'M'),(0,'m'),(2,'M'),(1,'m'),(3,'M'),(4,'m')),((0,0,3),(3,2,1),(4,4,3),(7,3,1)),'reed','bell','swell'),
 ('orden_onix','Juramento de obsidiana',59,96,MIN,((0,'m'),(3,'m'),(5,'M'),(4,'M'),(0,'m'),(1,'dim'),(3,'m'),(4,'M')),((0,0,4),(4,-2,2),(6,1,1),(7,0,1)),'horn','pulse','heavy'),
)
CHORDS={'m':(0,3,7),'M':(0,4,7),'dim':(0,3,6)}
TIMBRES={
 'horn':((1,.43,.27,.16,.08,.04),.075,.19,.003,.7),
 'brass':((1,.65,.49,.31,.19,.11,.07,.04),.038,.13,.002,.95),
 'strings':((1,.48,.32,.23,.18,.13,.09,.06,.04),.12,.28,.004,.2),
 'reed':((1,.12,.37,.08,.15,.04),.045,.16,.005,.35),
 'pluck':((1,.57,.31,.18,.09,.04),.008,.12,.0005,1.7),
 'bell':((1,.18,.26,.05,.10),.004,.28,0,1.1),
 'pulse':((1,.04,.38,.02,.19,.01,.09),.017,.10,.001,.8),
 'bass':((1,.31,.14,.06),.022,.10,.001,.45),
}
GROOVES={
 'march':((0,4),(2,6),(0,2,4,6)), 'charge':((0,3,4,7),(2,6),tuple(range(8))),
 'grove':((0,5),(3,7),(0,3,6)), 'sun':((0,4,6),(2,6),(0,2,3,4,6)),
 'sync':((0,3,6),(2,5,7),(0,1,3,4,6,7)), 'gallop':((0,3,4,6),(2,7),tuple(range(8))),
 'swell':((0,6),(4,),(0,3,4,7)), 'heavy':((0,4),(3,7),(0,4,6)),
}

def degree(scale,d):
    o,i=divmod(d,7); return scale[i]+12*o

def voice(midi,seconds,kind,rng):
    hs,attack,release,vib,bright=TIMBRES[kind]
    t=np.arange(max(2,int((seconds+release)*SR)))/SR
    f=440*2**((midi-69)/12); phase=2*np.pi*f*t+vib*f/5*np.sin(2*np.pi*5*t)
    y=np.zeros(len(t))
    for i,a in enumerate(hs,1):
        if f*i>=SR*.46: break
        y+=a*np.sin(i*phase+float(rng.uniform(-.14,.14)))*np.exp(-bright*(i-1)*t)
    if kind=='strings': y+=.34*np.sin(phase*1.0023)+.28*np.sin(phase*.9976)
    env=np.minimum(t/attack,1)*np.minimum(np.maximum(seconds+release-t,0)/release,1)
    if kind in ('pluck','bell'): env*=np.exp(-t*(5 if kind=='pluck' else 2.8))
    else: env*=.85+.15*np.exp(-t*3)
    return (y*env/(sum(hs)+(.62 if kind=='strings' else 0))).astype(np.float32)

def drum(kind,rng):
    dur={'kick':.34,'snare':.23,'hat':.09,'timp':.65}[kind]; t=np.arange(int(dur*SR))/SR
    noise=rng.standard_normal(len(t)); env=np.minimum(t/.004,1)*np.minimum((dur-t)/.015,1)
    if kind=='kick': y=np.sin(2*np.pi*(49*t+45*.032*(1-np.exp(-t/.032))))*np.exp(-t*15)
    elif kind=='timp': y=(np.sin(2*np.pi*78*t)+.4*np.sin(2*np.pi*119*t))*np.exp(-t*6)+.07*noise*np.exp(-t*25)
    elif kind=='snare': y=.7*sosfilt(butter(2,(750,7500),fs=SR,btype='bandpass',output='sos'),noise)*np.exp(-t*19)+.25*np.sin(2*np.pi*180*t)*np.exp(-t*30)
    else: y=.5*sosfilt(butter(2,6500,fs=SR,btype='highpass',output='sos'),noise)*np.exp(-t*50)
    return (y*env).astype(np.float32)

def render(theme):
    key,title,tonic,bpm,scale,progress,motif,lead,counter,groove=theme
    rng=np.random.default_rng(57031+sum(map(ord,key))); beat=60/bpm; step=beat/2
    n=round(32*4*beat*SR); mix=np.zeros((n,2),np.float32)
    drums={k:drum(k,rng) for k in ('kick','snare','hat','timp')}; cache={}
    def add(at,y,gain,pan=0):
        start=round(at*SR)%n; end=min(len(y),n-start)
        stereo=y[:,None]*np.array([math.sqrt((1-pan)/2),math.sqrt((1+pan)/2)],np.float32)*gain
        mix[start:start+end]+=stereo[:end]
        if end<len(y): mix[:len(y)-end]+=stereo[end:]
    def note(at,pitch,duration,kind,gain,pan=0):
        k=(pitch,round(duration,6),kind)
        if k not in cache: cache[k]=voice(pitch,duration,kind,rng)
        add(at,cache[k],gain,pan)
    kick,snare,ost=GROOVES[groove]
    for bar in range(32):
        t=bar*4*beat; section=bar//8; root,quality=progress[bar%8]
        chord=tonic+degree(scale,root); intervals=CHORDS[quality]; intensity=(.83,.65,1.,.92)[section]
        for j,x in enumerate(intervals): note(t+j*.012,chord+x-12,3.72*beat,'strings',.115*intensity,(-.48,0,.48)[j])
        for j,s in enumerate(ost):
            note(t+s*step,chord-24+(intervals[2] if j%4==3 else 0),step*.83,'bass',.23*intensity)
            if section!=1 or j%2==0: note(t+s*step,chord+intervals[j%3],step*.72,'pluck',.10*intensity,-.42)
        for s in kick: add(t+s*step,drums['kick'],.18*intensity)
        for s in snare: add(t+s*step,drums['snare'],.16*intensity,.08)
        for s in range(0,8,1 if section==2 else 2): add(t+s*step,drums['hat'],.047*intensity,.5)
        if bar%4==0 or bar%8==7: add(t,drums['timp'],.15*intensity,-.18)
        # A: signature; B: lyrical response; A': octave and harmony; C: cadence.
        phrase=motif if section!=1 else tuple((s,d-2 if i%2==0 else d+1,length) for i,(s,d,length) in enumerate(motif))
        if bar%4==3: phrase=tuple((s,d if i<len(phrase)-1 else 0,length) for i,(s,d,length) in enumerate(phrase))
        for i,(s,d,length) in enumerate(phrase):
            pitch=tonic+degree(scale,d+root+(1 if bar%4==2 and i%2==1 else 0)+(7 if section==2 else 0))
            while pitch>84: pitch-=12
            while pitch<57: pitch+=12
            note(t+s*step,pitch,length*step*.90,lead,.30*intensity,.10)
            if section==2 and i%2==0: note(t+s*step,pitch-12,length*step*.86,counter,.11,-.30)
        if bar%2==1:
            for j,s in enumerate((4,6)): note(t+s*step,chord+intervals[(j+1)%3]+12,step*1.5,counter,.12*intensity,.39)
        if section==3 and bar%4==3: note(t+3*beat,tonic+12,beat*.92,lead,.18,.05)
    wet=mix.copy()
    for delay,g in ((.047,.10),(.089,.075),(.137,.05),(.193,.035)): mix+=np.roll(wet[:,::-1],round(delay*SR),axis=0)*g
    mix-=mix.mean(axis=0); mix=np.tanh(mix*1.35); mix*=.84/np.max(np.abs(mix))
    return mix.astype(np.float32)

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('out',type=Path); p.add_argument('--only'); a=p.parse_args()
    a.out.mkdir(parents=True,exist_ok=True); rows=[]
    for theme in THEMES:
        key,title,_,bpm=theme[:4]
        if a.only and a.only!=key: continue
        y=render(theme); wav=a.out/(key+'.wav'); ogg=a.out/(key+'.ogg'); pcm=np.rint(y*32767).astype('<i2')
        with wave.open(str(wav),'wb') as f: f.setnchannels(2); f.setsampwidth(2); f.setframerate(SR); f.writeframes(pcm.tobytes())
        subprocess.run(['ffmpeg','-nostdin','-y','-loglevel','error','-i',str(wav),'-c:a','libvorbis','-q:a','5',str(ogg)],check=True)
        decoded=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(ogg),'-f','f32le','-acodec','pcm_f32le','-']),dtype='<f4').reshape(-1,2)
        peak=float(np.max(np.abs(decoded))); rms=float(np.sqrt(np.mean(decoded**2))); seam=float(np.max(np.abs(decoded[0]-decoded[-1])))
        if len(decoded)!=len(y) or not .04<rms<.35 or peak>=1 or seam>.08: raise ValueError(f'Invalid render {key}: {len(decoded)} {peak} {rms} {seam}')
        rows.append(dict(key=key,title=title,bpm=bpm,bars=32,seconds=len(y)/SR,rate=SR,channels=2,peak=peak,rms=rms,seam=seam,pcm_sha256=hashlib.sha256(pcm.tobytes()).hexdigest(),ogg_sha256=hashlib.sha256(ogg.read_bytes()).hexdigest(),bytes=ogg.stat().st_size))
        wav.unlink(); print(key,rows[-1],flush=True)
    if not rows: raise ValueError('Unknown faction')
    (a.out/'receipt.json').write_text(json.dumps(rows,indent=2,ensure_ascii=False)+'\n')
if __name__=='__main__': main()
