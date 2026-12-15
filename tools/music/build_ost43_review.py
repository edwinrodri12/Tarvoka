#!/usr/bin/env python3
"""Build a portable offline listening kit from the exact OST43 masters."""
import argparse
import csv
import hashlib
import io
import json
import os
import tempfile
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
<section><h2>Observaciones de escucha</h2><label for="verdict">Resultado</label><select id="verdict"><option value="">Sin revisar</option><option value="aprobado">Aprobado</option><option value="revisar">Revisar</option></select><label for="notes">Notas de la pista</label><textarea id="notes" maxlength="4000" placeholder="Motivo, instrumentación, fatiga, transición, unión del bucle…"></textarea><div class="controls"><button id="save">Guardar observación en esta sesión</button><button id="export">Exportar observaciones JSON</button></div><label for="import">Recuperar una sesión exportada</label><input id="import" type="file" accept="application/json,.json"><p id="progress" role="status"></p><p id="review_status" role="status"></p><p class="small">Los cambios se conservan al navegar durante esta sesión. Exporta antes de cerrar; importa el JSON al volver. Una observación no constituye aprobación de publicación.</p></section>
<script>
const tracks=__TRACKS__, byId=new Map(tracks.map(t=>[t.id,t])), reviews=new Map();
const el=id=>document.getElementById(id), player=el('player'), select=el('track'), category=el('category');
let loadedId='', generation=0;
// REVIEW_CORE_BEGIN
function parseReviews(raw, catalog){
    const data=JSON.parse(raw), keys=(obj,want)=>obj!==null&&typeof obj==='object'&&!Array.isArray(obj)&&Object.keys(obj).sort().join('|')===want;
    if(!keys(data,'reviews|schema|scope')||data.schema!==1||data.scope!=='manual listening'||!Array.isArray(data.reviews)||data.reviews.length>catalog.size)throw Error('Formato de revisión inválido');
    const incoming=new Map();
    for(const row of data.reviews){
        if(!keys(row,'id|notes|sha256|verdict')||typeof row.id!=='string'||!catalog.has(row.id)||incoming.has(row.id)||row.sha256!==catalog.get(row.id).sha256||!['','aprobado','revisar'].includes(row.verdict)||typeof row.notes!=='string'||Array.from(row.notes).length>4000||row.notes.includes(String.fromCharCode(0)))throw Error('Pista, hash o nota inválidos');
        incoming.set(row.id,{id:row.id,sha256:row.sha256,verdict:row.verdict,notes:row.notes});
    }
    return incoming;
}
function mergeReviews(current,incoming){
    const merged=new Map(current);
    for(const [id,row] of incoming){
        const old=merged.get(id);
        if(old&&(old.verdict!==row.verdict||old.notes!==row.notes))throw Error('Conflicto de observaciones: '+id+'. Exporta la sesión actual antes de sustituirla.');
        merged.set(id,row);
    }
    return merged;
}
// REVIEW_CORE_END
function progress(){let marked=0,flagged=0;for(const r of reviews.values()){if(r.verdict)marked++;if(r.verdict==='revisar')flagged++;}el('progress').textContent=`${marked} de ${tracks.length} pistas con resultado · ${flagged} marcadas para revisar`;}
function capture(){const t=byId.get(loadedId);if(!t)return;const verdict=el('verdict').value,notes=el('notes').value;if(verdict||notes)reviews.set(t.id,{id:t.id,sha256:t.sha256,verdict,notes});else reviews.delete(t.id);progress();}
const option=(value,label)=>{const o=document.createElement('option');o.value=value;o.textContent=label;return o};
for(const c of [...new Set(tracks.map(t=>t.category))])category.append(option(c,c));
function gain(){const t=byId.get(select.value);if(t)player.volume=el('gain').checked?Math.min(1,10**((t.gain_db-8)/20)):1;}
function load(){capture();const t=byId.get(select.value);if(!t)return;loadedId=t.id;generation++;player.pause();player.src='music/'+t.id+'.ogg';player.loop=t.loop;el('loop').checked=t.loop;gain();el('info').textContent=t.title+' · '+t.context+' · '+Math.round(t.seconds)+' s · '+(t.loop?'Bucle':'Una reproducción');const r=reviews.get(t.id);el('verdict').value=r?.verdict||'';el('notes').value=r?.notes||'';el('status').textContent='';progress();}
function list(){const old=select.value;select.replaceChildren();for(const t of tracks.filter(t=>!category.value||t.category===category.value))select.append(option(t.id,t.title));if([...select.options].some(o=>o.value===old))select.value=old;load();}
function step(n){select.selectedIndex=(select.selectedIndex+n+select.length)%select.length;load();}
category.onchange=list;select.onchange=load;el('prev').onclick=()=>step(-1);el('next').onclick=()=>step(1);el('loop').onchange=()=>player.loop=el('loop').checked;el('gain').onchange=gain;
el('seam').onclick=async()=>{const token=generation;try{if(!Number.isFinite(player.duration)){await new Promise((ok,bad)=>{let timer;const finish=(error)=>{clearTimeout(timer);player.removeEventListener('loadedmetadata',ready);player.removeEventListener('error',failed);error?bad(error):ok();};const ready=()=>finish(),failed=()=>finish(Error('audio'));player.addEventListener('loadedmetadata',ready);player.addEventListener('error',failed);timer=setTimeout(failed,10000);player.load();});}if(token!==generation)return;player.currentTime=Math.max(0,player.duration-5);await player.play();}catch(e){if(token===generation)el('status').textContent='No se pudo reproducir. Abre la pista en un reproductor OGG.';}};
player.onerror=()=>el('status').textContent='El navegador no pudo cargar el OGG. Comprueba que el ZIP está extraído.';
function save(){capture();el('review_status').textContent='Observación guardada en esta sesión.';}
el('verdict').onchange=capture;el('notes').oninput=capture;
el('import').onchange=async()=>{const input=el('import'),file=input.files[0];if(!file)return;try{if(file.size>2*1024*1024)throw Error('Archivo demasiado grande');const incoming=parseReviews(await file.text(),byId);capture();const merged=mergeReviews(reviews,incoming);reviews.clear();for(const [id,row] of merged)reviews.set(id,row);const r=reviews.get(loadedId);el('verdict').value=r?.verdict||'';el('notes').value=r?.notes||'';progress();el('review_status').textContent='Sesión recuperada sin modificar las aprobaciones documentadas.';}catch(e){el('review_status').textContent=e.message;}finally{input.value='';}};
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
    if output.exists() or output.is_symlink():
        raise FileExistsError(output)
    # Stage on the same filesystem; never expose an incomplete review ZIP.
    fd, temporary = tempfile.mkstemp(prefix='.ost43-review-', suffix='.zip', dir=output.parent)
    os.close(fd)
    staged = Path(temporary)
    try:
        def put(z, name, data):
            # Stable metadata plus stored OGG bytes yields repeatable archives.
            entry = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            entry.compress_type = zipfile.ZIP_STORED
            z.writestr(entry, data)

        with zipfile.ZipFile(staged, 'w', compression=zipfile.ZIP_STORED) as z:
            for t in tracks:
                name = t['id'] + '.ogg'
                data = (repo / 'assets/audio/music' / name).read_bytes()
                if hashlib.sha256(data).hexdigest() != expected[t['id']]['sha256'] or t['sha256'] != expected[t['id']]['sha256']:
                    raise ValueError('Original changed: ' + name)
                put(z, 'music/' + name, data)
            put(z, 'index.html', page)
            put(z, 'TARVOKA_OST43.m3u8', '\n'.join(playlist) + '\n')
            put(z, 'observaciones.tsv', table.getvalue())
            put(z, 'manifest.json', json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
        with zipfile.ZipFile(staged) as z:
            names = z.namelist()
            wanted = {'music/' + t['id'] + '.ogg' for t in tracks} | {'index.html', 'TARVOKA_OST43.m3u8', 'observaciones.tsv', 'manifest.json'}
            if len(names) != 47 or set(names) != wanted or z.testzip() is not None:
                raise ValueError('Incomplete review archive')
            for t in tracks:
                if hashlib.sha256(z.read('music/' + t['id'] + '.ogg')).hexdigest() != t['sha256']:
                    raise ValueError('Review archive identity mismatch')
        # A hard link publishes atomically without replacing a concurrent file.
        # If the destination filesystem does not support hard links, fail safely.
        os.link(staged, output)
    finally:
        staged.unlink(missing_ok=True)
    print(f'PASS OST43 review kit: {len(tracks)} exact masters, {output.stat().st_size} bytes')


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('repo', type=Path)
    p.add_argument('output', type=Path)
    args = p.parse_args()
    build(args.repo.resolve(), args.output.absolute())
