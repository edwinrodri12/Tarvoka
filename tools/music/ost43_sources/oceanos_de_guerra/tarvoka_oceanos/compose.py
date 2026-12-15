"""Oceanos de guerra V1: original naval progressive symphonic rock. Run python compose.py out.wav. No external samples."""
import sys
import numpy as np
from scipy.signal import butter,sosfilt,iirpeak,lfilter
from scipy.io.wavfile import write
from functools import lru_cache
SR=44100; BPM=120; B=60/BPM; N=round(64*4*B*SR)
rng=np.random.default_rng(2026121519)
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
 elif kind=='flute':
  y=.94*np.sin(z)+.12*np.sin(2*z)+.035*np.sin(3*z);a=.055
 elif kind=='organ':
  y=.66*np.sin(w)+.23*np.sin(2*w)+.2*np.sin(3*w)+.12*np.sin(4*w);a=.018
 elif kind=='horn':
  y=np.tanh(.66*(np.sin(z)+.7*np.sin(2*z)+.28*np.sin(3*z)+.13*np.sin(4*z)));a=.08
 else:
  y=(np.sin(w)+.29*np.sin(w*2.01)+.11*np.sin(w*3.97))*np.exp(-t*4);a=.004
 return (y*envelope(t,d,a,rel)).astype(np.float32)
