import concurrent.futures,json,subprocess,re,hashlib,shutil
from pathlib import Path
P=Path(__file__).parent; old=P.parent/'tarvoka_soundtrack_complete'; package=P/'release'; out=package/'assets/audio/music';out.mkdir(parents=True,exist_ok=True)
manifest=json.loads((old/'soundtrack_manifest.json').read_text()); tracks=manifest['tracks'];
for t in tracks:
 p=old/'assets/audio/music'/f'{t["id"]}.ogg';assert hashlib.sha256(p.read_bytes()).hexdigest()==t['sha256'];shutil.copy2(p,out/p.name)
for p in sorted((P/'qa').glob('*.json')):
 r=json.loads(p.read_text());id=r['id'];f=P/'audio'/f'{id}.ogg';assert hashlib.sha256(f.read_bytes()).hexdigest()==r['sha256'];shutil.copy2(f,out/f.name)
 tracks.append(dict(id=id,title=r['title'],category='poder' if id.startswith('poder_') or id=='superpoder' else 'especial',context=r['use'],version='V1',loop=r['loop'],seconds=round(r['seconds'],6),resource=f'res://assets/audio/music/{id}.ogg',sha256=r['sha256'],bytes=f.stat().st_size,source='sources/adicionales_12'))
assert len(tracks)==43 and len({t['id'] for t in tracks})==43
# No lossy transcoding or alteration of approved masters. Gain applied at runtime.
def analyse(t):
 p=out/f'{t["id"]}.ogg'; r=subprocess.run(['ffmpeg','-nostdin','-hide_banner','-i',str(p),'-af','loudnorm=I=-18:TP=-2:LRA=11:print_format=json','-f','null','-'],capture_output=True,text=True,check=True)
 a=json.loads(re.findall(r'\{[^{}]*"input_i"[^{}]*\}',r.stderr)[-1]);l=float(a['input_i']);tp=float(a['input_tp']);assert all(x==x and abs(x)<100 for x in [l,tp]);gain=min(-18-l,-2-tp,6.0);gain=round(gain,2)
 probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','a:0','-show_entries','stream=codec_name,sample_rate,channels,duration','-of','json',str(p)]))['streams'][0];assert probe['codec_name']=='vorbis' and probe['sample_rate']=='44100' and probe['channels']==2 and abs(float(probe['duration'])-t['seconds'])<.04
 # Check decoded sample peak and seam (chunk streaming to keep memory bounded).
 import numpy as np
 proc=subprocess.Popen(['ffmpeg','-v','error','-i',str(p),'-f','f32le','-'],stdout=subprocess.PIPE);peak=0.;first=None;last=None;frames=0
 while b:=proc.stdout.read(262144):
  x=np.frombuffer(b,dtype='<f4').reshape(-1,2);assert np.isfinite(x).all();peak=max(peak,float(np.max(np.abs(x))));first=x[0].copy() if first is None else first;last=x[-1].copy();frames+=len(x)
 assert proc.wait()==0 and abs(frames/44100-t['seconds'])<.04 and peak<1.0
 seam=float(np.max(np.abs(first-last)));assert not t['loop'] or seam<.055,(t['id'],seam)
 return dict(t,lufs=l,true_peak_dbtp=tp,decoded_peak=peak,loop_seam=seam,gain_db=gain,estimated_lufs=round(l+gain,2))
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
 results=[]
 for r in ex.map(analyse,tracks):results.append(r);print(r['id'],r['lufs'],r['gain_db'],r['true_peak_dbtp'],flush=True)
manifest.update(tracks=results,total_count=43,original_catalog_count=29,bonus_count=2,additional_count=12,total_seconds=round(sum(x['seconds'] for x in results),3),status='43 masters local; measurement and runtime gain metadata; native game and Android pending')
(package/'soundtrack_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2));(out/'soundtrack_manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2));print('PASS',len(results),manifest['total_seconds'],flush=True)
