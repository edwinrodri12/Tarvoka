#!/usr/bin/env python3
"""Real Chromium OfflineAudioContext using exact Godot 4.3 Bus JS and game PCM.
Not a GDScript/gameplay run or physical speaker test. Requires Python playwright.
"""
import argparse
import base64
import json
import math
from pathlib import Path
import struct
from playwright.sync_api import sync_playwright
from audit_native_audio_pcm import pcm_resource, sha
from audit_web_pck_audio_identity import PREFIX, audit, index, member

JS = r'''async ({code, inputs}) => {
  const names=['Master','TarvokaSFX','TarvokaAmbience','TarvokaMaster','TarvokaMusic','TarvokaEffects','Foreign'];
  const parent='TarvokaMaster',fx='TarvokaSFX',amb='TarvokaAmbience';
  function require(ok,msg){if(!ok)throw new Error(msg);}
  async function render(spec){
    const bytes=Uint8Array.from(atob(inputs[spec.cue]),c=>c.charCodeAt(0));
    const view=new DataView(bytes.buffer),frames=bytes.length/2;
    const ctx=new OfflineAudioContext(1,frames,22050);
    const GodotAudio={buses:[],ctx,db_to_linear:v=>10**(v/20),linear_to_db:v=>20*Math.log10(v)};
    GodotAudio.Bus=new Function('GodotAudio','return ('+code+')')(GodotAudio);
    const B=GodotAudio.Bus; B.setCount(names.length);
    const native=names.slice(),originalMaster=B.getBus(0);
    const byName=new Map(names.map((n,i)=>[n,B.getBus(i)]));
    function id(name){return native.indexOf(name);}
    function send(name,target){B.getBus(id(name)).setSend(B.getBus(id(target)));}
    send('TarvokaMusic',parent);send('TarvokaEffects',parent);
    // Same strictly rightward moves as the GDScript correction; native
    // AudioServer::move_bus inserts at to-1 when to > from.
    for(const name of [fx,amb]){
      const from=id(name),to=native.length;
      if(from<to-1){const [bus]=native.splice(from,1);native.splice(to-1,0,bus);B.move(from,to);}
    }
    require(B.getBus(0)===originalMaster,'Master displaced');
    require(native.every((n,i)=>B.getBus(i)===byName.get(n)),'native/JS layout mismatch');
    require(id(fx)>id(parent)&&id(amb)>id(parent),'invalid tactical order');
    for(const n of [fx,amb])send(n,spec.fallback?'Master':parent);
    const p=B.getBus(id(parent));p.setVolumeDb(spec.master?20*Math.log10(spec.master/100):-80);p.mute(!spec.master);
    for(const [name,value] of [[fx,spec.effects],[amb,spec.ambience]]){
      const bus=B.getBus(id(name));bus.setVolumeDb(value?20*Math.log10(value/100):-80);bus.mute(!value||(!spec.master&&!spec.fallback));
    }
    const buffer=ctx.createBuffer(1,frames,22050),samples=buffer.getChannelData(0);
    let input2=0;
    for(let i=0;i<frames;i++){samples[i]=view.getInt16(i*2,true)/32768;input2+=samples[i]*samples[i];}
    const source=ctx.createBufferSource();source.buffer=buffer;
    // Real browser nodes, same sample-node connection used by the engine.
    B.getBus(id(spec.bus)).addSampleNode({getOutputNode:()=>source});source.start();
    const output=(await ctx.startRendering()).getChannelData(0);
    let sum2=0,peak=0;for(const v of output){require(Number.isFinite(v),'nonfinite WebAudio sample');sum2+=v*v;peak=Math.max(peak,Math.abs(v));}
    const inputRms=Math.sqrt(input2/frames),rms=Math.sqrt(sum2/frames);
    const expected=(spec.fallback||spec.bus==='Foreign'?1:spec.master/100)*(spec.bus===fx?spec.effects/100:spec.bus===amb?spec.ambience/100:1);
    const ratio=rms/inputRms;require(Math.abs(ratio-expected)<0.00001,'wrong rendered gain '+JSON.stringify({spec,ratio,expected}));
    require(peak<=1,'clipped WebAudio sample');
    return {...spec,frames,input_rms:inputRms,output_rms:rms,peak,ratio,expected};
  }
  const cases=[];
  for(const [bus,cue] of [[fx,'engine_tracked'],[amb,'rain']])for(const master of [100,50,25,0])cases.push({bus,cue,master,effects:100,ambience:100,fallback:false});
  for(const [bus,cue,effects,ambience] of [[fx,'engine_tracked',50,100],[fx,'engine_tracked',0,100],[amb,'rain',0,100],[amb,'rain',100,25],[amb,'rain',100,0]])cases.push({bus,cue,master:50,effects,ambience,fallback:false});
  for(const [bus,cue] of [[fx,'engine_tracked'],[amb,'rain']])cases.push({bus,cue,master:0,effects:100,ambience:100,fallback:true});
  for(const bus of ['TarvokaMusic','TarvokaEffects','Foreign'])cases.push({bus,cue:'rain',master:25,effects:100,ambience:100,fallback:false});
  const rows=[];for(const spec of cases)rows.push(await render(spec));
  return rows;
}'''


