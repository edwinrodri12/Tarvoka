#!/usr/bin/env python3
"""Independently decode the complete faction and story music draft bank."""
import argparse, hashlib, json, subprocess
from pathlib import Path
import numpy as np

FACTIONS={'alianza_norte':116,'pacto_escarlata':138,'union_verde':104,'confederacion_solar':124,'sindicato_violeta':120,'legion_ambar':132,'dominio_turquesa':108,'orden_onix':96}
STORY={'campaign':(92,40,True),'intense_battle':(146,40,True),'final_battle':(132,48,True),'victory':(116,8,False),'defeat':(76,8,False),'credits':(100,48,False)}
SR=44100

def require(ok,message):
    if not ok: raise ValueError(message)

def verify_group(folder,expected):
    receipt=json.loads((folder/'receipt.json').read_text())
    require(isinstance(receipt,list) and len(receipt)==len(expected),'Wrong receipt count')
    rows={r['key']:r for r in receipt}
    require(set(rows)==set(expected),'Wrong track inventory')
    require({p.stem for p in folder.glob('*.ogg')}==set(expected),'Missing or unexpected OGG')
    results=[]
    for key,(bpm,bars,loop) in expected.items():
        row=rows[key]; path=folder/(key+'.ogg'); raw=path.read_bytes()
        require(hashlib.sha256(raw).hexdigest()==row['ogg_sha256'] and len(raw)==row['bytes'],'OGG receipt mismatch: '+key)
        require(row['bpm']==bpm and row['bars']==bars and row.get('loop',True)==loop,'Score receipt mismatch: '+key)
        streams=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-of','json',str(path)]))['streams']
        require(len(streams)==1 and streams[0]['codec_name']=='vorbis' and int(streams[0]['sample_rate'])==SR and streams[0]['channels']==2,'Format mismatch: '+key)
        decoded=np.frombuffer(subprocess.check_output(['ffmpeg','-v','error','-i',str(path),'-f','f32le','-acodec','pcm_f32le','-']),'<f4').reshape(-1,2)
        count=round(bars*4*60/bpm*SR)+(0 if loop else round(1.5*SR))
        require(len(decoded)==count and abs(row['seconds']-count/SR)<1/SR,'Duration mismatch: '+key)
        require(np.isfinite(decoded).all(),'Nonfinite audio: '+key)
        peak=float(np.max(np.abs(decoded))); rms=float(np.sqrt(np.mean(decoded**2))); seam=float(np.max(np.abs(decoded[0]-decoded[-1])))
        require(peak<.98 and .035<rms<.35 and seam<(.08 if loop else .004),'Level or edge mismatch: '+key)
        require(all(abs(row[n]-v)<1e-6 for n,v in [('peak',peak),('rms',rms),('seam',seam)]),'Decoded metric receipt mismatch: '+key)
        quarters=np.array_split(decoded,4)
        section_rms=[float(np.sqrt(np.mean(q*q))) for q in quarters]
        require(min(section_rms)>.025 and len({hashlib.sha256(q.tobytes()).hexdigest() for q in quarters})==4,'Silent or repeated section: '+key)
        stereo=float(np.sqrt(np.mean((decoded[:,0]-decoded[:,1])**2)))
        require(stereo>.005,'Mono-like audio: '+key)
        if not loop: require(float(np.max(np.abs(decoded[-SR//10:])))<.005,'Ending tail not silent: '+key)
        results.append(dict(key=key,loop=loop,seconds=count/SR,bytes=len(raw),ogg_sha256=row['ogg_sha256'],decoded_sha256=hashlib.sha256(decoded.tobytes()).hexdigest(),peak=peak,rms=rms,seam=seam,stereo_difference=stereo,quarter_rms=section_rms))
    return results

def verify(factions,story):
    rows=verify_group(factions,{k:(v,32,True) for k,v in FACTIONS.items()})+verify_group(story,STORY)
    require(len({r['decoded_sha256'] for r in rows})==14,'Duplicate audio tracks')
    return dict(status='PASS',tracks=len(rows),loops=sum(r['loop'] for r in rows),one_shots=sum(not r['loop'] for r in rows),seconds=sum(r['seconds'] for r in rows),bytes=sum(r['bytes'] for r in rows),records=rows,artistic_approved=False,godot_runtime_tested=False,android_runtime_tested=False)

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('factions',type=Path); p.add_argument('story',type=Path); a=p.parse_args()
    print(json.dumps(verify(a.factions,a.story),indent=2))
