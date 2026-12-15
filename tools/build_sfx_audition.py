#!/usr/bin/env python3
"""Create an offline, single-file Spanish audition from actual exported PCM."""
import argparse
import base64
import hashlib
import html
import json
import math
from pathlib import Path
from export_sfx_reference import RATE, read_wav, specs

PAGE = """<!doctype html><html lang="es"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>TARVOKA | Biblioteca sonora</title>
<style>
*{box-sizing:border-box}body{font:16px system-ui,sans-serif;margin:0;background:#12171d;color:#edf2f6}
main{max-width:900px;margin:auto;padding:24px}h1{margin:4px 0;color:#e8b968}
small,p{color:#b6c0cc}button,input,select{font:inherit;padding:10px;border-radius:8px;border:1px solid #617080;background:#242d38;color:#fff}
button{cursor:pointer}button:focus-visible,input:focus-visible,select:focus-visible{outline:3px solid #e8b968}
.controls{position:sticky;top:0;background:#12171d;padding:12px 0;display:flex;gap:8px;flex-wrap:wrap;z-index:1}
audio{width:100%}#search{flex:1;min-width:120px}#grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,245px),1fr));gap:10px}
article{background:#1e2731;border:1px solid #3e4a57;border-radius:10px;padding:14px;overflow-wrap:anywhere}
article button{width:100%;margin-top:10px;text-align:left}article.active{border-color:#e8b968}
#now{min-height:24px;color:#e8b968}label{display:flex;align-items:center;gap:5px}h2{font-size:18px}
</style><main><small>TARVOKA / CONTROL DE CALIDAD</small><h1>Biblioteca sonora</h1>
<p id="source">__SOURCE__ · __REVISION__</p>
<p>Escucha individual. Los WAV son recursos sin la mezcla, volumen, pitch ni sincronización final del videojuego. No es una grabación del visor.</p>
<div class="controls"><input id="search" type="search" placeholder="Buscar efecto..." aria-label="Buscar efecto">
<select id="filter" aria-label="Tipo"><option value="">Todos</option><option value="shot">Efectos breves</option><option value="loop">Bucles</option></select>
<button id="stop">Detener</button><label><input id="repeat" type="checkbox">Repetir bucles</label>
<audio id="audio" controls preload="none" aria-label="Reproductor de efectos"></audio><div id="now" role="status">Selecciona un efecto.</div></div>
<h2 id="count"></h2><div id="grid"></div></main>
<script id="bank" type="application/json">__DATA__</script>
<script>
const clips=JSON.parse(document.getElementById("bank").textContent);
const audio=document.getElementById("audio"), search=document.getElementById("search"), filter=document.getElementById("filter"), repeat=document.getElementById("repeat"), now=document.getElementById("now"), grid=document.getElementById("grid");
let active=null, token=0;
function stop(){token++;audio.pause();audio.removeAttribute("src");audio.load();active=null;now.textContent="Detenido.";draw()}
async function play(c){const mine=++token;audio.pause();active=c;audio.src="data:audio/wav;base64,"+c.wav;audio.loop=c.loop&&repeat.checked;audio.volume=0.55;now.textContent="Reproduciendo: "+c.id;draw();try{await audio.play()}catch(e){if(mine===token)now.textContent="Pulsa reproducir en el control de audio."}}
function draw(){const term=search.value.toLowerCase().trim();const rows=clips.filter(c=>c.id.includes(term)&&(!filter.value||filter.value===(c.loop?"loop":"shot")));document.getElementById("count").textContent=rows.length+" / "+clips.length+" efectos";grid.replaceChildren();for(const c of rows){const card=document.createElement("article");if(active===c)card.className="active";const name=document.createElement("strong");name.textContent=c.id;const info=document.createElement("p");info.textContent=c.seconds.toFixed(2)+" s · "+(c.loop?"Bucle":"Efecto breve")+" · pico "+c.peak;const button=document.createElement("button");button.textContent="▶ Escuchar";button.setAttribute("aria-label","Escuchar "+c.id);button.onclick=()=>play(c);card.append(name,info,button);grid.append(card)}}
search.oninput=draw;filter.onchange=draw;repeat.onchange=()=>{audio.loop=!!(active&&active.loop&&repeat.checked)};document.getElementById("stop").onclick=stop;audio.onended=()=>{if(active){now.textContent="Finalizado: "+active.id;active=null;draw()}};draw();
</script></html>"""

def build(wavs, output, source, revision, selected=None):
    expected = specs()
    names = list(expected) if selected is None else list(selected)
    if not names or len(names) != len(set(names)) or any(n not in expected for n in names):
        raise ValueError("Invalid cue selection")
    if source == "godot" and selected is not None:
        raise ValueError("Native audition requires the complete bank")
    rows = []
    for name in names:
        path = wavs / (name + ".wav")
        pcm = read_wav(path)
        spec = expected[name]
        if len(pcm) != int(float(spec[0]) * RATE):
            raise ValueError(f"{name}: incorrect PCM length")
        peak = max(map(abs, pcm))
        if not 150 < peak <= 26000:
            raise ValueError(f"{name}: invalid PCM peak")
        raw = path.read_bytes()
        rows.append(dict(id=name, seconds=len(pcm)/RATE, loop=bool(spec[8]), peak=peak,
                         sha256=hashlib.sha256(raw).hexdigest(), wav=base64.b64encode(raw).decode("ascii")))
    label = "WAV exportados por Godot (QA)" if source == "godot" else "Referencia portable (no captura Godot)"
    data = json.dumps(rows, ensure_ascii=True, separators=(",", ":")).replace("<", "\\u003c")
    page = PAGE.replace("__SOURCE__", html.escape(label)).replace("__REVISION__", html.escape(revision)).replace("__DATA__", data)
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(page, encoding="utf-8")
    print(f"PASS audition: {len(rows)} cues; source={source}; {output.stat().st_size} bytes")
    return rows

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--wavs", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--source", choices=("godot","reference"), required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--cue", action="append")
    args = parser.parse_args()
    build(args.wavs, args.output, args.source, args.revision, args.cue)

if __name__ == "__main__":
    main()
