"""TARVOKA — Colmillo de fuego V1. Original faction score, no samples.
Render: python compose_violeta.py output.wav (numpy, scipy). 64 bars, seamless loop.
"""
import sys
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; BPM=116; BEAT=60/BPM; BARS=64
rng=np.random.default_rng(742019)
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
PALETTE=('trombone', 'cello', 'oboe', 'pluck', 'guitar', 'guitar', 'trumpet')
ARPS=[0, 0.6666666666666666, 1.3333333333333333, 2, 2.6666666666666665, 3.3333333333333335]
RHYTHM=[0, 0.6666666666666666, 1.3333333333333333, 2, 2.6666666666666665, 3.3333333333333335]
HIGH=0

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

# D minor, Phrygian colour (Eb), major dominant A. 12/8 feel: four dotted beats per bar.
CH={'Dm':(38,[53,57,62,65]),'Eb':(39,[55,58,63,67]),'Bb':(34,[53,58,62,65]),'Gm':(43,[55,58,62,67]),'A':(45,[52,57,61,64]),'C':(36,[52,55,60,64]),'F':(41,[53,57,60,65])}
A=['Dm','Eb','Dm','A','Bb','Gm','Eb','A']
B=['Gm','Bb','Dm','A','Gm','Eb','Bb','A']
C=['Bb','F','Gm','Dm','Eb','Bb','Gm','A']
D=['Dm','Eb','Bb','A','Gm','Eb','A','Dm']
# A short war-horn call: D D F Eb A, with an answering phrase and varied cadences.
HOOK_NOTES=[[74,74,77,75,69],[75,79,77,75,70],[74,74,77,81,79],[76,73,76,69,73],[77,77,82,81,77],[79,77,74,70,74],[75,79,82,79,75],[76,73,69,73,76]]
HOOK=[list(zip([0,2/3,1,2,8/3],ns,[.49,.24,.85,.48,1.0])) for ns in HOOK_NOTES]
DRIVE_NOTES=[[67,74,79,77,74,70],[70,77,82,81,77,74],[69,74,77,81,79,77],[73,76,81,85,81,76],[79,77,74,70,74,79],[75,79,82,87,82,79],[77,74,70,77,81,82],[81,76,73,69,73,76]]
DRIVE=[list(zip([0,1/3,1,5/3,2,3],ns,[.25,.55,.5,.25,.8,.75])) for ns in DRIVE_NOTES]
LYRIC_NOTES=[[77,74,70],[81,77,72],[79,74,70],[77,81,74],[79,75,70],[77,74,82],[79,77,74],[76,73,69]]
LYRIC=[list(zip([0,4/3,8/3],ns,[1.15,1.15,1.14])) for ns in LYRIC_NOTES]
sections=[(8,A,'call',.79),(16,A,'march',.97),(8,B,'charge',1.05),(8,C,'oath',.65),(8,A,'rally',1.0),(8,D,'climax',1.1),(8,A,'return',.79)]
bar=0
for count,prog,mode,st in sections:
    for j in range(count):
        k=j%8; root,chord=CH[prog[k]]; b=bar*4
        quiet=mode=='oath'; light=mode in ('call','return')
        for i,p in enumerate(chord):
            note('pad' if light else 'strings',p,b+.022*i,3.75,.036*st,-.7+i*.45)
            if mode in ('oath','climax'):note('choir',p,b,3.72,.032*st,.63-i*.4)
        if quiet:
            note('bass',root,b,3.7,.085,-.05)
            for i,off in enumerate([0,2/3,4/3,2,8/3,10/3]):note('pluck',chord[[0,2,1,3,2,1][i]]+12,b+off,.46,.042*st,(-1)**i*.49)
        else:
            for off,p,d,v in [(0,root,.63,1),(2/3,root+12,.24,.55),(1,root,.54,.83),(5/3,root+7,.24,.62),(2,root,.62,1),(8/3,root+12,.24,.6),(3,root+7,.56,.86),(11/3,root,.23,.65)]:
                note('bass',p,b+off,d,.145*st*v,-.04)
            for i in range(12):
                off=i/3
                note('spicc',chord[[0,2,1,0,3,2,0,2,1,3,2,1][i]],b+off,.20,.055*st*(1 if i%3==0 else .64),-.45 if i%2 else .42)
            if not light:
                for i,p in enumerate(chord[:3]):
                    for off in (0,2,3+2/3):note('lowbrass',p-12,b+off,.23,.039*st,-.58+i*.5)
        phrase=LYRIC[k] if quiet else DRIVE[k] if mode=='charge' else HOOK[k]
        if mode=='climax' and k==7:phrase=[(0,81,.55),(2/3,77,.25),(1,74,.8),(2,77,.55),(8/3,74,1.12)]
        for off,p,d in phrase:
            note('bowed' if quiet else 'warhorn',p,b+off,d,.19*st,.03)
            note('horn' if quiet else 'lowbrass',p-12,b+off+.016,d*.95,.064*st,-.28)
            if not quiet:note('brass',p,b+off+.021,d*.88,.054*st,.34)
            if mode=='climax':note('strings',p+12,b+off+.025,d*.90,.045*st,-.47)
            if mode=='rally':note('bowed',p,b+off+.02,d*.91,.041*st,-.44)
        if not quiet:
            for off,v in [(0,1),(2/3,.53),(1+2/3,.65),(2,1),(3,.76),(3+2/3,.54)]:drum('taiko',b+off,.19*st*v,-.23 if off<2 else .23)
            for off,v in [(0,1),(2,1),(3,.65)]:drum('kick',b+off,.125*st*v)
            for off,v in [(1,.95),(1+1/3,.34),(2+2/3,.45),(3,1),(3+1/3,.48)]:drum('field',b+off,.10*st*v,-.2)
            for off in (1,3):drum('snare',b+off,.075*st,.11)
            for off in (1/3,4/3,7/3,10/3):drum('hat',b+off,.018*st,.42)
            if not light:drum('timpani',b,.105*st,-.15);drum('timpani',b+2,.085*st,.15)
            if j%4==3:
                for off,v in [(3,.45),(3+1/6,.52),(3+1/3,.68),(3+.5,.79),(3+2/3,1)]:drum('field',b+off,.085*st*v,-.24)
            if j%8==0 and not light:drum('crash',b,.077*st,.39)
        else:
            drum('timpani',b,.063,-.18)
            if j>=4:
                for off in (1,3):drum('field',b+off,.045,-.25)
        expanded(bar,root,chord,phrase,quiet,st)
        bar+=1
