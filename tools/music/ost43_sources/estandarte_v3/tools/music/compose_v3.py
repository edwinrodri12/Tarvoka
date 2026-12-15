"""TARVOKA: Estandarte de acero V3 — marcha de acero. Original procedural score; no samples.
Requires Python 3, numpy, scipy. Run: python compose_v3.py output.wav
"""
import sys, math
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; BPM=128; BEAT=60/BPM; BARS=104
rng=np.random.default_rng(941607)
LOOP='--loop' in sys.argv
if LOOP:BARS=32
BODY=int(BARS*4*BEAT*SR)
N=int((BARS*4*BEAT+3)*SR); mix=np.zeros((N,2),np.float32)
# All notes expressed in MIDI pitches, original score in D minor.
CH={ 'Dm':(38,[62,65,69,74]),'Bb':(34,[62,65,70,74]),'F':(41,[60,65,69,72]),'C':(36,[60,64,67,72]),'Gm':(43,[62,67,70,74]),'A':(45,[61,64,69,73]),'Am':(45,[60,64,69,72]),'Eb':(39,[63,67,70,75])}
P=['Dm','Bb','F','C','Gm','Dm','Bb','A']
Q=['Dm','Dm','Bb','C','Gm','Bb','A','A']
R=['Bb','F','C','Dm','Gm','Bb','Eb','A']
S=['Dm','Bb','F','C','Dm','Bb','Gm','A']
# (beat offset, pitch, duration). Rising fifth and descending answer are the signature.
# Original five-note signature D-A-C-D-F; short syncopated pickup, long arrival.
M=[[(0,62,.65),(.75,69,.65),(1.5,72,.23),(1.75,74,.63),(2.5,77,1.35)],[(0,76,.45),(.5,74,.85),(1.5,69,.45),(2,70,1.25),(3.5,69,.38)],[(0,65,.65),(.75,69,.65),(1.5,72,.23),(1.75,74,.63),(2.5,72,1.35)],[(0,67,.65),(.75,69,.65),(1.5,72,.45),(2,76,1.65)],[(0,74,.65),(.75,79,.65),(1.5,77,.23),(1.75,74,.63),(2.5,70,1.35)],[(0,69,.45),(.5,72,.85),(1.5,74,.45),(2,77,1.35)],[(0,77,.65),(.75,74,.65),(1.5,72,.23),(1.75,70,.63),(2.5,69,1.35)],[(0,73,1.35),(1.5,76,.45),(2,73,.85),(3,69,.75)]]
V=[[(0,74,.85),(1,74,.4),(1.5,77,.4),(2,81,1.75)],[(0,79,.85),(1,77,.85),(2,74,1.75)],[(0,77,.85),(1,74,.85),(2,70,1.75)],[(0,72,.85),(1,76,.85),(2,79,1.75)],[(0,82,.85),(1,81,.85),(2,79,1.75)],[(0,77,.85),(1,74,.85),(2,70,1.75)],[(0,69,.85),(1,73,.85),(2,76,1.75)],[(0,73,2.8),(3,69,.8)]]

def env(t,d,a,r):
    return np.minimum(t/max(a,.001),1)*np.minimum(np.maximum(d+r-t,0)/r,1)*np.where(t<d,1, np.exp(-2*np.maximum(t-d,0)/r))

def place(y,beat,amp,pan):
    i=max(0,int(beat*BEAT*SR)); n=min(len(y),N-i)
    if n<=0:return
    y=y[:n]*amp
    mix[i:i+n,0]+=y*np.sqrt((1-pan)/2); mix[i:i+n,1]+=y*np.sqrt((1+pan)/2)

