'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const probe=require('./studio_sfx_web_probe.cjs');
const worklet=require('./studio_sfx_web_worklet.cjs');
const root=process.env.CORE_WEB_OUT,base=process.env.CORE_WEB_BASE;
assert(root&&base&&process.env.EXPECTED_SOURCE&&process.env.EXPECTED_BUNDLE);
const hash=b=>createHash('sha256').update(b).digest('hex');
// action, audible, master/music/effects, accepted fresh motor (if applicable)
const cases=[
  ['music_zero',false,100,0,100],
  ['fx',true,100,0,100,true],
  ['master_zero',false,0,0,100],
  ['fx',false,0,0,100,false],
  ['master_full',false,100,0,100],
  ['fx',true,100,0,100,true],
  ['effects_zero',false,100,0,0],
  ['music_full',true,100,100,0],
  ['music_zero',false,100,0,0],
  ['fx',false,100,0,0,false],
  ['env',true,100,0,0],
  ['master_zero',false,0,0,0],
  ['master_full',false,100,0,0],
  ['env',true,100,0,0],
  ['stop',false,100,0,0],
  ['prior',true,100,0,0],
  ['master_zero',true,0,0,0],
  ['stop',false,0,0,0],
  ['master_full',false,100,0,0],
  ['effects_full',false,100,0,100],
  ['fx',true,100,0,100,true],
  ['stop',false,100,0,100]
];
function buses(s){
  assert(s.ok&&s.master_unchanged&&s.prior_unchanged);
  assert.equal(s.standalone_fx,73);
  assert.equal(s.effective_fx,s.preferences.effects);
  const r=s.routes;
  assert.deepEqual(Object.keys(r).sort(),['TarvokaAmbience','TarvokaEffects','TarvokaMaster','TarvokaMusic','TarvokaSFX']);
  assert.equal(new Set(Object.values(r).map(b=>b.index)).size,5);
  assert.equal(r.TarvokaMaster.send,'Master');
  for(const k of ['TarvokaSFX','TarvokaAmbience','TarvokaMusic','TarvokaEffects'])assert.equal(r[k].send,'TarvokaMaster');
  assert.equal(r.TarvokaSFX.muted,s.preferences.master===0||s.preferences.effects===0);
  assert.equal(r.TarvokaAmbience.muted,s.preferences.master===0);
}
(async()=>{
  const bytes=await fetch(new URL('index.pck',base));assert(bytes.ok);
  assert.equal(hash(Buffer.from(await bytes.arrayBuffer())),process.env.EXPECTED_BUNDLE);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [name,width,height,touch] of [['desktop',640,480,false],['touch',800,600,true]]){
      const p=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch});
      const rows=[],errors=[];let state;
      try{
        p.on('pageerror',e=>errors.push(String(e)));
        p.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Assertion failed/.test(m.text()))errors.push(m.text());});
        await p.addInitScript(worklet.installStudioWorkletProbe,worklet.meterSource());
        assert((await p.goto(base,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await p.waitForFunction(()=>window.__tarvokaJointAudio?.action==='ready',null,{timeout:120000});
        state=await p.evaluate(()=>window.__tarvokaJointAudio);buses(state);assert.equal(state.serial,0);
        const begin=()=>p.evaluate(()=>window.__tarvokaAudioProbe.begin());
        const report=()=>p.evaluate(()=>window.__tarvokaAudioProbe.report());
        async function tap(action){
          const b=await p.locator('#canvas').boundingBox(),xy=state.controls[action],n=state.serial;
          assert(b&&xy&&xy.every(v=>v>0&&v<1));
          const x=b.x+b.width*xy[0],y=b.y+b.height*xy[1];
          assert(await p.evaluate(({x,y})=>document.elementFromPoint(x,y)===document.querySelector('#canvas'),{x,y}));
          if(touch)await p.touchscreen.tap(x,y);else await p.mouse.click(x,y);
          await p.waitForFunction(n=>window.__tarvokaJointAudio?.serial>n,n,{timeout:10000});
          state=await p.evaluate(()=>window.__tarvokaJointAudio);
          assert.equal(state.serial,n+1);assert.equal(state.action,action);buses(state);
        }
        await tap('music');await p.waitForTimeout(650);await begin();await p.waitForTimeout(500);
        const unlock=await report();assert.equal(unlock.mode,'worklet');probe.requireSignal(unlock);
        fs.writeFileSync(path.join(root,name+'-unlock.json'),JSON.stringify(unlock,null,2));
        for(let i=0;i<cases.length;i++){
          const [action,audible,master,music,effects,accepted]=cases[i];
          await tap(action);
          assert.deepEqual(state.preferences,{master,music,effects});
          if(accepted!==undefined)assert.equal(state.accepted,accepted);
          await p.waitForTimeout(action==='env'?1400:400);
          await begin();await p.waitForTimeout(550);
          const raw=await report(),filename=name+'-'+String(i).padStart(2,'0')+'-'+action+'.json',data=Buffer.from(JSON.stringify(raw,null,2));
          fs.writeFileSync(path.join(root,filename),data);
          assert.equal(raw.mode,'worklet');
          const summary=audible?probe.requireSignal(raw):probe.requireQuiet(raw,{requireActive:true});
          if(!audible)assert.equal(summary.peak,0,'residual actual audio');
          assert(summary.peak<=1,'actual destination overload');
          rows.push({action,audible,state,summary,filename,sha256:hash(data)});
          console.log('PASS joint Web '+name+' '+i+' '+action+' peak='+summary.peak);
        }
        assert.deepEqual(errors,[]);reports.push({name,width,height,touch,rows});
      }catch(e){fs.writeFileSync(path.join(root,name+'-failure.json'),JSON.stringify({error:String(e),state,errors,rows},null,2));await p.screenshot({path:path.join(root,name+'-failure.png')}).catch(()=>{});throw e;}
      finally{await p.close();}
    }
  }finally{await browser.close();}
  fs.writeFileSync(path.join(root,'receipt.json'),JSON.stringify({status:'PASS_REFERENCE_ONLY',source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,reports},null,2));
  console.log('PASS joint Web reference: 44 native desktop/touch windows');
})().catch(e=>{console.error(e);process.exitCode=1;});
