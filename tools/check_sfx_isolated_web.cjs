'use strict';
// Observe real exported Godot output. Browser never drives an audio API.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const probe=require('./studio_sfx_web_probe.cjs');
const worklet=require('./studio_sfx_web_worklet.cjs');
const root=process.env.CORE_WEB_OUT;
const base=process.env.CORE_WEB_BASE;
assert(root&&base&&process.env.EXPECTED_SOURCE&&process.env.EXPECTED_BUNDLE);
fs.mkdirSync(root,{recursive:true});
const hash=b=>createHash('sha256').update(b).digest('hex');
const cases=[
  {action:'start_fx',sound:true,handle:true,fx:false,env:false},
  {action:'mute_fx',sound:false,fx:true,env:false},
  {action:'start_fx',sound:false,handle:false,fx:true,env:false},
  {action:'start_env',sound:true,fx:true,env:false,ambient:true},
  {action:'mute_env',sound:false,fx:true,env:true},
  {action:'restore_env',sound:false,fx:true,env:false},
  {action:'start_env',sound:true,fx:true,env:false,ambient:true},
  {action:'stop',sound:false,fx:true,env:false},
  {action:'restore_fx',sound:false,fx:false,env:false},
  {action:'start_fx',sound:true,handle:true,fx:false,env:false},
  {action:'stop',sound:false,fx:false,env:false},
  {action:'start_other',sound:true,fx:false,env:false},
  {action:'stop',sound:false,fx:false,env:false}
];
function buses(s){
  assert.equal(s.master_index,0);assert(s.master_unchanged&&s.prior_unchanged);
  assert.equal(s.prior,s.initial);assert.equal(s.effects,s.initial+1);
  assert.equal(s.ambience,s.initial+2);assert.equal(s.count,s.initial+3);
  assert.equal(s.fx_route,'Master');assert.equal(s.env_route,'Master');
}
(async()=>{
  const raw=await fetch(new URL('index.pck',base));assert(raw.ok);
  assert.equal(hash(Buffer.from(await raw.arrayBuffer())),process.env.EXPECTED_BUNDLE);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [name,width,height,touch] of [['desktop',640,480,false],['touch',800,600,true]]){
      const p=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch});
      const errors=[],rows=[];let state;
      try{
        p.on('pageerror',e=>errors.push(String(e)));
        p.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Assertion failed/.test(m.text()))errors.push(m.text());});
        await p.addInitScript(worklet.installStudioWorkletProbe,worklet.meterSource());
        assert((await p.goto(base,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await p.waitForFunction(()=>window.__tarvokaCoreAudio?.action==='ready',null,{timeout:120000});
        state=await p.evaluate(()=>window.__tarvokaCoreAudio);buses(state);
        assert.equal(state.serial,0);assert.equal(state.fx_muted,false);assert.equal(state.env_muted,false);
        const begin=()=>p.evaluate(()=>window.__tarvokaAudioProbe.begin());
        const report=()=>p.evaluate(()=>window.__tarvokaAudioProbe.report());
        async function tap(action){
          const b=await p.locator('#canvas').boundingBox(),xy=state.controls[action];assert(b&&xy&&xy.every(x=>x>0&&x<1));
          const x=b.x+b.width*xy[0],y=b.y+b.height*xy[1],n=state.serial;
          assert(await p.evaluate(({x,y})=>document.elementFromPoint(x,y)===document.querySelector('#canvas'),{x,y}),'native control obstructed');
          if(touch)await p.touchscreen.tap(x,y);else await p.mouse.click(x,y);
          await p.waitForFunction(n=>window.__tarvokaCoreAudio?.serial>n,n,{timeout:10000});
          state=await p.evaluate(()=>window.__tarvokaCoreAudio);
          assert.equal(state.serial,n+1);assert.equal(state.action,action);assert.equal(state.ok,true);buses(state);
        }
        // Real first user gesture; no autoplay override. An indefinite native
        // loop permits observation after the browser starts its audio context.
        await tap('start_fx');await p.waitForTimeout(500);await begin();await p.waitForTimeout(500);
        let m=await report();fs.writeFileSync(path.join(root,name+'-unlock.json'),JSON.stringify(m,null,2));
        assert.equal(m.mode,'worklet');probe.requireSignal(m);
        await tap('stop');await p.waitForTimeout(350);
        for(let i=0;i<cases.length;i++){
          const c=cases[i],before=state.started.length;
          await tap(c.action);await p.waitForTimeout(c.ambient?1300:350);
          await begin();await p.waitForTimeout(500);
          const data=await report(),filename=name+'-'+String(i).padStart(2,'0')+'-'+c.action+'.json';
          const bytes=Buffer.from(JSON.stringify(data,null,2));fs.writeFileSync(path.join(root,filename),bytes);
          assert.equal(data.mode,'worklet');
          assert.equal(state.fx_muted,c.fx);assert.equal(state.env_muted,c.env);
          if(c.handle!==undefined){
            assert.equal(state.handle,c.handle);
            assert.equal(state.started.length-before,c.handle?1:0);
            if(c.handle)assert.equal(state.engine_source,'baked');
          }
          if(c.ambient)assert.equal(state.rain_source,'baked');
          const summary=c.sound?probe.requireSignal(data):probe.requireQuiet(data,{requireActive:true});
          rows.push({action:c.action,expected_signal:c.sound,state,filename,sha256:hash(bytes),summary});
          console.log('PASS isolated Web '+name+' '+i+' '+c.action+' signal='+c.sound);
        }
        // Start notification reentrancy is observed inside the native button
        // handler, before the next process tick. Then inspect destination
        // output independently. Never drive the browser audio controls.
        for(const replace of [false,true]){
          const action=replace?'started_replace':'started_mute';
          const before=state.started.length;
          await tap(action);
          assert.equal(state.handle,false,'stale started handle returned');
          assert.equal(state.started_mute_saved,true);
          assert.equal(state.nested_handle,replace);
          assert.deepEqual(state.live_cues,replace?['engine_tracked']:[]);
          assert.equal(state.managed_count,replace?1:0);
          assert.deepEqual(state.started.slice(before),replace?['engine_wheeled','engine_tracked']:['engine_wheeled']);
          assert.equal(state.fx_muted,false);
          assert.equal(state.env_muted,false);
          await p.waitForTimeout(350);await begin();await p.waitForTimeout(500);
          const data=await report(),filename=name+'-'+action+'.json';
          const bytes=Buffer.from(JSON.stringify(data,null,2));fs.writeFileSync(path.join(root,filename),bytes);
          assert.equal(data.mode,'worklet');
          const summary=replace?probe.requireSignal(data):probe.requireQuiet(data,{requireActive:true});
          if(!replace)assert.equal(summary.peak,0,'retired start left residual mix');
          rows.push({action,expected_signal:replace,state,filename,sha256:hash(bytes),summary});
          console.log('PASS isolated Web '+name+' '+action+' signal='+replace);
          await tap('stop');assert.equal(state.managed_count,0);
          assert.deepEqual(state.live_cues,[]);
        }
        // Capture before the native click: an observation starting after
        // acknowledgement could miss an overloaded initial transient.
        for(const [action,voices] of [['burst8',8],['burst16',16],['burst_staggered',8]]){
          const before=state.started.length;
          await begin();await tap(action);
          const serial=state.serial;
          await p.waitForFunction(n=>window.__tarvokaCoreAudio?.burst_complete===n,serial,{timeout:10000});
          state=await p.evaluate(()=>window.__tarvokaCoreAudio);
          assert.equal(state.serial,serial);assert.equal(state.burst_count,voices);
          assert.equal(state.started.length-before,voices);assert.equal(state.managed_count,voices);
          await p.waitForTimeout(1800);
          const data=await report(),filename=name+'-'+action+'-headroom.json';
          const bytes=Buffer.from(JSON.stringify(data,null,2));fs.writeFileSync(path.join(root,filename),bytes);
          assert.equal(data.mode,'worklet');const summary=probe.requireSignal(data);
          assert.equal(summary.observed_samples,summary.sample_count,'headroom observation interrupted');
          assert(summary.peak<=0.90,'actual destination peak exceeds headroom: '+summary.peak);
          rows.push({action,expected_signal:true,state,filename,sha256:hash(bytes),summary});
          console.log('PASS isolated Web '+name+' '+action+' peak='+summary.peak);
          await tap('stop');assert.equal(state.managed_count,0,'old reservations after stop');
          await p.waitForTimeout(350);await begin();await p.waitForTimeout(500);
          const quiet=await report(),quietName=name+'-'+action+'-stopped.json',raw=Buffer.from(JSON.stringify(quiet,null,2));
          fs.writeFileSync(path.join(root,quietName),raw);assert.equal(quiet.mode,'worklet');
          const silence=probe.requireQuiet(quiet,{requireActive:true});assert.equal(silence.peak,0,'residual mix after stop');
          rows.push({action:'stop-after-'+action,expected_signal:false,state,filename:quietName,sha256:hash(raw),summary:silence});
        }
        assert.deepEqual(errors,[]);reports.push({name,width,height,touch,rows});
      }catch(error){
        fs.writeFileSync(path.join(root,name+'-failure.json'),JSON.stringify({error:String(error),state,errors,rows},null,2));
        await p.screenshot({path:path.join(root,name+'-failure.png')}).catch(()=>{});throw error;
      }finally{await p.close();}
    }
  }finally{await browser.close();}
  fs.writeFileSync(path.join(root,'receipt.json'),JSON.stringify({status:'PASS',scope:'isolated production audio modules, not shared studio',source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,reports},null,2));
  console.log('PASS isolated Web native mixer: 42 real desktop/touch signal, silence, reentrant retirement and headroom windows');
})().catch(e=>{console.error(e);process.exitCode=1;});
