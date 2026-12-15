"""Ruptura de límites V2 — original heavy metal power cue. No samples.
Render: python compose.py output.wav (numpy, scipy)."""
import sys
import numpy as np
from scipy.signal import butter,sosfilt,iirpeak,lfilter
from scipy.io.wavfile import write
from functools import lru_cache
SR=44100; BPM=160; B=60/BPM; N=round(32*4*B*SR)
rng=np.random.default_rng(712904)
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
# Original opening riff: low E pedal, chromatic F, G and Bb tension.
R=[[(0,40,.19),(.25,40,.19),(.5,40,.36),(1,43,.42),(1.5,40,.19),(1.75,40,.19),(2,46,.43),(2.5,45,.42),(3,43,.42),(3.5,41,.42)],[(0,40,.36),(.5,40,.19),(.75,40,.19),(1,47,.42),(1.5,40,.19),(1.75,40,.19),(2,48,.42),(2.5,47,.42),(3,43,.42),(3.5,42,.42)]]
roots=[40,40,40,40,40,36,38,35,40,43,36,35,40,40,41,40,40,36,43,38,40,36,38,35,40,36,38,35,40,43,36,35]
# Keep the recognizable V1 six-note hook E G A B D B, with guitar-led phrasing.
H=[[(0,64,.42),(.5,67,.42),(1,69,.36),(1.5,71,.84),(2.5,74,.43),(3,71,.83)],[(0,76,.75),(1,74,.42),(1.5,72,.42),(2,67,.85),(3,69,.8)],[(0,74,.42),(.5,76,.42),(1,78,.42),(1.5,81,.8),(2.5,78,.4),(3,74,.8)],[(0,71,.42),(.5,69,.42),(1,66,.85),(2,63,.85),(3,66,.85)]]
S=[[(0,76,.85),(1,79,.42),(1.5,81,.42),(2,83,1.8)],[(0,84,.6),(.75,83,.4),(1.25,79,.5),(2,76,1.8)],[(0,79,.42),(.5,81,.42),(1,83,.42),(1.5,86,.85),(2.5,83,.42),(3,79,.85)],[(0,78,.42),(.5,81,.42),(1,86,.85),(2,83,.85),(3,78,.8)]]
for bar,root in enumerate(roots):
 b=bar*4; intro=bar<4; breakd=12<=bar<16; solo=16<=bar<24; final=bar>=24
 if intro:
  for j,(off,n,d) in enumerate(R[bar%2]):chord(n,b+off,d,'mute' if n==40 and j%4!=0 else 'power',.32)
 elif breakd:
  for off,n,d in [(0,root,.70),(1,root,.18),(1.25,root,.18),(1.5,root+1,.36),(2,root,.8),(3,root,.18),(3.25,root,.18),(3.5,root+6,.36)]:chord(n,b+off,d,'mute' if d<.4 else 'power',.33)
 else:
  for off,n,d in [(0,root,.43),(.5,root,.19),(.75,root,.19),(1,root,.42),(1.5,root,.19),(1.75,root,.19),(2,root,.43),(2.5,root,.19),(2.75,root,.19),(3,root+7,.42),(3.5,root,.36)]:chord(n,b+off,d,'mute' if d<.25 else 'power',.255 if solo else .29)
  phrase=S[bar%4] if solo else H[bar%4]
  for off,n,d in phrase:
   place('lead',guitar(n,d,'lead',0),b+off,.35 if solo else .31,-.06)
   if final:place('lead',guitar(n+(-12 if n>76 else 12),d,'lead',1),b+off+.02,.075,.42)
 if not intro and not breakd and not solo and final:
  # Very restrained orchestral backing only in finale; no keys or piano.
  t=np.arange(round(3.9*B*SR))/SR;w=2*np.pi*freq(root+24)*t
  y=(np.sin(w)+.3*np.sin(2*w))*np.minimum(t/.12,1)*np.minimum((len(t)/SR-t)/.15,1)
  place('orchestra',y,b,.024,.1)
 for off in ([0,.5,.75,1.5,1.75,2,2.5,2.75,3.5,3.75] if intro or final else [0,.75,1.5,2,2.75,3.5] if not breakd else [0,1,1.25,2,3,3.25]):drum('kick',b+off,.28 if off%1==0 else .22)
 for off in ([2] if breakd else [1,3]):drum('snare',b+off,.29,-.07)
 for j in range(8):drum('ride' if solo or final else 'hat',b+j*.5,.052 if j%2==0 else .035,.38)
 if bar%4==0:drum('crash',b,.13,-.3)
 if bar%4==3:
  for j,off in enumerate([3,3.25,3.5,3.75]):drum('tom',b+off,.12,-.5+j*.28)
# Separate lead delay, no ambience on bass; guitar-centered mix.
lead=buses['lead'];lead+=.09*np.roll(lead[:,::-1],round(.118*SR),axis=0)
rhythm=buses['rhythm'];rhythm+=.035*np.roll(rhythm[:,::-1],round(.019*SR),axis=0)
mix=sum(buses.values());mix=np.stack([filt(mix[:,i],36,'highpass') for i in range(2)],axis=1)
# Cyclic seam repair over 4 ms; preserves attack rather than fading to silence.
k=round(.004*SR);mix[:k]+=np.linspace(1,0,k)[:,None]*(mix[-1]-mix[0]);mix=np.tanh(mix*1.65);mix*=.86/np.max(np.abs(mix));write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
print('duration',N/SR,'peak',np.max(np.abs(mix)),'rms',np.sqrt(np.mean(mix**2)),'seam',np.max(np.abs(mix[0]-mix[-1])))
print('intro RMS by instrument', {key:float(np.sqrt(np.mean(v[:round(6*SR)]**2))) for key,v in buses.items()})