def note(kind,p,beat,dur,amp,pan=0):
    f=440*2**((p-69)/12); d=dur*BEAT
    a,r={'strings':(.09,.31),'brass':(.055,.20),'bass':(.022,.16),'pulse':(.008,.10),'pad':(.31,.65),'lead':(.035,.24),'choir':(.20,.55),'bell':(.006,.38),'spicc':(.013,.09),'electric':(.012,.11),'horn':(.038,.19),'lowbrass':(.023,.13)}[kind]
    t=np.arange(int((d+r)*SR),dtype=np.float32)/SR; w=2*np.pi*f*t
    vib=.13*np.sin(2*np.pi*5.1*t)*(1-np.exp(-3*t)); e=env(t,d,a,r)
    if kind in ('strings','spicc'):
        y=np.zeros_like(t)
        for det,ph in [(-.0028,.4),(0,1.5),(.0031,2.7)]:
            z=w*(1+det)+vib+ph
            y+=sum(np.sin(h*z)/h**1.15 for h in range(1,min(9,int(15000/f))+1))/3
        y*=.82+.12*np.sin(2*np.pi*2.1*t)
        if kind=='spicc':y*=.4+.6*np.exp(-t*12)
    elif kind=='bell':
        y=np.sin(w)*np.exp(-t*3)+.23*np.sin(w*2.01)*np.exp(-t*8)+.11*np.sin(w*3.97)*np.exp(-t*12)
    elif kind=='electric':
        y=(.82*np.sin(w)+.39*np.sin(2*w)+.18*np.sin(3*w)+.10*np.sin(4*w))*(.65+.35*np.exp(-t*9))
    elif kind=='brass':
        z=w+vib*.65; bloom=.38+.62*(1-np.exp(-t*19))
        y=.90*np.sin(z)+bloom*(.48*np.sin(2*z)+.32*np.sin(3*z)+.18*np.sin(4*z)+.11*np.sin(5*z)+.055*np.sin(7*z))
        y+=.22*np.sin(w*1.002+1)
    elif kind in ('horn','lowbrass'):
        # Rounded military brass attack and mild ensemble spread.
        z=w+vib*.46; attack=np.exp(-t*21); bloom=.50+.50*(1-np.exp(-t*24))
        y=.80*np.sin(z)+bloom*(.54*np.sin(2*z)+.37*np.sin(3*z)+.24*np.sin(4*z)+.13*np.sin(5*z)+.075*np.sin(6*z))
        y+=.20*np.sin(w*.997+.8)+.15*np.sin(w*1.003+2.4)
        y+=attack*(.12*np.sin(5*z)+.06*np.sin(8*z))
        if kind=='lowbrass': y=np.tanh(y*.83)*1.12
    elif kind=='bass':
        y=.9*np.sin(w)+.38*np.sin(2*w)+.20*np.sin(3*w)+.10*np.sin(4*w)
    elif kind=='pulse':
        y=(np.sin(w)+.40*np.sin(2*w)+.17*np.sin(3*w))*np.exp(-t*5.3)
    elif kind=='pad':
        y=.54*np.sin(w)+.32*np.sin(w*.997+1.2)+.28*np.sin(w*1.003+2)+.15*np.sin(2*w+vib)
    elif kind=='choir':
        y=.65*np.sin(w+vib)+.26*np.sin(2*w)+.15*np.sin(3*w+vib)+.08*np.sin(5*w)
        y*=.85+.15*np.sin(2*np.pi*1.1*t)
    else:
        y=.82*np.sin(w+vib)+.37*np.sin(2*w+vib)+.22*np.sin(3*w)+.12*np.sin(5*w)+.15*np.sin(w*.996+.9)+.14*np.sin(w*1.004+2.2)
    place((y*e).astype(np.float32),beat,amp,pan)

def drum(kind,beat,amp,pan=0):
    dur={'kick':.57,'taiko':.80,'snare':.32,'hat':.12,'crash':2.2,'riser':1.8,'field':.27,'timpani':.95}[kind]
    t=np.arange(int(dur*SR),dtype=np.float32)/SR; noise=rng.normal(0,1,len(t)).astype(np.float32)
    if kind in ('kick','taiko'):
        low=47 if kind=='kick' else 72; ph=2*np.pi*(low*t+75*(1-np.exp(-t*22))/22)
        y=(np.sin(ph)+.28*np.sin(ph*1.63))*np.exp(-t*(8 if kind=='kick' else 5.7))+.20*noise*np.exp(-t*60)
    elif kind=='field':
        filt=sosfilt(butter(2,[1250,8700],fs=SR,btype='bandpass',output='sos'),noise)
        skin=(.43*np.sin(2*np.pi*196*t)+.18*np.sin(2*np.pi*297*t))*np.exp(-t*38)
        y=(.75*filt*np.exp(-t*24)+skin)*(.87+.13*np.cos(2*np.pi*64*t))
    elif kind=='timpani':
        ph=2*np.pi*(82*t+19*(1-np.exp(-t*18))/18)
        y=(.75*np.sin(ph)+.30*np.sin(ph*1.49)+.16*np.sin(ph*2.14))*np.exp(-t*5.5)+.11*noise*np.exp(-t*50)
    elif kind=='snare':
        filt=sosfilt(butter(2,[850,9500],fs=SR,btype='bandpass',output='sos'),noise)
        y=(.64*filt+.3*np.sin(2*np.pi*178*t)*np.exp(-t*28))*np.exp(-t*15)
    else:
        filt=sosfilt(butter(2,5200,fs=SR,btype='highpass',output='sos'),noise)
        y=.62*filt*(np.exp(-t*(40 if kind=='hat' else 2.4)) if kind!='riser' else np.sin(np.pi*t/dur)**2)
    y[:100]*=np.linspace(0,1,100); y[-150:]*=np.linspace(1,0,150)
    place(y.astype(np.float32),beat,amp,pan)