assert bar==BARS
# Stereo algorithmic room, cyclic release, no recorded samples.
for c in range(2):
    rt=np.arange(int(1.15*SR))/SR
    ir=rng.normal(0,1,len(rt)).astype(np.float32)*np.exp(-rt*6.2)
    ir[:int(.021*SR)]=0
    ir=sosfilt(butter(2,5500,fs=SR,output='sos'),ir).astype(np.float32)
    ir*=.09/np.sqrt(np.sum(ir**2))
    for delay,gain in [(0.033,.10),(0.071,.07),(0.119,.04)]:ir[int((delay+c*.008)*SR)]+=gain
    mix[:,c]+=fftconvolve(mix[:,c],ir,mode='full')[:N].astype(np.float32)
mix=sosfilt(butter(2,28,fs=SR,btype='highpass',output='sos'),mix,axis=0).astype(np.float32)
mix[:N-BODY]+=mix[BODY:];mix=mix[:BODY].copy()
n=96; edge=(mix[0]+mix[-1])/2
mix[:n]=edge+(mix[:n]-edge)*np.linspace(0,1,n)[:,None]
mix[-n:]=edge+(mix[-n:]-edge)*np.linspace(1,0,n)[:,None]
mix=np.tanh(mix*1.12);mix*=.85/np.max(np.abs(mix))
assert np.isfinite(mix).all()
print(f"bars={BARS} duration={len(mix)/SR:.3f} peak={np.max(np.abs(mix)):.6f} rms={np.sqrt(np.mean(mix**2)):.6f} seam={np.max(np.abs(mix[0]-mix[-1])):.8f}")
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