def run(engine_js, pck, reference, chromium, output):
    pack_report = audit(pck, reference)
    js = engine_js.read_text()
    start = js.index('Bus:class Bus{')
    end = js.index('},sampleFinishedCallback:', start)
    code = js[start+4:end+1]
    inputs, hashes = {}, {}
    with pck.open('rb') as pack:
        rows = index(pack)
        for cue in ('engine_tracked', 'rain'):
            raw = member(pack, rows[PREFIX+cue+'.res'])
            row = pcm_resource(raw)
            offset = raw.index(struct.pack('<III', 2, 31, row['bytes']))+12
            pcm = raw[offset:offset+row['bytes']]
            if sha(pcm) != row['pcm_sha256'] or not row['loop']:
                raise ValueError('wrong certified loop: '+cue)
            inputs[cue] = base64.b64encode(pcm).decode()
            hashes[cue] = row['pcm_sha256']
    with sync_playwright() as pw:
        browser = pw.chromium.launch(executable_path=str(chromium), headless=True, args=['--no-sandbox'])
        try:
            page = browser.new_page()
            rows = page.evaluate(JS, {'code': code, 'inputs': inputs})
            version = browser.version
        finally:
            browser.close()
    if len(rows) != 18 or any(not math.isfinite(row['ratio']) or abs(row['ratio']-row['expected']) >= 0.00001 for row in rows):
        raise ValueError('browser gain cases differ')
    result = {'status':'PASS_REAL_CHROMIUM_OFFLINE_AUDIO_BUS_GAIN','engine_js_sha256':sha(engine_js.read_bytes()),'bus_class_sha256':sha(code.encode()),'pck_sha256':pack_report['pck_sha256'],'pcm_identity_sha256':pack_report['pcm_identity_sha256'],'cue_pcm_sha256':hashes,'chromium_version':version,'cases':len(rows),'windows':rows,'actual_webaudio_rendered':True,'gameplay_runtime_tested':False,'physical_audio_tested':False}
    output.write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k!='windows'},indent=2))
    for row in rows:
        print(row['bus'],row['master'],row['effects'],row['ambience'],row['fallback'],round(row['ratio'],7))
    return result


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--engine-js',type=Path,required=True);p.add_argument('--pck',type=Path,required=True);p.add_argument('--reference',type=Path,required=True);p.add_argument('--chromium',type=Path,required=True);p.add_argument('--output',type=Path,required=True)
    a=p.parse_args();run(a.engine_js,a.pck,json.loads(a.reference.read_text()),a.chromium,a.output)
