#!/usr/bin/env python3
"""Build a portable offline listening kit from the exact OST43 masters."""
import argparse
import csv
import hashlib
import io
import json
from pathlib import Path
import zipfile
from verify_ost43 import verify

PAGE = '''<!doctype html>
<html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>TARVOKA · Revisión OST43</title>
<style>
:root{color-scheme:dark;background:#111a22;color:#edf2f5;font:16px system-ui,sans-serif}body{max-width:1050px;margin:0 auto;padding:24px}h1{font-size:1.8rem;color:#ebc779}p{line-height:1.5}section{background:#1d2a35;padding:18px;border-radius:12px;margin:16px 0}button,select,input{font:inherit;padding:10px;background:#253949;color:#fff;border:1px solid #657d90;border-radius:6px}button{cursor:pointer}button:focus-visible,select:focus-visible{outline:3px solid #ebc779}audio{width:100%;margin:12px 0}label{display:block;margin:8px 0}.controls{display:flex;flex-wrap:wrap;gap:8px}.small{color:#c0cbd4;font-size:.9rem}#track{width:100%;max-width:100%}#info{min-height:3em}#status{color:#ebc779}a{color:#ebc779}textarea{width:100%;min-height:80px;box-sizing:border-box;background:#101a23;color:white;padding:8px;font:inherit}input[type=checkbox]{width:20px;height:20px;vertical-align:middle}
</style>
<h1>TARVOKA · OST43</h1><p>43 composiciones originales · 66 min 33 s. Revisión artística sin alterar los archivos. Extrae todo el ZIP antes de abrir esta página. No requiere Internet.</p>
<section><label for="category">Categoría</label><select id="category"><option value="">Todas</option></select><label for="track">Composición</label><select id="track"></select><p id="info"></p><audio id="player" controls preload="none"></audio><div class="controls"><button id="prev">Anterior</button><button id="next">Siguiente</button><button id="seam">Escuchar últimos 5 segundos</button><label><input type="checkbox" id="loop"> Repetir</label></div><label><input type="checkbox" id="gain" checked> Aproximar ganancia musical del juego (sin SFX)</label><p class="small">La prueba de bucle usa la función de repetición del navegador, no el motor de Godot. Algunos navegadores móviles ignoran el volumen programático. Si el audio no se reproduce, usa la lista M3U8 con un reproductor compatible con OGG Vorbis.</p><p id="status" role="status"></p></section>
<section><h2>Observaciones de escucha</h2><label for="verdict">Resultado</label><select id="verdict"><option value="">Sin revisar</option><option value="aprobado">Aprobado</option><option value="revisar">Revisar</option></select><label for="notes">Notas de la pista</label><textarea id="notes" placeholder="Motivo, instrumentación, fatiga, transición, unión del bucle…"></textarea><div class="controls"><button id="save">Guardar observación en esta sesión</button><button id="export">Exportar observaciones JSON</button></div><p class="small">Las notas son temporales hasta exportarlas. Ninguna aprobación se genera automáticamente.</p></section>
<script>
const tracks=__TRACKS__, byId=new Map(tracks.map(t=>[t.id,t])), reviews=new Map();
const el=id=>document.getElementById(id), player=el('player'), select=el('track'), category=el('category');
const option=(value,label)=>{const o=document.createElement('option');o.value=value;o.textContent=label;return o};
for(const c of [...new Set(tracks.map(t=>t.category))])category.append(option(c,c));
function gain(){const t=byId.get(select.value);if(t)player.volume=el('gain').checked?Math.min(1,10**((t.gain_db-8)/20)):1;}
function load(){const t=byId.get(select.value);if(!t)return;player.pause();player.src='music/'+t.id+'.ogg';player.loop=t.loop;el('loop').checked=t.loop;gain();el('info').textContent=t.title+' · '+t.context+' · '+Math.round(t.seconds)+' s · '+(t.loop?'Bucle':'Una reproducción');const r=reviews.get(t.id);el('verdict').value=r?.verdict||'';el('notes').value=r?.notes||'';el('status').textContent='';}
function list(){const old=select.value;select.replaceChildren();for(const t of tracks.filter(t=>!category.value||t.category===category.value))select.append(option(t.id,t.title));if([...select.options].some(o=>o.value===old))select.value=old;load();}
function step(n){select.selectedIndex=(select.selectedIndex+n+select.length)%select.length;load();}
category.onchange=list;select.onchange=load;el('prev').onclick=()=>step(-1);el('next').onclick=()=>step(1);el('loop').onchange=()=>player.loop=el('loop').checked;el('gain').onchange=gain;
el('seam').onclick=async()=>{try{if(!Number.isFinite(player.duration)){player.load();await new Promise((ok,bad)=>{player.addEventListener('loadedmetadata',ok,{once:true});player.addEventListener('error',bad,{once:true})});}player.currentTime=Math.max(0,player.duration-5);await player.play();}catch(e){el('status').textContent='No se pudo reproducir. Abre la pista en un reproductor OGG.';}};
player.onerror=()=>el('status').textContent='El navegador no pudo cargar el OGG. Comprueba que el ZIP está extraído.';
function save(){const t=byId.get(select.value);if(!t)return;reviews.set(t.id,{id:t.id,sha256:t.sha256,verdict:el('verdict').value,notes:el('notes').value});el('status').textContent='Observación guardada en esta sesión.';}
el('save').onclick=save;el('export').onclick=()=>{save();const data={schema:1,scope:'manual listening',reviews:[...reviews.values()]};const url=URL.createObjectURL(new Blob([JSON.stringify(data,null,2)+'\\n'],{type:'application/json'}));const a=document.createElement('a');a.href=url;a.download='TARVOKA_OST43_observaciones.json';a.click();setTimeout(()=>URL.revokeObjectURL(url),1000);};list();
</script></html>'''


