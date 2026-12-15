'use strict';
// Browser observation only: actual canvas clicks and read-only native A04 receipt.
// The existing worklet tees the real Web Audio destination, never creates sound.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const sha=bytes=>crypto.createHash('sha256').update(bytes).digest('hex');
const labels=['idle','move-active','move-paused','move-lod-paused','move-resumed','move-complete',
  'attack-active','attack-paused','attack-resumed','attack-complete',
  'impact-active','impact-paused','impact-resumed','impact-complete','wreck-active','wreck-complete','repair-idle'];
const audible=new Set(['move-active','move-resumed','attack-active','impact-active','wreck-active']);
function checkIdentity(identity,source,bundle){
  assert.match(source,/^[a-f0-9]{40}$/);
  assert.match(bundle,/^[a-f0-9]{64}$/);
  assert.equal(identity.source_commit,source);
  assert.equal(identity.bundle_sha256,bundle);
  assert.equal(identity.files['index.pck'],bundle);
  assert.equal(identity.published,false);
}
function checkHold(a,b){
  assert.equal(a.playback.paused,true);
  assert.equal(b.playback.paused,true);
  assert.equal(a.playback.playback_id,b.playback.playback_id);
  assert.equal(a.playback.progress,b.playback.progress);
  assert.deepEqual(a.pose,b.pose);
}
function checkResume(held,r){
  assert.equal(r.playback.playback_id,held.playback.playback_id);
  assert.equal(r.playback.resumes,held.playback.resumes+1);
  assert.equal(r.playback.paused,false);
}
function checkComplete(r,id){
  assert.equal(r.playback.playback_id,id);
  assert.equal(r.playback.completed_id,id);
  assert.equal(r.playback.playing,false);
  assert.equal(r.playback.paused,false);
}
function checkWindows(receipts){
  assert.deepEqual(Object.keys(receipts),labels);
  for(const [label,r] of Object.entries(receipts)){
    assert.match(r.sha256,/^[a-f0-9]{64}$/);
    assert.equal(r.signal_samples>=2,audible.has(label));
    if(!audible.has(label))assert.equal(r.signal_samples,0);
    assert(r.sample_count>=8);
  }
}
function selfTest(){
  const source='a'.repeat(40),bundle='b'.repeat(64);
  const identity={source_commit:source,bundle_sha256:bundle,files:{'index.pck':bundle},published:false};
  const held={pose:[0,1],playback:{paused:true,playing:false,progress:.4,playback_id:2,resumes:0}};
  const resumed={playback:{paused:false,playing:true,playback_id:2,resumes:1}};
  const complete={playback:{paused:false,playing:false,playback_id:2,completed_id:2}};
  const windows=Object.fromEntries(labels.map(l=>[l,{sha256:'c'.repeat(64),sample_count:12,signal_samples:audible.has(l)?3:0}]));
  checkIdentity(identity,source,bundle);checkHold(held,structuredClone(held));checkResume(held,resumed);checkComplete(complete,2);checkWindows(windows);
  const cases=[
    ()=>checkIdentity({...identity,published:true},source,bundle),
    ()=>checkIdentity({...identity,files:{'index.pck':'d'.repeat(64)}},source,bundle),
    ()=>checkHold(held,{...held,playback:{...held.playback,progress:.5}}),
    ()=>checkResume(held,{playback:{...resumed.playback,playback_id:3}}),
    ()=>checkComplete({...complete,playback:{...complete.playback,completed_id:1}},2),
    ()=>checkWindows({...windows,'move-paused':{...windows['move-paused'],signal_samples:2}}),
    ()=>checkWindows({...windows,'attack-active':{...windows['attack-active'],signal_samples:0}}),
    ()=>{const x={...windows};delete x['impact-resumed'];checkWindows(x);}
  ];
  for(const fn of cases)assert.throws(fn);
  return {positive:5,negative:cases.length,windows:labels.length};
}
async function main(){
  if(process.argv.includes('--self-test')){console.log('PASS A04 browser audio contract self-test',JSON.stringify(selfTest()));return;}
  const {chromium}=require(path.join(process.cwd(),'node_modules/playwright-core'));
  const Worklet=require(path.join(process.cwd(),'tools/studio_sfx_web_worklet.cjs'));
  const Probe=require(path.join(process.cwd(),'tools/studio_sfx_web_probe.cjs'));
  const source=process.env.A04_EXPECTED_SOURCE,bundle=process.env.A04_EXPECTED_BUNDLE;
  const url=new URL(process.env.A04_STUDIO_URL);
  assert(['http:','https:'].includes(url.protocol));
  url.searchParams.set('unidad','a04');
  const manifestURL=new URL('a04-qa-identity.json',url);
  const identity=await (await fetch(manifestURL)).json();
  checkIdentity(identity,source,bundle);
  const pckURL=new URL('index.pck',url);
  const response=await fetch(pckURL);assert(response.ok);
  const hash=crypto.createHash('sha256');
  for await(const chunk of response.body)hash.update(chunk);
  assert.equal(hash.digest('hex'),bundle,'actual served PCK bytes');
  const out=process.env.TARVOKA_A04_AUDIO_OUT||'build/qa/a04-webgl/audio';
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height] of [[1280,720],[390,844]]){
      const view=width+'x'+height, page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const windows={},native={},errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      await page.addInitScript(Worklet.installStudioWorkletProbe,Worklet.meterSource());
      const receipt=()=>page.evaluate(()=>window.__tarvokaA04Entry||null);
      async function wait(predicate,label,timeout=15000){
        const handle=await page.waitForFunction(predicate,undefined,{timeout});
        await handle.dispose();
        const r=await receipt();assert(r,label);return r;
      }
      async function phase(kind,threshold){
        const handle=await page.waitForFunction(([kind,threshold])=>{
          const p=window.__tarvokaA04Entry?.playback;
          return p?.action===kind&&p.playing&&p.progress>=threshold;
        },[kind,threshold],{timeout:15000});
        await handle.dispose();return receipt();
      }
      async function point(rect){
        assert.equal(rect.length,4);
        const c=await page.locator('canvas').first().boundingBox();assert(c&&c.width&&c.height);
        return {x:c.x+c.width*(rect[0]+rect[2])/2,y:c.y+c.height*(rect[1]+rect[3])/2};
      }
      async function click(action){
        for(let i=0;i<24;i++){
          const r=await receipt(),b=r?.buttons?.[action];assert(b,'missing real native button '+action);
          const v=b.visible;
          if(v?.length===4&&v[2]-v[0]>.005&&v[3]-v[1]>.012){
            const p=await point(v);await page.mouse.click(p.x,p.y);return;
          }
          assert(r.scroll?.length===4&&b.full?.length===4,'unreachable '+action);
          const p=await point(r.scroll);await page.mouse.move(p.x,p.y);
          await page.mouse.wheel(0,b.full[1]<r.scroll[1]?-280:280);await page.waitForTimeout(150);
        }
        throw Error('could not reach '+action);
      }
      async function begin(){await page.evaluate(()=>window.__tarvokaAudioProbe.begin());}
      async function end(label){
        assert(!Object.hasOwn(windows,label));
        let raw;const until=Date.now()+12000;
        do{
          raw=await page.evaluate(()=>window.__tarvokaAudioProbe.report());
          if(raw.errors.length||raw.overflow||(raw.samples.length>=8&&raw.samples.at(-1).ms-raw.samples[0].ms>=100))break;
          await page.waitForTimeout(120);
        }while(Date.now()<until);
        assert.equal(raw.mode,'worklet','real audio-thread samples required');
        const bytes=Buffer.from(JSON.stringify(raw,null,2));
        fs.writeFileSync(path.join(out,view+'-'+label+'.json'),bytes);
        const result=audible.has(label)?Probe.requireSignal(raw):Probe.requireQuiet(raw,{requireActive:true});
        windows[label]={sha256:sha(bytes),...result};
      }
      async function quiet(label,settle=250){
        await page.waitForTimeout(settle);await begin();await page.waitForTimeout(320);await end(label);
      }
      async function finish(id){
        const h=await page.waitForFunction(id=>{
          const p=window.__tarvokaA04Entry?.playback;
          return p&&!p.playing&&!p.paused&&p.completed_id===id;
        },id,{timeout:20000});await h.dispose();
        const r=await receipt();checkComplete(r,id);return r;
      }
      try{
        const loaded=page.waitForResponse(r=>new URL(r.url()).pathname===pckURL.pathname&&r.ok(),{timeout:60000});
        await page.goto(url.href,{waitUntil:'domcontentloaded'});await loaded;
        native.initial=await wait(()=>window.__tarvokaA04Entry?.native_viewport===true,'actual common Studio',60000);
        assert.equal(native.initial.role,'ucav');assert.equal(native.initial.same_selector,true);
        assert.equal(native.initial.lod,13);assert.equal(native.initial.playback.damage,0);
        checkIdentity(await (await page.request.get(manifestURL.href)).json(),source,bundle);
        await click('damage_0'); // real gesture unlocks Web Audio; static selector must stay quiet.
        await quiet('idle',600);
        for(const [kind,threshold] of [['move',.18],['attack',.30],['impact',.28]]){
          await begin();await click('a04_'+kind);
          const started=await phase(kind,threshold);
          const id=started.playback.playback_id;
          await end(kind+'-active');
          await click('a04_'+kind);
          const held=await wait(()=>window.__tarvokaA04Entry?.playback?.paused===true,'native pause');
          assert.equal(held.playback.playback_id,id);assert.equal(held.playback.action,kind);
          await quiet(kind+'-paused');checkHold(held,await receipt());
          let resumeFrom=held;
          if(kind==='move'){
            await click('a04_lod6');
            const lod=await wait(()=>window.__tarvokaA04Entry?.lod===6,'same-phase LOD');
            checkHold(held,lod);assert.notEqual(lod.actor,held.actor);
            await quiet('move-lod-paused');checkHold(lod,await receipt());resumeFrom=lod;
          }
          await begin();await click('a04_'+kind);
          const resumed=await wait(()=>window.__tarvokaA04Entry?.playback?.playing===true,'native resume');
          checkResume(resumeFrom,resumed);
          await page.waitForTimeout(180);await end(kind+'-resumed');
          const completed=await finish(id);
          await quiet(kind+'-complete');
          native[kind]={started,held,resumed,completed};
          if(kind==='move'){
            await click('a04_lod13');await wait(()=>window.__tarvokaA04Entry?.lod===13,'restore LOD');
          }
        }
        await begin();await click('a04_wreck');
        const wreck=await phase('wreck',.72);assert.equal(wreck.playback.damage,4);
        await end('wreck-active');
        native.wreck={started:wreck,completed:await finish(wreck.playback.playback_id)};
        // Crash one-shot may legally finish after visual completion.
        await quiet('wreck-complete',1600);
        await click('damage_0');native.repair=await wait(()=>window.__tarvokaA04Entry?.playback?.damage===0,'repair');
        await quiet('repair-idle');checkWindows(windows);
        assert.deepEqual(errors,[],'browser errors');
        reports.push({width,height,native,windows,errors});
      }catch(e){
        await page.screenshot({path:path.join(out,view+'-failure.png')}).catch(()=>{});
        fs.writeFileSync(path.join(out,view+'-failure.json'),JSON.stringify({error:String(e),receipt:await receipt().catch(()=>null),windows,errors},null,2));
        throw e;
      }finally{await page.close();}
    }
    assert.equal(reports.length,2);
    fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({status:'PASS_A04_REAL_WEB_DESTINATION',source_commit:source,bundle_sha256:bundle,physical_audio_tested:false,published:false,reports},null,2)+'\n');
    console.log('PASS A04 actual Web Audio destination: 34 active/quiet windows across desktop and portrait');
  }finally{await browser.close();}
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
module.exports={checkIdentity,checkHold,checkResume,checkComplete,checkWindows,selfTest};
