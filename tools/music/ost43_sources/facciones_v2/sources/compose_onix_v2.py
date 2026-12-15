"""TARVOKA — Protocolo de medianoche V1. Original faction score, no samples.
Render: python compose_onix.py output.wav (numpy, scipy). 64 bars, seamless loop.
"""
import sys
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; BPM=126; BEAT=60/BPM; BARS=64
rng=np.random.default_rng(924810)
BODY=int(BARS*4*BEAT*SR); N=BODY+3*SR
mix=np.zeros((N,2),np.float32)
def env(t,d,a,r):
    return np.minimum(t/max(a,.001),1)*np.minimum(np.maximum(d+r-t,0)/r,1)*np.where(t<d,1, np.exp(-2*np.maximum(t-d,0)/r))

def place(y,beat,amp,pan):
    i=max(0,int(beat*BEAT*SR)); n=min(len(y),N-i)
    if n<=0:return
    y=y[:n]*amp
    mix[i:i+n,0]+=y*np.sqrt((1-pan)/2); mix[i:i+n,1]+=y*np.sqrt((1+pan)/2)

def note(kind,p,beat,dur,amp,pan=0):
    f=440*2**((p-69)/12); d=dur*BEAT
    a,r={'strings':(.09,.31),'brass':(.055,.20),'bass':(.022,.16),'pulse':(.008,.10),'pad':(.31,.65),'lead':(.035,.24),'choir':(.20,.55),'bell':(.006,.38),'spicc':(.013,.09),'electric':(.012,.11),'horn':(.038,.19),'lowbrass':(.023,.13),'flute':(.060,.24),'reed':(.045,.20),'pluck':(.008,.24),'solarlead':(.028,.18),'crystal':(.004,.20),'fmlead':(.018,.17),'machinebass':(.009,.10),'steelpluck':(.004,.20),'warhorn':(.043,.23),'bowed':(.04,.22)}[kind]
    t=np.arange(int((d+r)*SR),dtype=np.float32)/SR; w=2*np.pi*f*t
    vib=.13*np.sin(2*np.pi*5.1*t)*(1-np.exp(-3*t)); e=env(t,d,a,r)
    if kind in ('strings','spicc'):
        y=np.zeros_like(t)
        for det,ph in [(-.0028,.4),(0,1.5),(.0031,2.7)]:
            z=w*(1+det)+vib+ph
            y+=sum(np.sin(h*z)/h**1.15 for h in range(1,min(9,int(15000/f))+1))/3
        y*=.82+.12*np.sin(2*np.pi*2.1*t)
        if kind=='spicc':y*=.4+.6*np.exp(-t*12)
    elif kind=='warhorn':
        z=w+vib*.42; bloom=.48+.52*(1-np.exp(-t*16))
        y=.85*np.sin(z)+bloom*(.53*np.sin(2*z)+.44*np.sin(3*z)+.26*np.sin(4*z)+.16*np.sin(5*z)+.08*np.sin(7*z))
        y+=.19*np.sin(w*.996+.7)+.16*np.sin(w*1.004+2.1)
        y=np.tanh(y*.86)*1.25
    elif kind=='bowed':
        z=w+vib*.9
        y=sum(np.sin(h*z+.15*h)/h**1.13 for h in range(1,min(8,int(15000/f))+1))*.83+.22*np.sin(w*1.002+1)
    elif kind=='flute':
        z=w+vib*.85
        breath=rng.normal(0,1,len(t)).astype(np.float32)
        breath=sosfilt(butter(2,[1600,6100],fs=SR,btype='bandpass',output='sos'),breath)
        y=.92*np.sin(z)+.17*np.sin(2*z)+.10*np.sin(3*z)+.045*breath*(.4+.6*np.exp(-t*12))
        y*=.91+.09*np.sin(2*np.pi*2.7*t)
    elif kind=='reed':
        z=w+vib*.58
        y=.80*np.sin(z)+.22*np.sin(2*z)+.28*np.sin(3*z)+.10*np.sin(5*z)+.04*np.sin(7*z)+.14*np.sin(w*1.002+1.2)
    elif kind=='pluck':
        y=sum(np.sin(h*w+.12*h)/h**1.04*np.exp(-t*(3.8+1.7*h)) for h in range(1,9))
    elif kind=='bell':
        y=np.sin(w)*np.exp(-t*3)+.23*np.sin(w*2.01)*np.exp(-t*8)+.11*np.sin(w*3.97)*np.exp(-t*12)
    elif kind=='fmlead':
        z=w+vib*.35
        y=.75*np.sin(z+(.55+1.1*np.exp(-t*9))*np.sin(2*z))+.26*np.sin(z)+.19*np.sin(w*.997+1.8)+.12*np.sin(3*z)
    elif kind=='machinebass':
        z=w+.12*np.sin(2*w)
        y=np.tanh(1.2*(.85*np.sin(z)+.45*np.sin(2*z)+(.25+.18*np.exp(-t*12))*np.sin(3*z)+.15*np.sin(5*z)))*(.7+.3*np.exp(-t*7))
    elif kind=='steelpluck':
        y=(.8*np.sin(w+1.2*np.exp(-t*9)*np.sin(3*w))+.23*np.sin(2.003*w)+.10*np.sin(4.02*w))*np.exp(-t*6)
    elif kind=='solarlead':
        z=w+vib*.40; mod=(.62+.36*np.exp(-t*5))*np.sin(2*z)
        y=.78*np.sin(z+mod)+.26*np.sin(2*z)+.12*np.sin(3*z)+.12*np.sin(w*1.003+.6)
    elif kind=='crystal':
        y=(.78*np.sin(w+.70*np.exp(-t*12)*np.sin(2*w))+.20*np.sin(w*2.001)+.12*np.sin(w*3.002))*np.exp(-t*4.8)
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

