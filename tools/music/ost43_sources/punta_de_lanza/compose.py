"""TARVOKA: Punta de lanza V2 — orquesta ampliada. Original score for land battles; 80 bars at 144 BPM.
Render with python compose.py output.wav (NumPy, SciPy). All instruments synthesized.
"""
import sys
import numpy as np
from scipy.io.wavfile import write
from scipy.signal import butter, sosfilt, fftconvolve
SR=44100; BPM=144; BEAT=60/BPM; BARS=80
rng=np.random.default_rng(608142)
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

# G minor. Original attack motif: G Bb C D / F Eb D Bb.
CH={'Gm':(43,[55,58,62,67]),'Eb':(39,[55,58,63,67]),'Cm':(36,[55,60,63,67]),'D7':(38,[54,57,60,62]),'Bb':(46,[53,58,62,65]),'F':(41,[53,57,60,65]),'Ab':(44,[56,60,63,68])}
A=['Gm','Gm','Eb','D7','Gm','Bb','Cm','D7']
B=['Gm','Eb','Bb','F','Cm','Eb','D7','Gm']
C=['Cm','Ab','Gm','D7','Cm','Eb','Ab','D7']
D=['Bb','F','Gm','Eb','Bb','Cm','D7','Gm']
H=[[(0,67,.65),(.75,70,.40),(1.25,72,.40),(1.75,74,1.25),(3.25,74,.55)],[(0,77,.65),(.75,75,.40),(1.25,74,.65),(2.25,70,1.40)],[(0,67,.70),(1,70,.65),(2,75,.70),(3,74,.72)],[(0,72,.62),(.75,69,.42),(1.25,66,.64),(2.25,69,.62),(3,74,.75)],[(0,67,.65),(.75,70,.4),(1.25,72,.4),(1.75,74,1.25),(3.25,79,.55)],[(0,77,.65),(.75,74,.4),(1.25,70,.65),(2.25,77,1.40)],[(0,75,.70),(1,79,.65),(2,77,.70),(3,75,.72)],[(0,74,.63),(.75,72,.40),(1.25,69,.65),(2.25,66,1.50)]]
R=[[74,74,79,77,75,74],[75,75,70,67,70,75],[70,70,77,75,74,70],[72,72,69,65,69,72],[72,75,79,82,81,79],[75,75,74,70,67,70],[69,72,74,78,81,78],[79,79,74,70,69,67]]
R=[list(zip([0,.5,1,2,2.5,3],ns,[.38,.38,.72,.38,.38,.77])) for ns in R]
T=[[72,75,79,78,75],[72,68,75,77,75],[74,70,67,70,74],[78,76,74,69,66],[72,75,79,82,79],[75,70,67,70,75],[80,79,75,72,68],[74,72,69,66,69]]
T=[list(zip([0,.75,1.5,2.5,3.25],ns,[.55,.40,.60,.50,.60])) for ns in T]
L=[[77,74,70],[72,69,65],[67,70,74],[75,70,67],[70,74,77],[79,75,72],[69,72,78],[79,74,67]]
L=[list(zip([0,1.5,2.5],ns,[1.2,.7,1.2])) for ns in L]
sections=[(A,'advance',.79,H),(A,'assault',1.0,H),(B,'counter',1.0,R),(C,'pressure',.90,T),(D,'regroup',.64,L),(A,'assault',.96,H),(B,'counter',1.03,R),(C,'pressure',.98,T),(A,'breakthrough',1.12,H),(D,'return',.83,L)]
bar=0
for prog,mode,st,phrases in sections:
    for j,key in enumerate(prog):
        root,chord=CH[key]; b=bar*4
        quiet=mode=='regroup'; full=mode=='breakthrough'; intro=mode=='advance'; ret=mode=='return'; heavy=mode in ('assault','pressure','breakthrough')
        for i,p in enumerate(chord):
            note('strings',p,b+.02*i,3.76,.025*st,-.65+i*.43)
            note('pad',p-12,b+.025*i,3.74,.015*st,.65-i*.43)
            if full:note('choir',p,b+.03,3.6,.024*st,-.5+i*.33)
        if quiet:
            note('bass',root,b,3.7,.115,0)
            for i in range(8):note('pluck',chord[[0,2,1,3,2,1,3,1][i]]+12,b+i*.5,.37,.053,-.4 if i%2 else .4)
        else:
            for off,p,d,v in [(0,root,.40,1),(.5,root,.22,.56),(.75,root,.20,.64),(1.25,root+7,.29,.62),(2,root,.40,.94),(2.5,root,.22,.55),(2.75,root,.20,.67),(3.25,root+12,.42,.78)]:
                note('machinebass',p,b+off,d,.111*st*v,-.02)
            for i in range(8):note('spicc',chord[[0,2,0,1,0,3,1,2][i]],b+i*.5,.31,.046*st*(1 if i%2==0 else .68),-.52 if i%2 else .52)
            if heavy:
                for off in [0,2.5]:
                    note('lowbrass',root+12,b+off,.46,.076*st,-.31)
                    note('lowbrass',root+19,b+off+.014,.40,.045*st,.31)
        for off,p,d in phrases[j]:
            note('horn' if quiet or ret else 'warhorn',p,b+off,d,.145*st,.02)
            note('bowed' if quiet else 'electric',p-12,b+off+.012,d*.89,.040*st,-.31)
            if full or mode=='counter':note('brass',p+12,b+off+.016,d*.87,.038*st,.39)
            if not quiet:note('strings',p,b+off+.018,d*.9,.025*st,.51)
        if j%2==1 and not quiet:
            for off,p in [(2.5,chord[1]+12),(3.25,chord[2]+12)]:note('reed',p,b+off,.36,.048*st,.55)
        if quiet:
            drum('timpani',b,.069,-.23)
            if j>=4:drum('field',b+3,.073,.16)
        else:
            for off,v in [(0,1),(1.5,.69),(2,.86),(3.25,.57)]:drum('kick',b+off,.167*st*v)
            for off,v in [(1,.95),(2.75,.42),(3,1)]:drum('field',b+off,.139*st*v,.17)
            for off in [1,3]:drum('snare',b+off,.086*st,-.13)
            for off in [.5,1.25,2.5,3.5]:drum('hat',b+off,.028*st,.42)
            for off,v in [(0,1),(2.5,.68)]:drum('taiko',b+off,.116*st*v,-.24)
            if heavy:drum('timpani',b,.090*st,-.35)
            if j%4==3:
                for off,v in [(3,.35),(3.25,.50),(3.5,.72),(3.75,.91)]:drum('field',b+off,.100*st*v,-.19)
            if j==0 and not intro:drum('crash',b,.078*st,.32)
        # Expanded parts, original harmonic progression and hook preserved.
        if quiet or ret:
            note('cello',root+12,b,1.8,.105*st,-.38)
            note('cello',root+19,b+2,1.65,.088*st,-.38)
        else:
            for off,pitch,d in [(0,root+12,.70),(1,root+19,.60),(2,root+12,.52),(2.75,root+24,.28),(3.25,root+19,.48)]:
                note('cello',pitch,b+off,d,.084*st,-.38)
        if quiet or ret or intro:
            for off,idx in [(0,0),(.5,2),(1.5,1),(2,3),(3,2),(3.5,1)]:
                note('piano',chord[idx]+12,b+off,.36,.075*st,.31)
        if heavy or mode=='counter':
            for off,v in [(0,1),(.75,.68),(1.5,.82),(2,1),(2.75,.68),(3.25,.85)]:
                note('guitar',root+12,b+off,.26,.083*st*v,-.68)
                note('guitar',root+19,b+off+.009,.23,.065*st*v,.68)
        for off,p,d in phrases[j]:
            if quiet:
                note('clarinet',p,b+off+.008,d*.98,.115*st,.23)
                note('violin',p+12,b+off+.024,d*.93,.060*st,-.57)
            elif ret or intro:
                note('trumpet',p,b+off+.009,d*.94,.087*st,.24)
                note('violin',p,b+off+.016,d*.96,.055*st,-.48)
            else:
                note('trumpet',p,b+off+.007,d*.96,.108*st,.28)
                if full or mode=='counter':
                    note('violin',p+12,b+off+.015,d*.88,.061*st,-.48)
                if heavy and off in (0,2):
                    note('trombone',p-12,b+off+.012,d*.91,.079*st,-.21)
        if heavy:
            for off in (0,2.5):
                note('trombone',root+12,b+off,.44,.078*st,-.29)
                note('timp_note',root,b+off,.52,.105*st,.05)
        if j%2==1:
            for off,idx in [(2.5,1),(3.25,2)]:
                note('oboe' if quiet or ret else 'piccolo',chord[idx]+(12 if quiet or ret else 24),b+off,.34,.045*st,.66)
        if quiet or intro:
            for off,idx in [(1,0),(2.5,2),(3.5,1)]:
                note('pizz',chord[idx],b+off,.28,.055*st,-.52)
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
mix=np.tanh(mix*.90);mix*=.81/np.max(np.abs(mix))
assert np.isfinite(mix).all()
print(f'bars={BARS} duration={len(mix)/SR:.3f} peak={np.max(np.abs(mix)):.6f} rms={np.sqrt(np.mean(mix**2)):.6f} seam={np.max(np.abs(mix[0]-mix[-1])):.8f}')
write(sys.argv[1],SR,np.round(mix*32767).astype(np.int16))