sections=[(8,P,'intro'),(16,P,'theme'),(8,Q,'build'),(16,Q,'battle'),(8,R,'bridge'),(16,P,'return'),(16,S,'climax'),(8,P,'victory'),(8,P,'outro')]
if LOOP:sections=[(8,P,'theme'),(8,Q,'battle'),(8,P,'return'),(8,S,'climax')]
bar=0
for count,prog,mode in sections:
    for j in range(count):
        k=j%8; root, chord=CH[prog[k]]; b=4*bar
        strength={'intro':.36,'theme':.75,'build':.72,'battle':1,'bridge':.45,'return':.82,'climax':1.1,'outro':.42,'victory':.75}[mode]
        for i,p in enumerate(chord):
            note('pad',p-12,b,3.9,.025*(.8+strength),(-.75+i*.5))
            note('strings',p,b+.04*i,3.77,.025*strength,(-.68+i*.45))
            if mode in ('return','climax','bridge'):note('choir',p,b,3.8,.012*strength,.6-i*.4)
        if mode in ('intro','bridge','outro'):
            note('bass',root,b,3.85,.095*strength,-.05)
        else:
            for off,p,d,a in [(0,root,.65,1),(.75,root,.22,.68),(1,root+12,.37,.73),(1.5,root,.65,.92),(2.5,root+7,.43,.8),(3,root,.65,.9),(3.75,root+12,.18,.55)]:
                note('electric',p,b+off,d,.104*strength*a,0)
            for i,p in enumerate(chord):
                for off in (0,1.5,2.5):note('spicc',p,b+off,.25,.023*strength,-.65+i*.43)
        if mode not in ('intro','bridge','outro'):
            for step in range(8):
                p=[chord[0]-12,chord[2]-12,chord[1]-12,chord[3]-12,chord[0]-12,chord[2]-12,chord[1]-12,chord[2]-12][step]
                note('pulse',p,b+step*.5,.40,.054*strength*(1 if step%2==0 else .68),-.40)
                if mode in ('battle','climax'):
                    note('strings',p+12,b+step*.5+.012,.25,.025*strength,.53)
        elif mode in ('intro','outro'):
            for step in (0,1.5,3):note('pulse',chord[(int(step*2)+k)%4],b+step,.74,.030,.42)
        if mode in ('theme','return','climax','victory','outro','intro'):
            for off,p,d in M[k]:
                if mode=='outro' and j>=6:continue
                instrument='lead' if mode=='intro' else 'strings' if mode=='outro' else 'horn'
                note(instrument,p,b+off,d,.125*strength,.08)
                if mode=='intro':note('bell',p+12,b+off,d*.65,.032*strength,-.42)
                if mode not in ('intro','outro'):note('lead',p,b+off+.008,d*.95,.040*strength,-.24)
                if mode in ('theme','return','climax','victory'):
                    note('strings',p+12,b+off+.012,d*.97,.047*strength,-.34)
                if mode in ('return','climax','victory'):note('brass',p-12,b+off+.018,d*.94,.033*strength,.48)
        if mode in ('theme','return','climax','victory') and k in (1,3,5,7):
            for off,p in [(1,chord[1]+12),(2.75,chord[2]+12),(3.25,chord[3]+12)]:note('lead',p,b+off,.32,.025*strength,.62)
        if mode in ('battle','build'):
            for off,p,d in V[k]:
                note('horn' if mode=='battle' else 'lead',p-12,b+off,d,.10*strength,.14)
                note('strings',p,b+off+.018,d,.041*strength,-.42)
        if mode=='bridge':
            # Slower lyrical inversion of the signature; a clear breath before return.
            for off,p in [(0,M[k][0][1]+12),(1.5,M[k][1][1]),(2.5,M[k][-1][1])]:
                note('lead',p,b+off,1.05,.068,.18);note('bell',p,b+off,.8,.025,-.45)
        if mode in ('theme','build','battle','return','climax','victory'):
            drum('kick',b,.22*strength,0); drum('kick',b+1.5,.12*strength); drum('kick',b+2.5,.17*strength); drum('kick',b+3.5,.10*strength)
            drum('taiko',b,.10*strength,-.2)
            for off in np.arange(0,4,.5):drum('hat',b+float(off),.025*strength*(1 if off%1 else .7),.4 if off%1 else -.36)
            for off in (.75,2.75):drum('snare',b+off,.033*strength,.15)
            for off in (1,3):drum('snare',b+off,.15*strength,.19)
            if mode in ('battle','climax','build'):
                drum('taiko',b+1.5,.10*strength,.32);drum('kick',b+3.5,.10*strength)
                for off in (1.75,3.75):drum('hat',b+off,.026*strength,.5)
        elif mode=='intro' and j>=2:drum('taiko',b,.10,-.15)
        # Short field-drum calls rather than a constant roll.
        if mode in ('intro','theme','build','battle','return','climax','victory'):
            m={'intro':.43,'theme':.67,'build':.87,'battle':1.0,'return':.76,'climax':1.04,'victory':.72}[mode]
            if mode!='intro' or j>=2:
                for off,vel in [(0,.65),(.5,.32),(.875,.38),(1,.83),(1.5,.32),(2,.58),(2.5,.35),(2.875,.40),(3,.86),(3.5,.29)]:
                    drum('field',b+off,.085*m*vel,-.27)
                if j%4==3:
                    for off,vel in [(3.125,.36),(3.25,.44),(3.375,.50),(3.625,.64),(3.75,.77),(3.875,.89)]:
                        drum('field',b+off,.078*m*vel,-.22)
            if mode in ('build','battle','climax','victory'):
                for off,vel in [(0,1),(2.5,.55)]:
                    drum('timpani',b+off,.083*m*vel,.12)
                for off,pitch,dd,vel in [(0,root+12,.24,1),(1.5,root+19,.18,.69),(2.5,root+12,.30,.85)]:
                    note('lowbrass',pitch,b+off,dd,.039*m*vel,.27)
            # Bugle-like answers in the existing chord, leaving the hook unchanged.
            if mode in ('theme','return','climax','victory') and k in (1,5):
                for off,pitch,dd in [(2.75,chord[2],.19),(3,chord[3],.35),(3.5,chord[2],.32)]:
                    note('horn',pitch,b+off,dd,.038*m,.57)
            if mode in ('return','climax') and k in (0,4):
                for off,p,d in M[k]:
                    note('lowbrass',p-12,b+off+.012,d*.74,.027*m,.32)
            if mode=='intro' and j in (0,4):
                for off,p,d in M[k]:note('horn',p,b+off,d*.92,.027,-.15)
        if j%8==0 and mode not in ('intro','outro','bridge'):drum('crash',b,.16*strength,.4)
        if j==count-1 and mode!='outro':
            for off in (2.5,3,3.25,3.5,3.75):drum('snare',b+off,.075*strength,.15)
        if mode=='outro' and j==7:
            # final resolution, separate tonic hit after dominant
            for i,p in enumerate(CH['Dm'][1]):note('strings',p,b+2,1.9,.055,-.6+i*.4);note('pad',p-12,b+2,1.9,.035,.6-i*.4)
            note('bass',38,b+2,1.9,.10);note('brass',62,b+2,1.9,.055,.1)
        bar+=1