def build(repo, output):
    receipt = verify(repo)
    manifest = json.loads((repo / 'assets/audio/music/soundtrack_manifest.json').read_text(encoding='utf-8'))
    tracks = manifest['tracks']
    expected = {t['id']: t for t in receipt['tracks']}
    if set(expected) != {t['id'] for t in tracks} or len(tracks) != 43:
        raise ValueError('Incorrect original catalog')
    payload = json.dumps([{k: t[k] for k in ('id', 'title', 'category', 'context', 'seconds', 'loop', 'gain_db', 'sha256')} for t in tracks], ensure_ascii=True).replace('<', '\\u003c')
    page = PAGE.replace('__TRACKS__', payload)
    playlist = ['#EXTM3U']
    table = io.StringIO(newline='')
    writer = csv.writer(table, delimiter='\t', lineterminator='\n')
    writer.writerow(['id', 'title', 'category', 'sha256', 'verdict', 'notes'])
    for t in tracks:
        playlist.extend([f"#EXTINF:{round(t['seconds'])},{t['title']}", f"music/{t['id']}.ogg"])
        writer.writerow([t['id'], t['title'], t['category'], t['sha256'], '', ''])
    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        raise FileExistsError(output)
    with zipfile.ZipFile(output, 'x', compression=zipfile.ZIP_STORED) as z:
        for t in tracks:
            name = t['id'] + '.ogg'
            data = (repo / 'assets/audio/music' / name).read_bytes()
            if hashlib.sha256(data).hexdigest() != expected[t['id']]['sha256']:
                raise ValueError('Original changed: ' + name)
            z.writestr('music/' + name, data)
        z.writestr('index.html', page)
        z.writestr('TARVOKA_OST43.m3u8', '\n'.join(playlist) + '\n')
        z.writestr('observaciones.tsv', table.getvalue())
        z.writestr('manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    with zipfile.ZipFile(output) as z:
        if len(z.namelist()) != 47 or z.testzip() is not None:
            raise ValueError('Incomplete review archive')
        for t in tracks:
            if hashlib.sha256(z.read('music/' + t['id'] + '.ogg')).hexdigest() != t['sha256']:
                raise ValueError('Review archive identity mismatch')
    print(f'PASS OST43 review kit: {len(tracks)} exact masters, {output.stat().st_size} bytes')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo', type=Path)
    p.add_argument('output', type=Path)
    args = p.parse_args()
    build(args.repo.resolve(), args.output.resolve())
