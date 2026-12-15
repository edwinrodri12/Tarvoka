"""Tormenta de acero V1 — original decisive land battle theme. No samples.
Render: python compose.py output.wav (numpy, scipy)."""
import sys
import numpy as np
from scipy.signal import butter,sosfilt,iirpeak,lfilter
from scipy.io.wavfile import write
from functools import lru_cache
SR=44100; BPM=150; B=60/BPM; N=round(80*4*B*SR)
rng=np.random.default_rng(1307621)
buses={k:np.zeros((N,2),np.float32) for k in ['rhythm','lead','bass','drums','orchestra']}
def filt(x,f,typ='lowpass'):
 return sosfilt(butter(2,f,btype=typ,fs=SR,output='sos'),x)
def res(x,f,q):
 b,a=iirpeak(f,q,fs=SR);return lfilter(b,a,x)
def place(bus,y,beat,vol,pan=0):
 pos=round(beat*B*SR)%N; y=np.asarray(y,np.float32)*vol; st=y[:,None]*np.sqrt(np.array([(1-pan)/2,(1+pan)/2],np.float32));k=min(N-pos,len(y)); buses[bus][pos:pos+k]+=st[:k];buses[bus][:len(y)-k]+=st[k:]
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
 d=dur*B; lead=kind=='lead'; muted=kind=='mute';rel=.025 if muted else .105 if lead else .065
 t=np.arange(round((d+rel)*SR))/SR
 x=string(n,t,variant,muted,lead)
 if not lead and kind!='single':
  x+=.82*string(n+7,np.maximum(t-.0025,0),variant+.3,muted)
  if not muted:x+=.34*string(n+12,np.maximum(t-.004,0),variant-.2,False)
 x+=.10*np.sin(2*np.pi*2600*t)*np.exp(-t*180)
 x=amp(x,lead);x*=envelope(t,d,.0025,rel)
 if muted:x*=np.exp(-t*8)
 return (x/max(.65,np.max(np.abs(x)))).astype(np.float32)
@lru_cache(maxsize=256)
def bass(n,dur):
 d=dur*B;t=np.arange(round((d+.045)*SR))/SR;w=2*np.pi*freq(n)*t
 x=np.tanh(1.5*(np.sin(w)+.45*np.sin(2*w)+.22*np.sin(3*w)+.13*np.sin(5*w)))*envelope(t,d,.003,.045)
 return x.astype(np.float32)
def drum(kind,b,v,p=0):
 d={'kick':.21,'snare':.28,'hat':.1,'ride':.38,'crash':1.3,'tom':.31}[kind];t=np.arange(round(d*SR))/SR;z=rng.normal(size=len(t))
 if kind=='kick':x=np.sin(2*np.pi*(53*t+100*(1-np.exp(-t*48))/48))*np.exp(-t*21)+.23*filt(z,2000,'highpass')*np.exp(-t*120)
 elif kind=='snare':x=.8*filt(z,[700,10000],'bandpass')*np.exp(-t*18)+.38*np.sin(2*np.pi*187*t)*np.exp(-t*27)
 elif kind=='tom':x=np.sin(2*np.pi*(93*t+50*(1-np.exp(-t*25))/25))*np.exp(-t*13)+.16*z*np.exp(-t*60)
 else:x=filt(z,5800,'highpass')*np.exp(-t*{'hat':49,'ride':9,'crash':3.6}[kind])
 x*=np.minimum(t/.001,1)*np.clip((d-t)/.012,0,1);place('drums',x,b,v,p)
def chord(n,b,d,kind,v):
 for variant,p,delay in [(-1,-.89,0),(1,.89,.009)]:place('rhythm',guitar(n,d,kind,variant),b+delay,v,p)
 place('bass',bass(n-12 if n>=40 else n,d),b,v*.67)