assert bar==BARS
# Stereo room, original algorithmic impulse; no third-party recordings.
for c in range(2):
    length=int(1.65*SR); rt=np.arange(length)/SR
    ir=rng.normal(0,1,length).astype(np.float32)*np.exp(-rt*4.9);ir[:int(.024*SR)]=0
    ir=sosfilt(butter(2,5500,fs=SR,output='sos'),ir).astype(np.float32);ir*=.12/np.sqrt(np.sum(ir**2))
    for delay,gain in [(0.031,.13),(0.073,.09),(0.118,.05)]:ir[int((delay+c*.007)*SR)]+=gain
    wet=fftconvolve(mix[:,c],ir,mode='full')[:N];mix[:,c]+=wet.astype(np.float32)
# Tame peaks, low subsonics, normalize; preserve dynamics.
mix=sosfilt(butter(2,28,fs=SR,btype='highpass',output='sos'),mix,axis=0).astype(np.float32)
if LOOP:
    # Wrap release and reverb from the last bar onto the first to maintain the pulse.
    mix[:N-BODY]+=mix[BODY:];mix=mix[:BODY].copy()
    # Tiny cyclic de-click, with no silent gap or beat displacement.
    n=64;edge=(mix[0]+mix[-1])/2
    mix[:n]=edge+(mix[:n]-edge)*np.linspace(0,1,n)[:,None]
    mix[-n:]=edge+(mix[-n:]-edge)*np.linspace(1,0,n)[:,None]
mix=np.tanh(mix*1.15);mix*=.87/np.max(np.abs(mix))
if not LOOP:
    mix[:int(.04*SR)]*=np.linspace(0,1,int(.04*SR))[:,None];mix[-SR:]*=np.linspace(1,0,SR)[:,None]
assert np.isfinite(mix).all()
print(f"bars={BARS} duration={len(mix)/SR:.3f} peak={np.max(np.abs(mix)):.6f} rms={np.sqrt(np.mean(mix**2)):.6f}")
write(sys.argv[1] if len(sys.argv)>1 else 'tarvoka_main_theme.wav',SR,np.round(mix*32767).astype(np.int16))