def rich_note(kind,p,beat,dur,amp,pan=0):
    f=440*2**((p-69)/12); d=dur*BEAT
    a,r={'strings':(.09,.31),'brass':(.055,.20),'bass':(.022,.16),'pulse':(.008,.10),'pad':(.31,.65),'lead':(.035,.24),'choir':(.20,.55),'bell':(.006,.38),'spicc':(.013,.09),'electric':(.012,.11),'horn':(.038,.19),'lowbrass':(.023,.13),'flute':(.060,.24),'reed':(.045,.20),'pluck':(.008,.24),'solarlead':(.028,.18),'crystal':(.004,.20),'fmlead':(.018,.17),'machinebass':(.009,.10),'steelpluck':(.004,.20),'warhorn':(.043,.23),'bowed':(.04,.22),'trumpet':(.023,.16),'trombone':(.036,.19),'cello':(.065,.26),'violin':(.045,.20),'piano':(.004,.40),'guitar':(.006,.10),'clarinet':(.035,.20),'oboe':(.045,.19),'pizz':(.006,.23),'timp_note':(.004,.55),'piccolo':(.028,.14)}[kind]
    t=np.arange(int((d+r)*SR),dtype=np.float32)/SR; w=2*np.pi*f*t
    vib=.13*np.sin(2*np.pi*5.1*t)*(1-np.exp(-3*t)); e=env(t,d,a,r)
    if kind in ('trumpet','trombone'):
        z=w+vib*.62+.045*np.sin(2*np.pi*7*t)
        bright=.38+.62*(1-np.exp(-t*20))
        weights=([1,.70,.65,.48,.34,.21,.13,.09,.05] if kind=='trumpet' else [1,.64,.42,.29,.15,.09,.05])
        y=sum(v*np.sin((i+1)*z+.10*i)*(1 if i==0 else bright) for i,v in enumerate(weights) if (i+1)*f<16000)
        y=np.tanh(y*.72)*1.10
    elif kind in ('cello','violin'):
        y=np.zeros_like(t)
        for det,phase in [(-.003,.6),(.002,2.2),(.000,1.1)]:
            z=w*(1+det)+vib*(1.3 if kind=='violin' else .85)+phase
            for h in range(1,min(13,int(14500/f))+1):
                freq=h*f; center=2600 if kind=='violin' else 680
                body=.70+.45*np.exp(-((freq-center)/(center*.65))**2)
                y+=body*np.sin(h*z+.11*h)/(h**1.16*3)
        y*=.87+.13*np.sin(2*np.pi*2.7*t)
    elif kind=='piano':
        y=sum((1/h**1.22)*np.sin(w*h*np.sqrt(1+.00023*h*h)+.18*h)*np.exp(-t*(1.25+.78*h)) for h in range(1,min(12,int(15000/f))+1))
        y+=.17*np.sin(w*1.0018)*np.exp(-2.6*t)
    elif kind=='guitar':
        y=np.zeros_like(t)
        for h in range(1,min(28,int(12500/f))):
            y+=np.sin(h*(w+vib*.7)+.12*h)*np.sin(np.pi*h*.127)/h**.8*np.exp(-t*(1.8+.42*h**.8))
        y=sosfilt(butter(2,75,fs=SR,btype='highpass',output='sos'),y)
        y=np.tanh(7.5*y); y=np.tanh(2.1*y)
        y=sosfilt(butter(2,4200,fs=SR,output='sos'),y)
    elif kind in ('clarinet','oboe','piccolo'):
        z=w+vib*.83
        if kind=='clarinet': y=.95*np.sin(z)+.46*np.sin(3*z)+.19*np.sin(5*z)+.07*np.sin(7*z)+.09*np.sin(2*z)
        elif kind=='oboe': y=.78*np.sin(z)+.48*np.sin(2*z)+.35*np.sin(3*z)+.19*np.sin(4*z)+.12*np.sin(5*z)
        else: y=.95*np.sin(z)+.17*np.sin(2*z)+.055*np.sin(3*z)
        y*=.90+.10*np.sin(2*np.pi*3.1*t)
    elif kind=='pizz':
        y=sum(np.sin(h*w+.2*h)*np.exp(-t*(6+1.8*h))/h**1.15 for h in range(1,min(10,int(14000/f))+1))
    elif kind=='timp_note':
        y=(.85*np.sin(w)+.34*np.sin(w*1.51)+.17*np.sin(w*2.01)+.10*np.sin(w*2.41))*np.exp(-t*4.7)
    elif kind in ('strings','spicc'):
        y=np.zeros_like(t)
        for det,ph in [(-.0028,.4),(0,1.5),(.0031,2.7)]:
            z=w*(1+det)+vib+ph
            y+=sum(np.sin(h*z)/h**1.15 for h in range(1,min(9,int(15000/f))+1))/3
        y*=.82+.12*np.sin(2*np.pi*2.1*t)
        if kind=='spicc':y*=.4+.6*np.exp(-t*12)
    elif kind=='warhorn':
        z=w+vib*.42; bloom=.48+.52*(1-np.exp(-t*16))
        y=.85*np.sin(z)+bloom*(.53*np.sin(2*z)+.44*np.sin(3*z)+.26*np.sin(4*z)+.16*np.sin(5*z)+.08*np.sin(7*z))
        y+=.19*np.sin(w*.996+.7)+.16*np.sin(w*1.004+2.1)
        y=np.tanh(y*.86)*1.25
    elif kind=='bowed':
        z=w+vib*.9
        y=sum(np.sin(h*z+.15*h)/h**1.13 for h in range(1,min(8,int(15000/f))+1))*.83+.22*np.sin(w*1.002+1)
    elif kind=='flute':
        z=w+vib*.85
        breath=rng.normal(0,1,len(t)).astype(np.float32)
        breath=sosfilt(butter(2,[1600,6100],fs=SR,btype='bandpass',output='sos'),breath)
        y=.92*np.sin(z)+.17*np.sin(2*z)+.10*np.sin(3*z)+.045*breath*(.4+.6*np.exp(-t*12))
        y*=.91+.09*np.sin(2*np.pi*2.7*t)
    elif kind=='reed':
        z=w+vib*.58
        y=.80*np.sin(z)+.22*np.sin(2*z)+.28*np.sin(3*z)+.10*np.sin(5*z)+.04*np.sin(7*z)+.14*np.sin(w*1.002+1.2)
    elif kind=='pluck':
        y=sum(np.sin(h*w+.12*h)/h**1.04*np.exp(-t*(3.8+1.7*h)) for h in range(1,9))
    elif kind=='bell':
        y=np.sin(w)*np.exp(-t*3)+.23*np.sin(w*2.01)*np.exp(-t*8)+.11*np.sin(w*3.97)*np.exp(-t*12)
    elif kind=='fmlead':
        z=w+vib*.35
        y=.75*np.sin(z+(.55+1.1*np.exp(-t*9))*np.sin(2*z))+.26*np.sin(z)+.19*np.sin(w*.997+1.8)+.12*np.sin(3*z)
    elif kind=='machinebass':
        z=w+.12*np.sin(2*w)
        y=np.tanh(1.2*(.85*np.sin(z)+.45*np.sin(2*z)+(.25+.18*np.exp(-t*12))*np.sin(3*z)+.15*np.sin(5*z)))*(.7+.3*np.exp(-t*7))
    elif kind=='steelpluck':
        y=(.8*np.sin(w+1.2*np.exp(-t*9)*np.sin(3*w))+.23*np.sin(2.003*w)+.10*np.sin(4.02*w))*np.exp(-t*6)
    elif kind=='solarlead':
        z=w+vib*.40; mod=(.62+.36*np.exp(-t*5))*np.sin(2*z)
        y=.78*np.sin(z+mod)+.26*np.sin(2*z)+.12*np.sin(3*z)+.12*np.sin(w*1.003+.6)
    elif kind=='crystal':
        y=(.78*np.sin(w+.70*np.exp(-t*12)*np.sin(2*w))+.20*np.sin(w*2.001)+.12*np.sin(w*3.002))*np.exp(-t*4.8)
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
PALETTE=('clarinet', 'cello', 'oboe', 'crystal', 'guitar', 'guitar', 'fmlead')
ARPS=[0.5, 1.75, 3.25]
RHYTHM=[0.5, 1.75, 3.25]
HIGH=12

