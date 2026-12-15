"""Original TARVOKA soundtrack, explicit individual themes in catalog.py. No external samples.
Usage: python render.py <id> or --all. Requires numpy, scipy, mido, ffmpeg.
"""
import sys,json,hashlib,subprocess,math
from pathlib import Path
from functools import lru_cache
import numpy as np
from scipy.io.wavfile import write
import mido
import synthesis as s
from catalog import TRACKS,SCALES
import extend
BASE=Path(__file__).resolve().parent; SR=s.SR
PROGRAM={'electric_lead':81,'electric_rhythm':30,'clean_guitar':27,'bass':34,'cello':42,'strings':48,'trumpet':56,'horn':60,'trombone':57,'flute':73,'oboe':68,'clarinet':71,'bass_clarinet':71,'bassoon':70,'piano':0,'harp':46,'marimba':12,'bells':14,'sonar':98,'fm':80,'synth':89,'choir':52,'timpani':47}
DRUM={'kick':36,'snare':38,'hat':42,'ride':51,'crash':49,'tom':45,'taiko':41,'tick':37}
PANS={'electric_lead':-.08,'cello':-.32,'strings':.35,'trumpet':.2,'horn':-.24,'trombone':.28,'flute':.42,'oboe':-.38,'clarinet':.28,'bass_clarinet':-.12,'bassoon':-.34,'piano':-.32,'harp':.45,'marimba':.34,'bells':.45,'sonar':-.4,'fm':.08,'synth':.15,'choir':0,'timpani':-.25,'clean_guitar':-.47}
@lru_cache(maxsize=256)
def voice(kind,n,dur):
 d=dur*s.B; r=.18;a=.035;f=s.freq(n)
 if kind in ('piano','harp','bells','marimba','timpani','sonar','clean_guitar'):r=.30 if kind!='bells' else .52;a=.004
 if kind in ('strings','cello','choir','horn','synth'):r=.25;a=.09
 t=np.arange(round((d+r)*SR))/SR;w=2*np.pi*f*t;z=w+.10*np.sin(2*np.pi*5.2*t)*np.clip(t*3,0,1)
 if kind in ('strings','cello'):
  y=sum((np.sin(h*z*(1-.002)+.53*h)+np.sin(h*z*(1+.0023)+1.1*h))/h**(1.06 if kind=='cello' else 1.32) for h in range(1,min(10,int(10000/f))))/2
  y=.76*y+.18*s.res(y,1200 if kind=='cello' else 2500,1)
 elif kind in ('trumpet','horn','trombone'):
  weights={'trumpet':[1,.8,.59,.42,.3,.19,.12],'horn':[1,.65,.3,.14,.06],'trombone':[1,.8,.48,.24,.13,.06]}[kind]
  y=np.tanh(.82*sum(v*np.sin((h+1)*z+.13*h) for h,v in enumerate(weights)));y=s.filt(y,3600 if kind=='trumpet' else 1900 if kind=='horn' else 2300)
 elif kind in ('oboe','clarinet','bass_clarinet','bassoon','flute'):
  weights={'oboe':[1,.55,.38,.22,.13],'clarinet':[1,.05,.4,.04,.16],'bass_clarinet':[1,.07,.35,.03,.19],'bassoon':[1,.38,.22,.12,.06],'flute':[1,.10,.033]}[kind]
  y=sum(v*np.sin((h+1)*z) for h,v in enumerate(weights))
 elif kind=='choir':y=.74*np.sin(z)+.35*np.sin(2*z)+.19*np.sin(3*z)+.17*np.sin(5*z)+.13*np.sin(w*1.004);y=.76*y+.24*s.res(y,850,1)
 elif kind=='piano':y=sum(np.sin(w*h*(1+.0003*h*h))*np.exp(-t*(1.15+.8*h))/h for h in range(1,8))
 elif kind=='harp':y=sum(np.sin(w*h)*np.exp(-t*(1.5+.9*h))/h**1.18 for h in range(1,9))
 elif kind=='marimba':y=np.sin(w)*np.exp(-t*5)+.29*np.sin(w*4.02)*np.exp(-t*13)+.09*np.sin(w*9.8)*np.exp(-t*28)
 elif kind=='bells':y=np.sin(w)*np.exp(-t*1.8)+.37*np.sin(w*2.01)*np.exp(-t*2.8)+.18*np.sin(w*3.91)*np.exp(-t*4)
 elif kind=='timpani':y=(np.sin(w)+.44*np.sin(w*1.51)+.22*np.sin(w*2.14))*np.exp(-t*5)
 elif kind=='sonar':y=np.sin(w+.18*np.sin(2*w))*np.exp(-t*3.2)
 elif kind=='fm':y=np.sin(w+(1.6*np.exp(-t*2)+.45)*np.sin(2*w))+.16*np.sin(w*.5);a=.009
 elif kind=='synth':y=.55*np.sin(w)+.28*np.sin(w*1.004)+.21*np.sin(2*w)+.10*np.sin(3*w)
 elif kind=='clean_guitar':y=s.filt(s.string(n,t,0),5400)
 else:raise ValueError(kind)
 y*=s.envelope(t,d,a,r);return (y/max(.72,np.max(np.abs(y)))).astype(np.float32)

