"""Muralla de hierro V1: original defensive siege theme. Render: python compose.py output.wav."""
import sys
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; BPM=112; BEAT=60/BPM; BARS=64
rng=np.random.default_rng(821604)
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
        z=w+.025*np.sin(2*np.pi*5*t)
        y=sum(np.sin(h*z+.24*h)*np.exp(-t*(4.6+.8*h))/h**.89 for h in range(1,min(12,int(14000/f))+1))
        y=np.tanh(y*2.5)*(.72+.28*np.exp(-15*t))
        y=sosfilt(butter(2,3200,fs=SR,output='sos'),y)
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


from functools import lru_cache
from scipy.signal import iirpeak,lfilter
def filt(x,f,typ='lowpass'):
 return sosfilt(butter(2,f,btype=typ,fs=SR,output='sos'),x)
def res(x,f,q):
 b,a=iirpeak(f,q,fs=SR);return lfilter(b,a,x)
def envelope(t,d,attack,release):
 return np.minimum(t/attack,1)*np.clip((d+release-t)/release,0,1)**1.6
def freq(n):return 440*2**((n-69)/12)
def string(n,t,variant,muted=False,lead=False):
 # Picked string modal synthesis, inharmonic partials, pick-position nulls, fret vibrato.
 f=freq(n)*(1+variant*.0017); bend=(.012*np.sin(2*np.pi*5.6*t)*np.clip((t-.09)*5,0,1)+.009*np.exp(-t*35)) if lead else .003*np.exp(-t*55)
 phase=2*np.pi*f*np.cumsum(1+bend)/SR
 y=np.zeros_like(t); pick=.125+variant*.012
 for h in range(1,min(46,int(10500/f))):
  damp=(13+1.0*h**.75) if muted else (1.3+.29*h**.8)
  y+=np.sin(h*phase*(1+0.000018*h*h)+variant*.15*h)*np.sin(np.pi*h*pick)/h**.76*np.exp(-t*damp)
 return y

def amp(x,lead=False):
 # Distort the complete chord through a nonlinear preamp, then shape cabinet resonances.
 x=filt(x,75,'highpass');x=filt(x,6200)
 x=np.tanh(7.8*x);x=np.tanh(2.3*(x+.15*res(x,850,1.1)))
 x=filt(x,5000 if lead else 4300);x=filt(x,90,'highpass')
 x=.75*x+.23*res(x,1450 if lead else 1050,1.1)+.14*res(x,2550,1.8)
 return x
@lru_cache(maxsize=512)
def guitar(n,dur,kind,variant):
 d=dur*BEAT; lead=kind=='lead'; muted=kind=='mute';rel=.025 if muted else .105 if lead else .065
 t=np.arange(round((d+rel)*SR))/SR
 x=string(n,t,variant,muted,lead)
 if not lead and kind!='single':
  x+=.82*string(n+7,np.maximum(t-.0025,0),variant+.3,muted)
  if not muted:x+=.34*string(n+12,np.maximum(t-.004,0),variant-.2,False)
 x+=.10*np.sin(2*np.pi*2600*t)*np.exp(-t*180)
 x=amp(x,lead);x*=envelope(t,d,.0025,rel)
 if muted:x*=np.exp(-t*8)
 return (x/max(.65,np.max(np.abs(x)))).astype(np.float32)

