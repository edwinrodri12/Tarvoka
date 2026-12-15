"""Oceanos de guerra V1: original naval progressive symphonic rock. Run python compose.py out.wav. No external samples."""
import sys
import numpy as np
from scipy.signal import butter,sosfilt,iirpeak,lfilter
from scipy.io.wavfile import write
from functools import lru_cache
SR=44100; B=.5; N=0
rng=np.random.default_rng(2026121519)
buses={}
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
 d={'kick':.21,'snare':.28,'hat':.1,'ride':.38,'crash':1.3,'tom':.31,'taiko':.67,'tick':.09}[kind];t=np.arange(round(d*SR))/SR;z=rng.normal(size=len(t))
 if kind=='kick':x=np.sin(2*np.pi*(53*t+100*(1-np.exp(-t*48))/48))*np.exp(-t*21)+.23*filt(z,2000,'highpass')*np.exp(-t*120)
 elif kind=='snare':x=.8*filt(z,[700,10000],'bandpass')*np.exp(-t*18)+.38*np.sin(2*np.pi*187*t)*np.exp(-t*27)
 elif kind=='taiko':x=np.sin(2*np.pi*(53*t+45*(1-np.exp(-t*22))/22))*np.exp(-t*6)+.16*filt(z,1800,'highpass')*np.exp(-t*36)
 elif kind=='tick':x=.6*np.sin(2*np.pi*1650*t)*np.exp(-t*90)+.24*filt(z,3000,'highpass')*np.exp(-t*65)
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