def expanded(bar,root,chord,phrase,quiet,st):
    reply,low,solo,pluck,drive,climax,top=PALETTE
    b=bar*4; block=bar//8; j=bar%8; pitches=sorted(set(chord))
    def n(kind,p,off,d,amp,pan=0):rich_note(kind,p,b+off,d,amp*st,pan)
    # Independent moving cello/violin inner voice, sparse in introduction.
    if block not in (0,7) or j%2==0:
        for off,p,d in [(0,pitches[0]-12,1.42),(1.5,pitches[1]-12,.85),(2.5,pitches[-1]-12,1.24)]:n(low,p,off,d,.061 if not quiet else .087,-.44)
    if block in (0,1,3,4,7) or quiet:
        for i,off in enumerate(ARPS):n(pluck,pitches[(i+j)%len(pitches)]+HIGH,off,.26 if not quiet else .52,.045 if not quiet else .075,.58 if i%2 else -.50)
    # Contramelodic response and differentiated rhythmic figures.
    if not quiet and block in (1,2,3,5,6) and j%2==1:
        for off,p,d in [(2.52,pitches[1]+12,.19),(2.82,pitches[2]+12,.24),(3.24,pitches[-1]+12,.55)]:n(reply,p,off,d,.068,.45)
    if not quiet and block in (2,3,5,6):
        rr=root if root>=38 else root+12
        for i,off in enumerate(RHYTHM):
            p=rr if i%3!=2 else rr+12
            if drive=='guitar':
                # Power-chord voicing on opposite stereo sides, shortened attacks.
                n(drive,p,off,.25,.105 if block==6 else .085,-.82); n(drive,p+7,off+.012,.24,.077,.82)
            else:n(drive,p+12,off,.32,.067,.62 if i%2 else -.62)
    if quiet:
        for off,p,d in [(.22,pitches[-1]+12,.65),(1.25,pitches[1]+12,.75),(2.35,pitches[2]+12,1.13)]:n(solo,p,off,d,.092,.32)
    if block==6:
        for off,p,d in phrase:n(climax,p,off+.012,d*.94,.10,.21)
        if j%2==0:
            for off,p,d in [(0,pitches[1]+12,.28),(1,pitches[2]+12,.28),(2,pitches[-1]+12,.66)]:n(top,p,off,d,.06,-.51)
        if j in (0,4,7):n('timp_note',root,0,.65,.105,-.12)