# C minor; C G Ab G / Eb F G is the original defensive leitmotif.
CH={'Cm':(36,[55,60,63,67]),'Ab':(44,[56,60,63,68]),'Eb':(39,[55,58,63,67]),'Bb':(46,[53,58,62,65]),'Fm':(41,[53,60,65,68]),'G7':(43,[55,59,62,65]),'Db':(37,[53,56,61,65])}
A=['Cm','Ab','Fm','G7','Cm','Eb','Ab','G7']; B=['Cm','Cm','Db','G7','Ab','Fm','Cm','G7']; C=['Eb','Bb','Cm','Ab','Eb','Fm','Ab','G7']; D=['Cm','Fm','Ab','G7','Cm','Db','G7','Cm']
H=[[(0,72,.85),(1,67,.60),(1.75,68,.45),(2.5,67,1.25)],[(0,63,.85),(1,65,.60),(1.75,67,1.85)],[(0,65,.65),(.75,68,.4),(1.25,72,.65),(2.25,70,1.35)],[(0,67,.65),(1,65,.65),(2,62,.65),(3,59,.7)],[(0,72,.85),(1,67,.60),(1.75,68,.45),(2.5,75,1.25)],[(0,70,.65),(.75,67,.4),(1.5,63,.65),(2.5,67,1.2)],[(0,68,.65),(1,72,.65),(2,75,.65),(3,72,.72)],[(0,71,.8),(1,67,.6),(2,65,.6),(3,62,.7)]]
T=[[67,67,72,70,67],[63,67,72,75,72],[65,68,73,77,73],[71,67,65,62,59],[68,72,75,80,75],[65,68,72,77,75],[72,70,67,63,67],[71,74,77,74,71]]
T=[list(zip([0,.75,1.5,2.5,3.25],x,[.56,.48,.7,.55,.6])) for x in T]
L=[[67,70,75],[65,70,74],[67,63,72],[68,67,63],[75,70,67],[72,68,65],[68,72,75],[74,71,67]]
L=[list(zip([0,1.5,2.5],x,[1.28,.72,1.2])) for x in L]
S=[[72,75,79,77,75,72],[77,80,84,80,77,72],[75,80,84,87,84,80],[74,77,83,79,77,71],[72,75,79,84,79,75],[73,77,80,85,80,77],[74,77,79,83,79,74],[79,75,72,67,72,72]]
S=[list(zip([0,.5,1,1.75,2.5,3.25],x,[.4,.4,.62,.62,.62,.66])) for x in S]
sections=[(A,H,'watch',.73),(A,H,'hold',.91),(B,T,'siege',1.04),(C,L,'resolve',.63),(D,S,'counter',1.0),(A,H,'hold',.98),(B,T,'siege',1.07),(A,H,'final',1.08)]
bar=0
for prog,phrases,mode,st in sections:
 for j,key in enumerate(prog):
  root,ch=CH[key]; b=bar*4; quiet=mode=='resolve'; intro=mode=='watch'; heavy=mode in ('siege','counter','final'); solo=mode=='counter'
  for i,p in enumerate(ch):
   note('strings',p,b+.014*i,3.7,.030*st,-.62+i*.4);note('cello',p-12,b+.019*i,3.66,.019*st,.42-i*.26)
   if mode=='final':note('choir',p,b+.02*i,3.6,.022*st,-.35+i*.24)
  if quiet:
   note('bass',root,b,3.6,.105,0)
   for k in range(8):note('pizz',ch[[0,2,1,3,1,2,3,2][k]]+12,b+k*.5,.36,.057,-.44 if k%2 else .44)
   note('cello',root+12,b,1.75,.10,-.32);note('cello',root+19,b+2,1.55,.084,-.32)
  else:
   for off,d,v in [(0,.69,1),(1,.44,.68),(1.75,.19,.66),(2,.69,.94),(3,.45,.72),(3.75,.18,.6)]:note('bass',root if off!=3 else root+7,b+off,d,.13*st*v,0)
   for k in range(8):note('spicc',ch[[0,1,2,0,1,3,2,0][k]],b+k*.5,.31,.047*st*(1 if k%2==0 else .65),-.5 if k%2 else .5)
  if not quiet and not intro:
   riff=[(0,root,.68,'power'),(1,root,.18,'mute'),(1.25,root,.18,'mute'),(1.5,root,.35,'mute'),(2,root,.68,'power'),(3,root,.18,'mute'),(3.25,root,.18,'mute'),(3.5,root+7,.4,'power')] if heavy else [(0,root,1.3,'power'),(2,root,.68,'power'),(3,root,.62,'mute')]
   for off,p,d,k in riff:
    for v,pan,delay in [(-1,-.87,0),(1,.87,.009)]:place(guitar(p,d,k,v),b+off+delay,(.125 if heavy else .082)*st*(.8 if solo else 1),pan)
  if intro and j<4:
   for off,idx in [(0,0),(1.5,2),(2.5,1),(3.5,3)]:note('bell',ch[idx]+12,b+off,.36,.040,-.45)
  for off,p,d in phrases[j]:
   if solo:
    place(guitar(p,d,'lead',0),b+off,.207,-.05);note('violin',p,b+off+.02,d,.071*st,.48)
   elif quiet:
    note('clarinet',p,b+off,d,.132*st,.13);note('violin',p,b+off+.014,d,.075*st,-.48)
   else:
    note('horn',p,b+off,d,.137*st,-.05);note('trumpet',p,b+off+.01,d*.94,.085*st,.32)
    if heavy:note('trombone',p-12,b+off+.015,d*.91,.071*st,-.32)
    if mode=='final':place(guitar(p,d,'lead',1),b+off+.018,.105,.14)
   if not quiet and not solo:note('violin',p+12,b+off+.018,d*.88,.033*st,-.48)
  if j%2==1:
   for off,idx in [(1.5,1),(2.25,2),(3.25,0)]:note('oboe' if quiet or intro else 'piccolo',ch[idx]+(12 if quiet or intro else 24),b+off,.32,.043*st,.65)
  if quiet or intro:
   for off in [0,2]:note('timp_note',root,b+off,.55,.075*st,-.2)
   if j>=4:drum('field',b+3,.078*st,.18)
  else:
   for off,v in [(0,1),(1.5,.6),(2,.9),(3.5,.65)]+([(1.75,.56),(3.75,.56)] if heavy else []):drum('kick',b+off,.20*st*v)
   for off in [1,3]:drum('snare',b+off,.16*st,-.12)
   for off,v in [(1,.8),(2.75,.48),(3,1)]:drum('field',b+off,.11*st*v,.2)
   for off in [0,2.5]:drum('taiko',b+off,.16*st,-.28)
   for k in range(8):drum('hat',b+k*.5,.032*st*(1 if k%2==0 else .65),.4)
   if j==0:drum('crash',b,.10*st,.28)
   if j%4==3:
    for k in range(4):drum('field',b+3+k*.25,.09*st*(.5+.15*k),-.23+k*.12)
  bar+=1