def score(t):
 meter=t['meter'];sc=SCALES[t['scale']];tonic=t['tonic'];events=[];sections=[];groove=t['groove'];colors=t['colors']
 def pitch(deg):q,i=divmod(deg,7);return tonic+q*12+sc[i]
 def ev(k,n,b,d,v,p=None):
  if d>0 and v>0:events.append((k,int(np.clip(n,24,104)),round(b,5),round(d,4),round(v,4),PANS.get(k,0) if p is None else p))
 def melody(phrase):
  tok=[x.split(':') for x in phrase.split()];total=sum(float(y) for x,y in tok);pos=0
  for n,v in tok:
   dur=float(v)*meter/total
   if n!='x':yield pos,pitch(int(n)),dur
   pos+=dur
 def drum(k,b,v,p=0):ev(k,DRUM[k],b,{'kick':.36,'snare':.46,'hat':.17,'ride':.65,'crash':1.7,'tom':.5,'taiko':.8,'tick':.15}[k],v,p)
 def harm(token):
  degree,typ=token.split(':');root=pitch(int(degree));ints={'m':[0,3,7],'M':[0,4,7],'d':[0,3,6],'s':[0,5,7],'7':[0,4,7,10],'5':[0,7,12],'m7':[0,3,7,10],'M7':[0,4,7,11]}[typ]
  bass=root
  while bass>47:bass-=12
  while bass<35:bass+=12
  chord=sorted(n-12 if n>72 else n for n in [root+x for x in ints]);return bass,chord
 for sec,role in enumerate(t['sections']):
  sections.append(dict(name=role,start_bar=sec*4+1,start_seconds=round(sec*4*meter*60/t['bpm'],3)))
  for j in range(4):
   bar=sec*4+j;b=bar*meter;u=meter/4;quiet=role=='quiet' or (role=='intro' and groove in ('lament','anthem','command','waltz'));dark=role=='dark';big=role in ('build','final','ending');solo=role=='solo';alt=role in ('b','quiet','solo','ending') or (role=='final' and j>=2);intro=role=='intro'
   r,ch=(t['exact']['chords_b' if alt else 'chords_a'][bar%8] if 'exact' in t else harm((t['hb'] if alt else t['ha'])[bar%8]));gain=.72 if quiet else .83 if intro else 1.07 if big else .90 if dark else 1
   if role=='ending' and j==3 and 'exact' not in t:r,ch=harm('0:'+('M' if t['scale'] in ('major','lydian','mixolydian') else 'm'))
   pad='strings' if 'strings' in colors else 'cello' if 'cello' in colors else 'synth'
   for i,n in enumerate(ch):
    ev(pad,n if i%2==0 else n-12,b,meter*.91,.065*gain,[-.57,-.18,.29,.57][i])
    if big and 'choir' in colors:ev('choir',n-12,b,meter*.94,.075,[-.46,-.12,.22,.47][i])
    if big and groove not in ('lament','command','waltz'):ev('horn',n-12,b+u*2,meter*.43,.055,(-1)**i*.32)
   if groove in ('jet','metal','marchrock','pulse') and not quiet:
    pattern=[(0,.40),(.5,.22),(.75,.20),(1,.43),(1.5,.42),(2,.42),(2.5,.20),(2.75,.20),(3,.45),(3.5,.40)] if groove in ('jet','metal') else [(0,.78),(1,.35),(1.5,.38),(2,.78),(3,.38),(3.5,.38)]
   elif groove=='stealth' and not quiet:pattern=[(0,.85),(1.25,.4),(2,.60),(3.25,.48)]
   elif groove in ('waltz','lament'):pattern=[(0,1.15),(1.7,.7)]
   else:pattern=[(0,1.75),(2,1.6)]
   for k,(off,d) in enumerate(pattern):ev('bass',r+(7 if k==len(pattern)-1 and j%2==1 and not quiet else 0),b+off*u,d*u,.17*gain if not quiet else .105)
   heavy=groove in ('jet','metal','marchrock','pulse') or (groove=='stealth' and role in ('dark','solo','final'))
   if heavy and not quiet:
    riff={'jet':[(0,.42),(.5,.18),(.75,.17),(1,.43),(1.5,.37),(2,.42),(2.5,.18),(2.75,.17),(3,.44),(3.5,.42)],'metal':[(0,.66),(.75,.17),(1,.41),(1.5,.18),(1.75,.17),(2,.62),(2.75,.17),(3,.40),(3.5,.40)],'pulse':[(0,.38),(.75,.18),(1.25,.38),(2,.42),(2.75,.18),(3.25,.5)],'stealth':[(0,.75),(1.5,.28),(2.5,.62),(3.5,.33)],'marchrock':[(0,.87),(1,.38),(1.5,.35),(2,.82),(3,.4),(3.5,.38)]}[groove]
    for k,(off,d) in enumerate(riff):
     nn=r+(7 if k==len(riff)-2 and not dark else 0)
     for pan,delay in [(-.87,0),(.87,.009)]:ev('electric_rhythm',nn,b+off*u+delay,d*u,(.24 if groove in ('jet','metal') else .18)*gain,pan)
   arps=[c for c in colors if c in ('harp','piano','marimba','clean_guitar','fm','sonar','synth','bells','flute','clarinet')];ar=arps[(sec+j//2)%len(arps)] if arps else 'strings'
   steps=8 if groove in ('jet','pulse','command') else 5 if groove=='stealth' else 6 if groove in ('waltz','lament') else 4
   if dark:steps=max(3,steps-2)
   for k in range(steps):
    idx=([0,2,1,3,2,1,0,2][k%8]+j%2)%len(ch);nn=ch[idx]+(12 if k%3==1 else 0);ev(ar,nn,b+k*meter/steps,meter/steps*.72,.048*gain if not quiet else .071,(-1)**k*.40)
   phrase=(t['b'] if alt else t['a'])[j];lead=t['alt'] if alt or solo else t['lead']
   if intro and j<2:lead=t['lead']
   if quiet:lead=next((c for c in colors if c in ('piano','cello','oboe','flute','clarinet','harp','bass_clarinet')),t['lead'])
   if (big or 'exact' in t) and groove in ('jet','metal','marchrock','pulse'):lead='electric_lead'
   if groove=='fanfare' and big:lead='trumpet'
   if role=='ending' and j==3:phrase='0:4 x:2' if groove=='lament' else '7:4 0:2' if groove=='fanfare' else '4:1 2:1 0:4'
   for k,(off,nn,d) in enumerate(t['exact']['counter' if solo else 'hook'][bar%8] if 'exact' in t else melody(phrase)):
    if lead in ('electric_lead','trumpet','flute') and nn<63:nn+=12
    if lead in ('cello','bass_clarinet','trombone') and nn>75:nn-=12
    if intro and j==0 and k>2:continue
    if dark and k%3==1:continue
    ev(lead,nn,b+off,d*.89,(.26 if lead=='electric_lead' else .22)*gain)
    if big or (solo and k%2==0):
     partner=next((c for c in colors if c in ('trumpet','horn','flute','strings','trombone') and c!=lead),'strings');ev(partner,nn-12 if nn>=72 else nn+12,b+off+.018,d*.88,.084*gain,.32)
    if k%2==1 and d>meter*.16 and not intro:
     counter=colors[(sec+j+2)%len(colors)];counter='cello' if counter==lead else counter;cn=ch[(k+j)%len(ch)];ev(counter,cn+12 if cn<61 else cn,b+off+d*.60,d*.34,.062*gain,-.47)
   if solo or (role in ('b','build','final') and j%2==1):
    c=t['alt'] if solo else colors[(sec+1)%len(colors)]
    for k in range(5 if solo else 3):
     nn=ch[(k+j)%len(ch)]+12-(12 if k==2 else 0);off=(2.25+k*(.31 if solo else .48))*u
     if off<meter:ev(c,nn,b+off,min(.28*u,meter-off)*.86,.105 if solo else .065,.45)
   if groove=='lament':
    if big:ev('timpani',r,b,.7,.11);ev('bells',ch[0]+12,b+meter*.5,.5,.042)
   elif groove in ('waltz','command') or quiet:
    if j%2==0:drum('kick',b,.12*gain)
    if not quiet:drum('tick',b+u*2,.065,.25)
    if big:drum('taiko',b+u*2,.10)
   else:
    kicks={'jet':[0,.5,1.5,2,2.5,3.5],'metal':[0,.5,.75,1.5,2,2.5,2.75,3.5],'marchrock':[0,1.5,2,3.5],'stealth':[0,1.6,2.4],'pulse':[0,.75,1.5,2.25,3.25],'march':[0,2],'anthem':[0,2,3.5],'fanfare':[0,2,3]}[groove]
    for off in kicks:drum('kick',b+off*u,(.22 if heavy else .16)*gain)
    for off in ([1,3] if groove!='stealth' else [1.6,3.2]):drum('snare',b+off*u,(.21 if heavy else .15)*gain,-.10)
    for k in range(8 if heavy else 4):drum('ride' if big else 'hat',b+k*meter/(8 if heavy else 4),(.032 if k%2 else .048)*gain,.42)
    if groove in ('march','fanfare','anthem','marchrock'):
     for off in [1.5,1.75,3.5,3.75]:drum('snare',b+off*u,.065*gain,-.16)
    if groove in ('stealth','pulse'):
     for k in range(5 if meter==5 else 4):drum('tick',b+k*meter/(5 if meter==5 else 4),.065,.30)
    if big or j==0:drum('crash',b,.105*gain,-.38);drum('taiko',b,.13*gain)
    if j==3:
     for k in range(3):drum('tom',b+(3+k/3)*u,.11*gain,-.45+k*.4)
   if role=='ending' and j==3:
    for n in ch:ev(pad,n,b,meter*.96,.12,-.2)
    ev(lead,tonic+12 if groove!='lament' else tonic,b,meter*.88,.18) if 'exact' not in t else None
 return events,sections,len(t['sections'])*4*meter

def save_midi(t,events,out):
 mid=mido.MidiFile(ticks_per_beat=480);meta=mido.MidiTrack();mid.tracks.append(meta);meta.append(mido.MetaMessage('set_tempo',tempo=mido.bpm2tempo(t['bpm'])));meta.append(mido.MetaMessage('time_signature',numerator=t['meter'],denominator=4));meta.append(mido.MetaMessage('track_name',name=t['title']))
 groups={}
 for e in events:groups.setdefault('drums' if e[0] in DRUM else e[0],[]).append(e)
 channels=iter(x for x in range(16) if x!=9)
 for name,ee in groups.items():
  tr=mido.MidiTrack();mid.tracks.append(tr);ch=9 if name=='drums' else next(channels);tr.append(mido.MetaMessage('track_name',name=name))
  if name!='drums':tr.append(mido.Message('program_change',channel=ch,program=PROGRAM[name]))
  seq=[]
  for k,n,b,d,v,p in ee:
   tick=round(b*480);end=max(tick+1,round((b+d)*480));vel=int(np.clip(v*300,25,120));seq.extend([(tick,1,n,vel),(end,0,n,0)])
  prev=0
  for tick,on,n,v in sorted(seq):tr.append(mido.Message('note_on' if on else 'note_off',channel=ch,note=n,velocity=v,time=tick-prev));prev=tick
 mid.save(out)

def render(t):
 for f in (s.guitar,s.bass,s.orch,voice):f.cache_clear()
 evs,sections,beats=score(t);s.B=60/t['bpm'];s.N=round((beats*s.B+(0 if t['loop'] else 2.2))*SR);s.rng=np.random.default_rng(20261215+TRACKS.index(t));N=s.N
 # Two dry/ambience buses keep memory bounded. Percussion and guitars dry; melody with early reflections.
 s.buses={k:np.zeros((N,2),np.float32) for k in ('rhythm','lead','bass','drums','orchestra')}
 # Alias buses, preserving the established synthesis API.
 s.buses['bass']=s.buses['rhythm'];s.buses['drums']=s.buses['rhythm'];s.buses['orchestra']=s.buses['lead']
 for kind,n,b,d,v,p in evs:
  if kind=='electric_rhythm':s.place('rhythm',s.guitar(n,d,'mute' if d*s.B<.22 else 'power',-1 if p<0 else 1),b,v,p)
  elif kind=='electric_lead':s.place('lead',s.guitar(n,d,'lead',0),b,v,p)
  elif kind=='bass':s.place('bass',s.bass(n,d),b,v,p)
  elif kind in DRUM:s.drum(kind,b,v,p)
  else:s.place('orchestra',voice(kind,n,d),b,v,p)
 mix=s.buses['rhythm'];amb=s.buses['lead'];mix+=amb
 for delay,gain in [(0.053,.13),(0.117,.10),(0.193,.055)]:
  shift=round(delay*SR);mix[shift:]+=gain*amb[:-shift,::-1]
  if t['loop']:mix[:shift]+=gain*amb[-shift:,::-1]
 s.buses.clear();del amb
 for i in range(2):mix[:,i]=s.filt(mix[:,i],34,'highpass')
 mix=np.tanh(mix*1.12);mix*=.84/max(float(np.max(np.abs(mix))),.0001)
 if t['loop']:
  k=round(.012*SR);mix[:k]+=np.linspace(1,0,k,dtype=np.float32)[:,None]*(mix[-1]-mix[0]);mix*=.84/max(float(np.max(np.abs(mix))),.84)
 else:
  k=round(.22*SR);mix[-k:]*=np.linspace(1,0,k,dtype=np.float32)[:,None]
 assert np.isfinite(mix).all();original_peak=float(np.max(np.abs(mix)));original_rms=float(np.sqrt(np.mean(mix*mix)))
 id=t['id'];wav=BASE/'qa'/f'{id}.wav';ogg=BASE/'audio'/f'{id}.ogg';mp3=BASE/'mp3'/f'{id}.mp3';write(wav,SR,np.round(mix*32767).astype(np.int16));del mix
 for path,opts in [(ogg,['-c:a','libvorbis','-q:a','6']),(mp3,['-c:a','libmp3lame','-q:a','2'])]:subprocess.run(['ffmpeg','-nostdin','-y','-v','error','-threads','1','-i',str(wav),*opts,'-metadata',f'title={t["title"]}','-metadata','artist=TARVOKA',str(path)],check=True)
 raw=subprocess.check_output(['ffmpeg','-v','error','-threads','1','-i',str(ogg),'-f','f32le','-']);x=np.frombuffer(raw,dtype='<f4').reshape(-1,2);peak=float(np.max(np.abs(x)));rms=float(np.sqrt(np.mean(x*x)));seam=float(np.max(np.abs(x[0]-x[-1])));assert abs(len(x)-N)<=1 and np.isfinite(x).all() and peak<1 and rms>.035 and (not t['loop'] or seam<.045),(id,peak,rms,seam,len(x),N)
 (BASE/'scores'/f'{id}.json').write_text(json.dumps(dict(config=t,sections=sections,events=evs,event_format=['instrument','midi_note','beat','duration_beats','gain','pan']),ensure_ascii=False,indent=1));save_midi(t,evs,BASE/'scores'/f'{id}.mid')
 receipt=dict(id=id,title=t['title'],use=t['use'],seconds=N/SR,bpm=t['bpm'],meter=t['meter'],loop=t['loop'],rate=SR,channels=2,original_peak=original_peak,original_rms=original_rms,decoded_peak=peak,decoded_rms=rms,seam=seam,events=len(evs),instruments=sorted(set(e[0] for e in evs)),ogg_bytes=ogg.stat().st_size,sha256=hashlib.sha256(ogg.read_bytes()).hexdigest())
 (BASE/'qa'/f'{id}.json').write_text(json.dumps(receipt,ensure_ascii=False,indent=2));wav.unlink();print('PASS',id,round(N/SR,2),'s',len(evs),'events',len(receipt['instruments']),'timbres',round(peak,3),round(seam,5),flush=True)
if __name__=='__main__':
 for p in ('audio','mp3','scores','qa'):(BASE/p).mkdir(exist_ok=True)
 for t in TRACKS:
  if '--all' in sys.argv or t['id'] in sys.argv:render(t)
