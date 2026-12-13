#!/usr/bin/env python3
"""Build an offline Spanish review of audited native MP4/log artifacts.
Requires ffmpeg/ffprobe via audit_sfx_movies. Does not transcode or normalize.
"""
import argparse
import base64
import hashlib
import json
from pathlib import Path
import re
import zipfile
from audit_sfx_movies import audit_zip

LABELS = {"aa_mobile": "G13 · Antiaéreo", "apc": "Bastión · APC", "attack_heli": "Helicóptero de ataque", "bomber": "A08 · Bombardero", "corvette": "M03 · Corbeta", "fighter": "A07 · Caza", "fpv": "A02 · FPV", "landing_ship": "M07 · Desembarco", "logistics_mobile": "G16 · Logística", "mlrs": "G11 · Lanzacohetes", "tank": "G09 · Tanque", "uav_recon": "A01 · Reconocimiento", "patrol": "M01 · Patrullera"}


def collect(path, kind, expected_count):
    rows = audit_zip(path)
    if len(rows) != expected_count or any(r['errors'] for r in rows):
        raise ValueError('native audit failed or unexpected clip count: ' + kind)
    by_name = {r['name']: r for r in rows}
    if len(by_name) != len(rows):
        raise ValueError('duplicate clip names')
    with zipfile.ZipFile(path) as z:
        for name in z.namelist():
            if not name.endswith('.mp4'):
                continue
            row = by_name[Path(name).stem]
            data = z.read(name)
            if hashlib.sha256(data).hexdigest() != row['sha256']:
                raise ValueError('video changed since audit: ' + name)
            role = next((r for r in sorted(LABELS, key=len, reverse=True) if row['name'].startswith(r + '_')), '')
            row.update(kind=kind, unit=LABELS.get(role, row['name']), action=row['name'][len(role)+1:] if role else row['name'], video=base64.b64encode(data).decode('ascii'))
    return rows