_base_note=note
def note(kind,p,beat,dur,amp,pan=0):
    gain={'pad':.76,'strings':.88,'pulse':.77,'spicc':.86,'choir':.9}.get(kind,1.0)
    _base_note(kind,p,beat,dur,amp*gain,pan)

def drum(kind,beat,amp,pan=0):
    dur={'kick':.57,'taiko':.80,'snare':.32,'hat':.12,'crash':2.2,'riser':1.8,'field':.27,'timpani':.95,'steel':.42,'piston':.22}[kind]
    t=np.arange(int(dur*SR),dtype=np.float32)/SR; noise=rng.normal(0,1,len(t)).astype(np.float32)
    if kind in ('kick','taiko'):
        low=47 if kind=='kick' else 72; ph=2*np.pi*(low*t+75*(1-np.exp(-t*22))/22)
        y=(np.sin(ph)+.28*np.sin(ph*1.63))*np.exp(-t*(8 if kind=='kick' else 5.7))+.20*noise*np.exp(-t*60)
    elif kind=='steel':
        y=sum(a*np.sin(2*np.pi*f*t)*np.exp(-t*r) for a,f,r in [(.42,317,13),(.30,557,19),(.23,941,26),(.14,1553,35),(.08,2311,48)])
        y+=.26*sosfilt(butter(2,[1700,6200],fs=SR,btype='bandpass',output='sos'),noise)*np.exp(-t*42)
    elif kind=='piston':
        y=.4*sosfilt(butter(2,[550,3500],fs=SR,btype='bandpass',output='sos'),noise)*np.exp(-t*31)+.50*np.sin(2*np.pi*(124*t+45*(1-np.exp(-t*30))/30))*np.exp(-t*28)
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