assert bar==BARS
for c in range(2):
 rt=np.arange(int(1.4*SR))/SR;ir=rng.normal(0,1,len(rt)).astype(np.float32)*np.exp(-rt*5.8)
 ir[:int(.026*SR)]=0;ir=sosfilt(butter(2,4700,fs=SR,output='sos'),ir).astype(np.float32);ir*=.075/np.sqrt(np.sum(ir**2))
 for delay,gain in [(.043,.075),(.091,.04),(.14,.022)]:ir[int((delay+c*.011)*SR)]+=gain
 mix[:,c]+=fftconvolve(mix[:,c],ir,mode='full')[:N].astype(np.float32)
mix=sosfilt(butter(2,30,fs=SR,btype='highpass',output='sos'),mix,axis=0).astype(np.float32);mix[:N-BODY]+=mix[BODY:];mix=mix[:BODY].copy()
n=176;edge=(mix[0]+mix[-1])/2;mix[:n]=edge+(mix[:n]-edge)*np.linspace(0,1,n)[:,None];mix[-n:]=edge+(mix[-n:]-edge)*np.linspace(1,0,n)[:,None]
mix=np.tanh(mix*1.08);mix*=.82/np.max(np.abs(mix));assert np.isfinite(mix).all()
print('bars',BARS,'duration',len(mix)/SR,'peak',np.max(np.abs(mix)),'rms',np.sqrt(np.mean(mix**2)),'seam',np.max(np.abs(mix[0]-mix[-1])))
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