# Original 8-bar motif in F# minor, MIDI pitch, beat offset, duration.
H=[[(0,66,.68),(.75,69,.20),(1,73,.68),(1.75,71,.2),(2,74,1.3),(3.5,73,.43)],[(0,69,.7),(.75,71,.2),(1,73,.9),(2,76,.9),(3,74,.45),(3.5,73,.45)],[(0,71,.95),(1,74,.45),(1.5,78,.45),(2,76,.9),(3,74,.9)],[(0,73,.7),(.75,71,.2),(1,68,.9),(2,69,.45),(2.5,68,.45),(3,66,.9)],[(0,66,.45),(.5,69,.45),(1,73,.9),(2,78,.9),(3,76,.9)],[(0,74,.7),(.75,73,.2),(1,69,.9),(2,71,.45),(2.5,73,.45),(3,76,.9)],[(0,78,.9),(1,76,.45),(1.5,74,.45),(2,71,.9),(3,74,.9)],[(0,73,.9),(1,71,.45),(1.5,68,.45),(2,65,.9),(3,68,.9)]]
C=[(42,[54,57,61]),(38,[50,54,57]),(47,[59,62,66]),(37,[49,53,56]),(42,[54,57,61]),(38,[50,54,57]),(40,[52,56,59]),(37,[49,53,56])]
Q=[(38,[50,54,57]),(45,[57,61,64]),(40,[52,56,59]),(42,[54,57,61]),(47,[59,62,66]),(38,[50,54,57]),(40,[52,56,59]),(37,[49,53,56])]
@lru_cache(maxsize=512)
def orch(kind,n,dur):
 d=dur*B; rel=.22 if kind!='bell' else .38; t=np.arange(round((d+rel)*SR))/SR; w=2*np.pi*freq(n)*t; z=w+.09*np.sin(2*np.pi*5.3*t)*np.minimum(t*3,1)
 if kind=='strings':
  y=sum(np.sin(h*z*(1+det)+ph*h)/h**1.22 for h in range(1,min(10,int(12000/freq(n)))) for det,ph in [(-.0025,.8),(.0027,1.7)])/2; a=.075
 elif kind=='brass':
  y=np.tanh(.7*sum(v*np.sin(h*z+.13*h) for h,v in enumerate([0,1,.63,.48,.29,.15,.10]) if h));a=.035
 elif kind=='reed':
  y=.9*np.sin(z)+.27*np.sin(3*z)+.14*np.sin(5*z)+.11*np.sin(2*z);a=.06
 elif kind=='choir':
  y=.8*np.sin(z)+.26*np.sin(2*z)+.17*np.sin(3*z)+.15*np.sin(5*z)+.1*np.sin(w*1.003);a=.19
 else:
  y=(np.sin(w)+.29*np.sin(w*2.01)+.11*np.sin(w*3.97))*np.exp(-t*4);a=.004
 return (y*envelope(t,d,a,rel)).astype(np.float32)