# Orden Onix: B harmonic minor, signature F# D C# B A# B.
CH={'Bm':(35,[54,59,62,66]),'G':(43,[55,59,62,67]),'Em':(40,[55,59,64,67]),'F#7':(42,[54,58,61,64]),'D':(38,[54,57,62,66]),'A':(45,[57,61,64,69]),'C#dim':(37,[55,58,61,64])}
A=['Bm','G','Em','F#7','Bm','D','C#dim','F#7']
B=['Bm','Em','G','F#7','Bm','G','Em','F#7']
C=['D','A','Bm','G','Em','Bm','C#dim','F#7']
D=['Bm','G','D','A','Em','G','F#7','Bm']
H=[[78,74,73,71,70,71],[74,71,67,69,71,74],[76,79,78,76,74,71],[70,73,76,75,73,70],[78,74,73,71,73,74],[81,78,76,74,73,69],[76,73,70,67,70,73],[73,70,66,70,73,70]]
H=[list(zip([0,.75,1.25,2.25,2.75,3.25],ns,[.52,.20,.55,.32,.21,.61])) for ns in H]
T=[[71,71,74,78,76,73],[76,74,71,67,71,74],[79,78,74,71,74,78],[76,73,70,66,70,73],[83,78,74,71,73,74],[79,74,71,67,71,74],[76,79,83,79,76,74],[73,76,78,76,73,70]]
T=[list(zip([0,.5,1.25,2,2.75,3.5],ns,[.34,.54,.46,.55,.47,.32])) for ns in T]
L=[[78,76,74,69],[73,76,81,76],[78,74,73,71],[74,71,67,71],[76,79,78,76],[74,78,83,78],[76,73,70,67],[70,73,76,73]]
L=[list(zip([0,1.25,2.25,3.25],ns,[1.05,.82,.78,.6])) for ns in L]
F=[H[0],H[1],[(0,81,.75),(1,78,.4),(1.5,74,.4),(2,76,.7),(3,78,.7)],[(0,81,.75),(1,76,.4),(1.5,73,.4),(2,76,.7),(3,73,.7)],H[2],[(0,79,.75),(1,83,.4),(1.5,81,.4),(2,79,.7),(3,74,.7)],H[3],[(0,78,.68),(1,74,.4),(1.5,73,.4),(2,71,1.68)]]
sections=[(A,'signal',.72),(A,'infiltration',.93),(B,'intercept',1.0),(A,'infiltration',.96),(C,'revelation',.64),(B,'intercept',1.02),(D,'black_standard',1.08),(A,'signal',.76)]
bar=0
for prog,mode,st in sections:
    for j,key in enumerate(prog):
        root,chord=CH[key]; b=bar*4
        quiet=mode=='revelation'; stealth=mode=='signal'; combat=mode=='intercept'; full=mode=='black_standard'
        for i,p in enumerate(chord):
            note('pad',p,b+.017*i,3.8,.036*st,-.72+i*.47)
            if not stealth:note('strings',p,b+.03*i,3.70,.024*st,.64-i*.42)
            if full:note('choir',p,b+.05,3.62,.018*st,-.6+i*.4)
        if quiet:note('bass',root,b,3.76,.105,-.02)
        else:
            for off,p,d,v in [(0,root,.48,1),(.75,root,.30,.56),(1.5,root+12,.29,.55),(2,root,.65,.91),(3,root+7,.25,.70),(3.5,root,.26,.78)]:note('machinebass',p,b+off,d,.122*st*v,-.04)
            for off in [.25,1.75,2.5,3.75]:note('steelpluck',chord[int(off*4)%4]+12,b+off,.18,.040*st,-.55 if off<2 else .55)
        if quiet:
            for i,p in enumerate([chord[0],chord[2],chord[1],chord[3],chord[2],chord[1],chord[0],chord[3]]):note('pluck',p+12,b+i*.5,.40,.047,-.53 if i%2 else .53)
        elif not stealth:
            for i in range(8):note('spicc',chord[[0,2,0,1,3,1,0,2][i]],b+i*.5,.24,.041*st*(1 if i%2==0 else .65),-.48 if i%2 else .48)
        phrase=L[j] if quiet else T[j] if combat else F[j] if full else H[j]
        for off,p,d in phrase:
            if stealth:
                note('fmlead',p-12,b+off,d,.162*st,-.04)
                note('steelpluck',p,b+off+.012,d*.75,.052*st,.32)
            elif quiet:
                note('reed',p,b+off,d,.175*st,.02)
                note('bowed',p-12,b+off+.025,d*.91,.058*st,-.30)
            else:
                note('horn' if full else 'fmlead',p,b+off,d,.175*st,.01)
                note('lowbrass' if combat or full else 'reed',p-12,b+off+.018,d*.86,.068*st,-.30)
                if full:note('fmlead',p,b+off+.025,d*.91,.053*st,.35)
                if combat:note('strings',p,b+off+.013,d*.85,.036*st,.43)
        if j%2==1:
            for off,p in [(1.82,chord[1]+24),(2.08,chord[2]+24),(3.80,chord[0]+24)]:note('bell',p,b+off,.13,.030*st,.67)
        if quiet:
            drum('timpani',b,.051,-.24)
            if j>=4:drum('field',b+3,.047,.13)
        else:
            for off,v in [(0,1),(1.5,.55),(2.75,.8)]:drum('kick',b+off,.145*st*v)
            for off,v in [(1,.94),(2.5,.45),(3,1)]:drum('field',b+off,.115*st*v,.16)
            if not stealth:
                for off,v in [(0,1),(2,.77)]:drum('taiko',b+off,.105*st*v,-.24)
                for off in [1,3]:drum('snare',b+off,.072*st,-.13)
            for off in [.5,1.25,2,3.5]:drum('hat',b+off,.025*st,.45)
            if combat or full:
                for off in [.75,2.25,3.5]:drum('piston',b+off,.056*st,-.43)
                drum('timpani',b,.079*st,-.33)
            if j%4==3:
                for off,v in [(3,.35),(3.25,.50),(3.5,.72),(3.75,.91)]:drum('field',b+off,.088*st*v,-.18)
            if j==0 and full:drum('crash',b,.063*st,.32)
        expanded(bar,root,chord,phrase,quiet,st)
        bar+=1