PAGE = '''<!doctype html><html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TARVOKA · QA sonora</title><style>
*{box-sizing:border-box}body{margin:0;background:#111b25;color:#eff4f8;font:16px/1.5 system-ui,sans-serif}main{max-width:1160px;margin:auto;padding:22px}h1{font-size:clamp(25px,4vw,37px);line-height:1.2;margin:8px 0}h2{margin:0;font-size:22px}p{margin:8px 0;color:#adbecb}small{color:#adbecb}header{border-bottom:1px solid #3c4b5a;padding-bottom:16px;margin-bottom:18px}strong{color:#e9c68a}.layout{display:grid;grid-template-columns:minmax(0,1fr) 300px;gap:20px}section,aside{min-width:0}video{display:block;width:100%;aspect-ratio:16/9;background:#050a10;border-radius:8px}button,input,select{font:inherit;background:#20303e;color:inherit;border:1px solid #4c5d6b;border-radius:7px;min-height:44px;padding:9px}button{cursor:pointer}button:focus-visible,input:focus-visible,select:focus-visible{outline:2px solid #e9c68a}button[aria-pressed=true]{border-color:#e9c68a;background:#39413e}.buttons,.markers{display:flex;gap:7px;flex-wrap:wrap;margin:12px 0}.buttons button{flex:1}.markers button{font-size:12px;min-height:38px}.filters{display:grid;gap:8px}.list{display:grid;gap:6px;max-height:580px;overflow:auto}.clip{text-align:left;width:100%;line-height:1.35}.clip small{display:block}.facts{border-top:1px solid #3c4b5a;padding-top:10px;font-size:13px;overflow-wrap:anywhere}footer{border-top:1px solid #3c4b5a;margin-top:24px;padding-top:12px}@media(max-width:800px){main{padding:12px}.layout{grid-template-columns:1fr}.list{max-height:320px}}
</style><main><header><strong>TARVOKA / EVIDENCIA NATIVA</strong><h1>Animaciones con sonido</h1><p id="source"></p><p>Capturas originales con audio del motor. Revisión sin conexión, sin modificar los MP4.</p></header><div class="layout"><section><h2 id="unit"></h2><p id="action"></p><video id="video" controls playsinline preload="metadata" aria-label="Captura de Godot"></video><div class="buttons"><button id="prev">Anterior</button><button id="next">Siguiente</button><button id="repeat" aria-pressed="false">Repetir: no</button></div><p>Marcadores nativos: pulsa para revisar el instante del efecto.</p><div class="markers" id="markers"></div><div class="facts" id="facts"></div></section><aside><div class="filters"><label for="kind">Tipo de captura</label><select id="kind"><option value="">Todas</option><option>Estudio</option><option>Táctico</option></select><label for="query">Buscar unidad, acción o efecto</label><input type="search" id="query" placeholder="G11, fire_loop…"></div><p id="count" aria-live="polite"></p><div id="list" class="list"></div></aside></div><footer><small>QA audiovisual, no juego interactivo ni versión publicada. El nivel de energía cerca de un marcador no aísla cada efecto cuando se superponen. Bastión usa un reproductor propio. Las mediciones no constituyen aprobación acústica comercial ni prueba en Android.</small></footer></main><script id="data" type="application/json">__DATA__</script><script>
const data=JSON.parse(document.getElementById('data').textContent), clips=data.clips, $=id=>document.getElementById(id), video=$('video');let current=0,visible=[],url=null;function el(tag,text){let e=document.createElement(tag);e.textContent=text;return e}function list(){let q=$('query').value.toLowerCase().trim(),kind=$('kind').value;visible=clips.map((c,i)=>({c,i})).filter(({c})=>(!kind||c.kind===kind)&&[c.unit,c.action,c.name,...c.markers.map(m=>m.cue)].join(' ').toLowerCase().includes(q)).map(({i})=>i);if(visible.length&&!visible.includes(current))select(visible[0],false);$('count').textContent=visible.length+' / '+clips.length+' capturas';$('list').replaceChildren();for(let i of visible){let c=clips[i],b=el('button',c.unit);b.className='clip';b.setAttribute('aria-pressed',String(i===current));b.append(el('small',c.action+' · '+c.kind));b.onclick=()=>select(i);$('list').append(b)}if(!visible.length)video.pause();$('prev').disabled=$('next').disabled=!visible.length}function select(i,refresh=true){current=i;let c=clips[i];video.pause();if(url)URL.revokeObjectURL(url);const bytes=Uint8Array.from(atob(c.video),x=>x.charCodeAt(0));url=URL.createObjectURL(new Blob([bytes],{type:'video/mp4'}));video.src=url;video.load();$('unit').textContent=c.unit;$('action').textContent=c.action+' · '+c.kind;$('markers').replaceChildren();for(let m of c.markers){let b=el('button',(m.frame/c.fps).toFixed(2)+' s · '+m.cue);b.onclick=()=>{video.currentTime=Math.max(0,m.frame/c.fps-.12);video.play().catch(()=>{})};$('markers').append(b)}if(!c.markers.length)$('markers').append(el('small','Audio original de Bastión; sin marcadores del banco.'));$('facts').replaceChildren(el('div',c.duration_video_s.toFixed(2)+' s · '+c.resolution.join(' × ')+' · pico '+c.peak_dbfs+' dBFS · RMS '+c.rms_dbfs+' dBFS'),el('div','Inicio respecto al marcador: '+(c.first_marker_offset_ms===null?'no disponible':c.first_marker_offset_ms+' ms')),el('div','SHA-256: '+c.sha256));if(refresh)list()}function go(n){if(visible.length)select(visible[(visible.indexOf(current)+n+visible.length)%visible.length])}$('prev').onclick=()=>go(-1);$('next').onclick=()=>go(1);$('repeat').onclick=()=>{video.loop=!video.loop;$('repeat').textContent='Repetir: '+(video.loop?'sí':'no');$('repeat').setAttribute('aria-pressed',String(video.loop))};$('query').oninput=list;$('kind').onchange=list;$('source').textContent='Ejecución '+data.run+' · '+clips.length+' capturas · auditoría aprobada';select(0);
</script></html>'''


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--studio', type=Path, required=True)
    p.add_argument('--tactical', type=Path, required=True)
    p.add_argument('--run', type=int, required=True)
    p.add_argument('--studio-count', type=int, required=True)
    p.add_argument('--tactical-count', type=int, required=True)
    p.add_argument('--output', type=Path, required=True)
    a = p.parse_args()
    rows = collect(a.studio, 'Estudio', a.studio_count) + collect(a.tactical, 'Táctico', a.tactical_count)
    if a.run <= 0 or len({r['name'] for r in rows}) != len(rows):
        raise ValueError('invalid run or duplicate clip names across archives')
    payload = json.dumps({'run': a.run, 'clips': rows}, ensure_ascii=False, separators=(',', ':')).replace('<', '\\u003c')
    a.output.parent.mkdir(parents=True, exist_ok=True)
    a.output.write_text(PAGE.replace('__DATA__', payload), encoding='utf-8')
    print(f'PASS native movie review: {len(rows)} original clips; {a.output.stat().st_size} bytes')


if __name__ == '__main__':
    main()