def o(k,n,b,d,v,p):place('orchestra',orch(k,n,d),b,v,p)
SO=[[(0,78,.42),(.5,81,.42),(1,85,.8),(2,83,.22),(2.25,81,.22),(2.5,78,.42),(3,76,.85)],[(0,74,.42),(.5,78,.42),(1,81,.9),(2,85,.42),(2.5,86,.42),(3,85,.85)],[(0,83,.22),(.25,81,.22),(.5,78,.22),(.75,76,.22),(1,74,.42),(1.5,76,.42),(2,78,1.7)],[(0,77,.42),(.5,80,.42),(1,85,.9),(2,83,.42),(2.5,80,.42),(3,77,.85)]]
for bar in range(80):
 b=bar*4;j=bar%8; sec=bar//8; root,ch=(Q if sec in [3,6] else C)[j]
 intro=sec==0; verse=sec in [1,4]; chorus=sec in [2,8]; quiet=sec==3; solo=sec in [5,6]; breakdown=sec==7; end=sec==9
 if intro and j<4: root=42 if j<2 else (40 if j==2 else 37)
 if quiet:
  for k,n in enumerate(ch):o('strings',n,b,3.85,.084,[-.6,0,.58][k]);o('bell',n+12,b+k*1.25,.64,.037,[-.5,0,.5][k])
  for off,n,d in H[j]:o('reed',n,b+off,d,.20,.05);o('strings',n+12,b+off+.025,d,.064,-.48)
  for off in [0,2]:place('bass',bass(root-12,1.8),b+off,.12);drum('kick',b+off,.12)
  if j>=4:drum('snare',b+3,.13)
 else:
  if breakdown:riff=[(0,root,.68),(1,root,.19),(1.25,root,.19),(1.5,root+1,.37),(2,root,.74),(3,root,.18),(3.25,root,.18),(3.5,root+6,.4)]
  elif chorus or sec==6:riff=[(0,root,1.36),(1.5,root,.38),(2,root,.88),(3,root+7,.40),(3.5,root,.41)]
  elif end and j>=6:riff=[(0,root,1.75),(2,root,.44),(2.5,root,.18),(2.75,root,.18),(3,root,.85)]
  else:riff=[(0,root,.42),(.5,root,.18),(.75,root,.18),(1,root+7,.42),(1.5,root,.18),(1.75,root,.18),(2,root,.42),(2.5,root,.18),(2.75,root,.18),(3,root+(3 if j%2==0 else 5),.42),(3.5,root,.4)]
  for off,n,d in riff:chord(n,b+off,d,'mute' if d<.25 else 'power',.31 if intro or breakdown else .24 if solo else .275)
  if (not intro or j>=4) and not breakdown:
   phrase=SO[j%4] if sec==5 else H[j]
   for off,n,d in phrase:
    if sec==6:n=n+12 if n<72 else n
    place('lead',guitar(n,d,'lead',0),b+off,.32 if solo else .29,-.07)
    if chorus or end or sec==6:
     pcs={1,2,4,6,8,9,11}; harmony=n+3 if (n+3)%12 in pcs else n+4
     place('lead',guitar(harmony,d,'lead',1),b+off+.012,.095,.44);o('brass',n-12,b+off,d,.048,-.34)
  if not intro and not breakdown:
   for k,n in enumerate(ch):
    o('strings',n+12,b,3.82,.064 if chorus or end else .038,[-.65,0,.65][k])
    if chorus or end:o('choir',n,b,3.82,.035,[-.48,0,.48][k])
   if verse or solo:
    for k in range(8):o('strings',ch[[0,1,2,1,0,2,1,2][k]]+12,b+k*.5,.31,.035,(-1)**k*.45)
  if breakdown and j%2==1:
   for off,n in [(0,root+24),(2,root+25),(3,root+30)]:o('brass',n,b+off,.45,.11,-.2)
  kicks=([0,.5,.75,1.5,1.75,2,2.5,2.75,3.5,3.75] if intro or chorus or end or sec==5 else [0,.75,1.5,2,2.75,3.5]) if not breakdown else [0,1,1.25,2,3,3.25]
  for off in kicks:drum('kick',b+off,.255 if off%1==0 else .20)
  for off in ([2] if breakdown else [1,3]):drum('snare',b+off,.28,-.08)
  for k in range(8):drum('ride' if chorus or solo or end else 'hat',b+k*.5,.044 if k%2==0 else .029,.41)
  if j in [0,4]:drum('crash',b,.15,-.3)
  if j in [3,7]:
   for k in range(4):drum('tom',b+3+k*.25,.13,-.6+k*.33)
for key,delay,gain in [('lead',.117,.11),('rhythm',.019,.032),('orchestra',.092,.11)]:
 x=buses[key];x+=gain*np.roll(x[:,::-1],round(delay*SR),axis=0)
mix=sum(buses.values());mix=np.stack([filt(mix[:,i],35,'highpass') for i in range(2)],axis=1)
k=round(.004*SR);mix[:k]+=np.linspace(1,0,k)[:,None]*(mix[-1]-mix[0]);mix=np.tanh(mix*1.4);mix*=.84/np.max(np.abs(mix));assert np.isfinite(mix).all()
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
print('duration',N/SR,'peak',np.max(np.abs(mix)),'rms',np.sqrt(np.mean(mix**2)),'seam',np.max(np.abs(mix[0]-mix[-1])))
print('intro RMS by instrument', {key:float(np.sqrt(np.mean(v[:round(6*SR)]**2))) for key,v in buses.items()})