assert bar==BARS
for c in range(2):
    rt=np.arange(int(1.35*SR))/SR
    ir=rng.normal(0,1,len(rt)).astype(np.float32)*np.exp(-rt*5.8)
    ir[:int(.026*SR)]=0
    ir=sosfilt(butter(2,4700,fs=SR,output='sos'),ir).astype(np.float32)
    ir*=.085/np.sqrt(np.sum(ir**2))
    for delay,gain in [(.042,.09),(.086,.055),(.139,.028)]:ir[int((delay+c*.011)*SR)]+=gain
    mix[:,c]+=fftconvolve(mix[:,c],ir,mode='full')[:N].astype(np.float32)
mix=sosfilt(butter(2,28,fs=SR,btype='highpass',output='sos'),mix,axis=0).astype(np.float32)
mix[:N-BODY]+=mix[BODY:];mix=mix[:BODY].copy()
n=96; edge=(mix[0]+mix[-1])/2
mix[:n]=edge+(mix[:n]-edge)*np.linspace(0,1,n)[:,None]
mix[-n:]=edge+(mix[-n:]-edge)*np.linspace(1,0,n)[:,None]
mix=np.tanh(mix*1.10);mix*=.83/np.max(np.abs(mix))
assert np.isfinite(mix).all()
print(f'bars={BARS} duration={len(mix)/SR:.3f} peak={np.max(np.abs(mix)):.6f} rms={np.sqrt(np.mean(mix**2)):.6f} seam={np.max(np.abs(mix[0]-mix[-1])):.8f}')
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