def o(k,n,b,d,v,p):place('orchestra',orch(k,n,d),b,v,p)
# A Dorian with E major dominant at cadence. Dotted-quarter pulse in 12/8.
H=[[(0,69,.59),(2/3,74,.28),(1,72,.86),(2,78,.86),(3,76,.85)],[(0,71,.85),(1,67,.59),(5/3,69,.28),(2,74,1.75)],[(0,69,.59),(2/3,72,.28),(1,76,.85),(2,78,.59),(8/3,76,.28),(3,74,.85)],[(0,71,1.25),(4/3,68,.55),(2,71,.85),(3,76,.85)],[(0,81,.85),(1,79,.58),(5/3,78,.28),(2,76,.85),(3,72,.85)],[(0,74,.59),(2/3,76,.28),(1,78,.85),(2,81,1.7)],[(0,79,.85),(1,76,.85),(2,74,.59),(8/3,72,.28),(3,71,.85)],[(0,68,.59),(2/3,71,.28),(1,76,.85),(2,74,.85),(3,71,.85)]]
C=[(45,[57,60,64]),(43,[55,59,62]),(50,[54,57,62]),(40,[52,56,59]),(45,[57,60,64]),(50,[54,57,62]),(43,[55,59,62]),(40,[52,56,59])]
Q=[(48,[55,60,64]),(43,[55,59,62]),(45,[57,60,64]),(50,[54,57,62]),(48,[55,60,64]),(50,[54,57,62]),(43,[55,59,62]),(40,[52,56,59])]
SO=[[(0,76,.28),(1/3,78,.28),(2/3,81,.28),(1,84,.85),(2,81,.59),(8/3,79,.28),(3,78,.85)],[(0,79,.85),(1,74,.28),(4/3,76,.28),(5/3,78,.28),(2,79,.85),(3,83,.85)],[(0,81,.59),(2/3,78,.28),(1,76,.59),(5/3,74,.28),(2,78,.85),(3,81,.85)],[(0,83,.28),(1/3,81,.28),(2/3,80,.28),(1,76,.85),(2,80,.59),(8/3,83,.28),(3,88,.85)]]
for bar in range(64):
 b=bar*4; j=bar%8; sec=bar//8; root,ch=(Q if sec==3 else C)[j]; intro=sec==0; verse=sec==1; chorus=sec in (2,6); calm=sec==3; odd=sec==4; solo=sec==5; final=sec==7
 if intro and j<4:
  if j in (0,2):o('bell',root+24,b,.7,.17,-.36)
  for off,n,d in H[j]:o('horn',n,b+off,d,.19,.1);o('reed',n-12,b+off,d,.07,-.4)
  for k,n in enumerate(ch):o('strings',n,b,3.8,.087,[-.64,0,.64][k]);o('organ',n,b,3.85,.03,[-.3,0,.3][k])
  for off in (0,2):place('bass',bass(root-12,1.75),b+off,.18);drum('tom',b+off,.14,-.2)
  for off in (1,1+2/3,3,3+2/3):drum('snare',b+off,.095,-.1)
  continue
 if calm:
  for k,n in enumerate(ch):
   o('strings',n,b,3.8,.09,[-.65,0,.65][k]);o('organ',n,b,3.82,.033,[-.2,0,.2][k])
   for off in (k/3,2+k/3):o('bell',n+12,b+off,.65,.028,[-.55,0,.55][k])
  for off,n,d in H[j]:o('flute',n,b+off,d,.16,.2);o('reed',n-12,b+off+.02,d,.07,-.45)
  for off in (0,2):place('bass',bass(root-12,1.8),b+off,.125);drum('kick',b+off,.11)
  if j>=4:
   for off in (1,1+2/3,3):drum('snare',b+off,.09)
  continue
 if odd:
  riff=[(0,root,.42),(.5,root,.19),(1,root+7,.44),(1.5,root,.44),(2,root+5,.21),(2.25,root,.2),(2.5,root,.44),(3,root+7,.46),(3.5,root,.44)]
 elif chorus or final:
  riff=[(0,root,1.2),(4/3,root,.53),(2,root,.83),(3,root+7,.56),(11/3,root,.26)]
 else:
  riff=[(0,root,.58),(2/3,root,.25),(1,root+7,.58),(5/3,root,.25),(2,root,.58),(8/3,root,.25),(3,root+(5 if j%2 else 7),.59),(11/3,root,.25)]
 for off,n,d in riff:chord(n,b+off,d,'mute' if d<.28 else 'power',.255 if odd else .205 if solo else .215)
 phrase=SO[j%4] if solo else H[j]
 for off,n,d in phrase:
  if solo or chorus or final:place('lead',guitar(n,d,'lead',0),b+off,.25 if solo else .20,-.08)
  if chorus or final or intro: o('brass',n,b+off,d,.12,.25);o('horn',n-12,b+off,d,.092,-.4)
  elif verse: o('horn',n,b+off,d,.18,.15);o('flute',n+12,b+off+.027,d,.055,-.37)
  elif odd: o('reed',n,b+off,d,.14,.35);place('lead',guitar(n,d,'lead',1),b+off,.13,-.3)
  if solo and j>=4: o('brass',n-12,b+off,d,.075,.42)
 for k,n in enumerate(ch):
  o('strings',n+12,b,3.8,.055 if chorus or final else .038,[-.6,0,.6][k]);o('organ',n,b,3.8,.037,[-.45,0,.45][k])
  if chorus or final:o('choir',n,b,3.7,.039,[-.55,0,.55][k])
 for k in range(6):o('strings',ch[[0,1,2,1,2,0][k]]+12,b+k*2/3,.39,.038,(-1)**k*.52)
 if odd: kicks=[0,.5,1.5,2.5,3.5]; snares=[1,2.5,3]
 else:kicks=[0,2/3,1+2/3,2,2+2/3,3+2/3] if chorus or solo or final else [0,2/3,2,3+2/3];snares=[1,3]
 for off in kicks:drum('kick',b+off,.22 if off%1==0 else .16)
 for off in snares:drum('snare',b+off,.23,-.09)
 for k in range(12):drum('ride' if chorus or solo or final else 'hat',b+k/3,.041 if k%3==0 else .022,.42)
 if j in (0,4):drum('crash',b,.115,-.4);o('bell',root+24,b,.7,.075,.45)
 if j in (3,7):
  for k in range(3):drum('tom',b+3+k/3,.14,-.55+k*.5)
for key,delay,gain in [('lead',.143,.12),('rhythm',.023,.032),('orchestra',.107,.14)]:
 x=buses[key];x+=gain*np.roll(x[:,::-1],round(delay*SR),axis=0)
mix=sum(buses.values());mix=np.stack([filt(mix[:,i],32,'highpass') for i in range(2)],axis=1)
k=round(.008*SR);mix[:k]+=np.linspace(1,0,k)[:,None]*(mix[-1]-mix[0]);mix=np.tanh(mix*1.24);mix*=.84/np.max(np.abs(mix));assert np.isfinite(mix).all()
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
print('duration',N/SR,'peak',np.max(np.abs(mix)),'rms',np.sqrt(np.mean(mix**2)),'seam',np.max(np.abs(mix[0]-mix[-1])))
