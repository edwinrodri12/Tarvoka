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
// These callbacks are serialized by Playwright into the real browser.
// The Worklet probe is asynchronous; never return a nested Promise as data.
async function beginNativeWindow(scope=window){
  await scope.__tarvokaAudioProbe.begin();
  return scope.__tarvokaA04Entry;
}
async function readNativeWindow(scope=window){
  const beforeRead=scope.__tarvokaA04Entry;
  const raw=await scope.__tarvokaAudioProbe.report();
  const after=scope.__tarvokaA04Entry;
  return {raw,beforeRead,after};
}
async function observationSelfTest(){
  let releaseBegin,releaseRead;
  const start={actor:'A',playback:{playback_id:1,progress:.2}};
  const middle={actor:'A',playback:{playback_id:1,progress:.3}};
  const end={actor:'A',playback:{playback_id:1,progress:.4}};
  const raw={mode:'worklet',samples:Array.from({length:8},(_,i)=>({ms:i*20}))};
  const scope={__tarvokaA04Entry:start,__tarvokaAudioProbe:{
    begin:()=>new Promise(resolve=>{releaseBegin=resolve;}),
    report:()=>new Promise(resolve=>{releaseRead=resolve;})
  }};
  let beginDone=false;
  const begun=beginNativeWindow(scope).then(x=>{beginDone=true;return x;});
  await Promise.resolve();assert.equal(beginDone,false,'begin must await worklet readiness');
  scope.__tarvokaA04Entry=middle;releaseBegin();
  assert.deepEqual(await begun,middle);
  let readDone=false;
  const reading=readNativeWindow(scope).then(x=>{readDone=true;return x;});
  await Promise.resolve();assert.equal(readDone,false,'report must await audio-thread response');
  scope.__tarvokaA04Entry=end;releaseRead(raw);
  const result=await reading;
  assert.deepEqual(result,{raw,beforeRead:middle,after:end});
  assert(captureReady(result.raw));
  for(const method of ['begin','report']){
    const bad={...scope,__tarvokaAudioProbe:{...scope.__tarvokaAudioProbe,[method]:async()=>{throw Error('worklet rejected '+method);}}};
    await assert.rejects(method==='begin'?beginNativeWindow(bad):readNativeWindow(bad),new RegExp('worklet rejected '+method));
  }
  return {positive:2,negative:2};
}

function captureReady(raw){
  return !!raw&&Array.isArray(raw.samples)&&raw.samples.length>=8&&
    raw.samples.at(-1).ms-raw.samples[0].ms>=100;
}
function activePauseWindow(s,g){
  const p=s?.playback;
  return !!p&&s.actor===g.actor&&p.playback_id===g.id&&p.action===g.kind&&
    p.playing===true&&p.paused===false&&Number.isFinite(p.progress)&&
    p.progress>=g.threshold&&p.progress<.90;
}
function checkBrowserTransfer(transfer,bundle,bytes){
  assert(transfer&&typeof transfer.url==='string','actual browser PCK receipt missing');
  assert.equal(transfer.sha256,bundle,'actual browser PCK digest differs');
  assert(Number.isSafeInteger(bytes)&&bytes>0,'invalid expected PCK size');
  assert.equal(transfer.bytes,bytes,'actual browser PCK size differs');
}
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
// Every measured window is bound to the read-only native playback state.
function checkNativeTrace(r){
  assert.deepEqual(Object.keys(r.nativeWindows),labels,'native window inventory');
  const n=r.native,w=r.nativeWindows;
  function valid(s){
    assert(s&&s.native_viewport===true&&s.role==='ucav'&&s.same_selector===true);
    assert(typeof s.actor==='string'&&s.actor.length>0);
    assert([6,8,13].includes(s.lod));
    assert(Array.isArray(s.pose)&&s.pose.length===6&&s.pose.every(Number.isFinite));
    const p=s.playback;
    assert(p&&Number.isSafeInteger(p.playback_id)&&p.playback_id>=0&&Number.isSafeInteger(p.serial)&&p.serial>=0);
    assert(Number.isFinite(p.progress)&&p.progress>=0&&p.progress<=1&&Number.isSafeInteger(p.resumes)&&p.resumes>=0);
    assert(!(p.playing&&p.paused));
  }
  function still(a,b){
    assert.equal(a.actor,b.actor);
    assert.equal(a.lod,b.lod);
    assert.deepEqual(a.pose,b.pose);
    assert.deepEqual(a.playback,b.playback);
  }
  function quiet(label,expected){
    const {before,beforeRead,after}=w[label];still(before,beforeRead);still(beforeRead,after);still(expected,before);
  }
  valid(n.initial);
  assert.equal(n.initial.lod,13);assert.equal(n.initial.playback.damage,0);
  for(const {before,beforeRead,after} of Object.values(w)){valid(before);valid(beforeRead);valid(after);}
  const idle=w.idle.before;
  assert.equal(idle.playback.damage,0);assert.equal(idle.playback.playing,false);
  assert.equal(idle.playback.paused,false);quiet('idle',idle);
  let previous=idle;
  for(const [kind,threshold] of [['move',.18],['attack',.30],['impact',.28]]){
    const k=n[kind],active=w[kind+'-active'],resume=w[kind+'-resumed'];
    for(const s of [k.started,k.held,k.resumed,k.completed])valid(s);
    still(previous,active.before);
    const id=k.started.playback.playback_id;
    assert.equal(id,previous.playback.playback_id+1);
    assert.equal(k.started.playback.action,kind);assert.equal(k.started.playback.playing,true);
    const guard={kind,id,actor:k.started.actor,threshold};
    assert(activePauseWindow(k.started,guard),'start outside active pause window');
    assert.equal(k.started.playback.last,'start:'+kind);
    assert.equal(active.after.playback.playback_id,id);
    assert.equal(active.after.playback.action,kind);
    assert.equal(active.after.playback.playing,true);
    assert.equal(active.after.actor,k.started.actor);
    assert(activePauseWindow(active.beforeRead,guard),'audio read began outside active pause window');
    assert(active.beforeRead.playback.progress>=k.started.playback.progress);
    assert(active.after.playback.progress>=active.beforeRead.playback.progress);
    assert(activePauseWindow(active.after,guard),'audio capture exhausted active pause window');
    assert.equal(k.held.playback.playback_id,id);
    assert.equal(k.held.playback.action,kind);assert.equal(k.held.playback.last,'pause');
    assert(k.held.playback.progress>=active.after.playback.progress&&k.held.playback.progress<.97,'invalid paused active interval');
    quiet(kind+'-paused',k.held);
    let held=k.held;
    if(kind==='move'){
      valid(k.lod);valid(k.restored_lod);
      checkHold(held,k.lod);assert.equal(k.lod.lod,6);assert.notEqual(k.lod.actor,held.actor);
      quiet('move-lod-paused',k.lod);held=k.lod;
    }
    still(held,resume.before);
    checkResume(held,k.resumed);assert.equal(k.resumed.playback.last,'resume');
    for(const observed of [resume.beforeRead,resume.after]){
      assert.equal(observed.playback.playback_id,id);
      assert.equal(observed.playback.resumes,held.playback.resumes+1);
      assert.equal(observed.actor,held.actor);
      assert.equal(observed.lod,held.lod);
      assert.equal(observed.playback.paused,false);
      assert(observed.playback.playing&&observed.playback.action===kind||!observed.playback.playing&&observed.playback.completed_id===id,'audio read belongs to wrong resumed action');
    }
    assert.equal(resume.after.playback.playback_id,id);
    assert.equal(resume.after.playback.resumes,held.playback.resumes+1);
    assert.equal(resume.after.actor,held.actor);
    assert.equal(resume.after.playback.paused,false);
    checkComplete(k.completed,id);
    assert.equal(k.completed.playback.last,'complete');
    quiet(kind+'-complete',k.completed);
    previous=k.completed;
    if(kind==='move'){
      assert.equal(k.restored_lod.lod,13);assert.notEqual(k.restored_lod.actor,k.completed.actor);
      checkComplete(k.restored_lod,id);assert.deepEqual(k.restored_lod.pose,k.completed.pose);
      previous=k.restored_lod;
    }
  }
  const wreck=n.wreck,active=w['wreck-active'];
  valid(wreck.started);valid(wreck.completed);valid(n.repair);
  still(previous,active.before);
  assert.equal(wreck.started.playback.playback_id,previous.playback.playback_id+1);
  assert.equal(wreck.started.playback.action,'wreck');assert.equal(wreck.started.playback.damage,4);
  assert(wreck.started.playback.progress>=.72);assert.equal(wreck.started.playback.playing,true);
  assert.equal(active.after.playback.playback_id,wreck.started.playback.playback_id);
  assert.equal(active.after.playback.damage,4);
  for(const observed of [active.beforeRead,active.after]){
    assert.equal(observed.actor,wreck.started.actor);
    assert.equal(observed.playback.playback_id,wreck.started.playback.playback_id);
    assert.equal(observed.playback.damage,4);
    assert(observed.playback.playing&&observed.playback.action==='wreck'||!observed.playback.playing&&observed.playback.completed_id===wreck.started.playback.playback_id,'wrong wreck read interval');
  }
  checkComplete(wreck.completed,wreck.started.playback.playback_id);
  quiet('wreck-complete',wreck.completed);
  assert.equal(n.repair.playback.damage,0);assert.equal(n.repair.playback.playing,false);
  assert.equal(n.repair.playback.playback_id,wreck.completed.playback.playback_id);
  quiet('repair-idle',n.repair);
}
function traceSelfTest(){
  const copy=x=>JSON.parse(JSON.stringify(x));
  const snapshot=(id,action,progress,playing,paused,last,serial,resumes=0,lod=13,actor='A',damage=0,completed=0)=>({
    role:'ucav',same_selector:true,native_viewport:true,lod,actor,pose:[0,0,0,0,0,0],
    playback:{playback_id:id,action,progress,playing,paused,last,serial,resumes,damage,completed_id:completed}
  });
  let previous=snapshot(0,'idle',0,false,false,'damage:0',1),serial=1,id=0;
  const native={initial:copy(previous)},nativeWindows={idle:{before:copy(previous),after:copy(previous)}};
  const quiet=(label,s)=>nativeWindows[label]={before:copy(s),after:copy(s)};
  for(const [kind,threshold] of [['move',.18],['attack',.30],['impact',.28]]){
    id++;
    const started=snapshot(id,kind,threshold,true,false,'start:'+kind,++serial,0,13,previous.actor,0,id-1);
    const after=copy(started);after.playback.progress=threshold+.05;
    nativeWindows[kind+'-active']={before:copy(previous),after};
    const held=copy(after);Object.assign(held.playback,{playing:false,paused:true,last:'pause',serial:++serial});
    quiet(kind+'-paused',held);
    let from=held,lod=null;
    if(kind==='move'){lod=copy(held);lod.actor='B';lod.lod=6;lod.playback.last='bind';lod.playback.serial=++serial;quiet('move-lod-paused',lod);from=lod;}
    const resumed=copy(from);Object.assign(resumed.playback,{playing:true,paused:false,resumes:1,last:'resume',serial:++serial});
    nativeWindows[kind+'-resumed']={before:copy(from),after:copy(resumed)};
    const completed=copy(resumed);Object.assign(completed.playback,{playing:false,action:'idle',progress:0,last:'complete',serial:++serial,completed_id:id});
    quiet(kind+'-complete',completed);native[kind]={started,held,resumed,completed};previous=completed;
    if(kind==='move'){
      const restored_lod=copy(completed);restored_lod.lod=13;restored_lod.actor='C';restored_lod.playback.last='bind';restored_lod.playback.serial=++serial;
      Object.assign(native[kind],{lod,restored_lod});previous=restored_lod;
    }
  }
  id++;
  const started=snapshot(id,'wreck',.72,true,false,'start:wreck',++serial,0,13,previous.actor,4,id-1);
  nativeWindows['wreck-active']={before:copy(previous),after:copy(started)};
  const completed=copy(started);Object.assign(completed.playback,{playing:false,progress:0,completed_id:id,last:'complete',serial:++serial});
  native.wreck={started,completed};quiet('wreck-complete',completed);
  const repair=copy(completed);Object.assign(repair.playback,{action:'idle',damage:0,last:'damage:0',serial:++serial});
  native.repair=repair;quiet('repair-idle',repair);
  for(const item of Object.values(nativeWindows))item.beforeRead=copy(item.after);
  const good={native,nativeWindows};checkNativeTrace(good);
  const mutations=[
    r=>r.nativeWindows['move-paused'].after.playback.progress+=.1,
    r=>r.nativeWindows['move-resumed'].before.actor='wrong',
    r=>r.native.move.lod.actor=r.native.move.held.actor,
    r=>r.native.attack.started.playback.last='resume',
    r=>r.nativeWindows['attack-active'].after.playback.playback_id++,
    r=>r.nativeWindows['attack-active'].after.playback.progress=.91,
    r=>r.native.impact.held.playback.progress=.98,
    r=>r.native.attack.started.playback.progress=.91,
    r=>r.native.impact.completed.playback.completed_id--,
    r=>r.nativeWindows['wreck-active'].after.playback.damage=0,
    r=>r.nativeWindows['repair-idle'].after.playback.playing=true,
    r=>delete r.nativeWindows['idle'],
    r=>delete r.nativeWindows['attack-active'].beforeRead,
    r=>r.nativeWindows['attack-active'].beforeRead.playback.progress=.95,
    r=>r.nativeWindows['move-paused'].beforeRead.actor='stale',
    r=>r.nativeWindows['impact-resumed'].beforeRead.playback.action='attack',
    r=>r.nativeWindows['wreck-active'].beforeRead.playback.playback_id--
  ];
  for(const mutate of mutations){const bad=copy(good);mutate(bad);assert.throws(()=>checkNativeTrace(bad));}
  return mutations.length;
}

function selfTest(){
  const source='a'.repeat(40),bundle='b'.repeat(64);
  const identity={source_commit:source,bundle_sha256:bundle,files:{'index.pck':bundle},published:false};
  const held={pose:[0,1],playback:{paused:true,playing:false,progress:.4,playback_id:2,resumes:0}};
  const resumed={playback:{paused:false,playing:true,playback_id:2,resumes:1}};
  const complete={playback:{paused:false,playing:false,playback_id:2,completed_id:2}};
  const windows=Object.fromEntries(labels.map(l=>[l,{sha256:'c'.repeat(64),sample_count:12,signal_samples:audible.has(l)?3:0}]));
  checkIdentity(identity,source,bundle);
  const transfer={url:'http://127.0.0.1:8129/index.pck',sha256:bundle,bytes:123};
  checkBrowserTransfer(transfer,bundle,123);
  const invalidTransfers=[null,{...transfer,sha256:'d'.repeat(64)},{...transfer,bytes:124},{...transfer,url:null}];
  for(const bad of invalidTransfers)assert.throws(()=>checkBrowserTransfer(bad,bundle,123));
  checkHold(held,structuredClone(held));checkResume(held,resumed);checkComplete(complete,2);checkWindows(windows);
  const ready={samples:Array.from({length:8},(_,i)=>({ms:i*20}))};
  assert(captureReady(ready));
  const invalidCapture=[null,{samples:[]},{samples:ready.samples.slice(0,7)},{samples:ready.samples.map((s,i)=>({ms:i*10}))}];
  for(const sample of invalidCapture)assert(!captureReady(sample));
  const guard={kind:'attack',id:2,actor:'A',threshold:.3};
  const live={actor:'A',playback:{playing:true,paused:false,playback_id:2,action:'attack',progress:.4}};
  assert(activePauseWindow(live,guard));
  const pauseMutations=[
    {...live,actor:'B'},...[
      {playback_id:3},{action:'impact'},{playing:false},{paused:true},{progress:.9},{progress:.1}
    ].map(p=>({...live,playback:{...live.playback,...p}}))
  ];
  for(const bad of pauseMutations)assert(!activePauseWindow(bad,guard));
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
  return {positive:9,negative:cases.length+traceSelfTest()+pauseMutations.length+invalidCapture.length+invalidTransfers.length,windows:labels.length};
}
function replayArchive(root,source,bundle,packageBytes,Probe){
  const identity=JSON.parse(fs.readFileSync(path.join(root,'a04-qa-identity.json'),'utf8'));
  checkIdentity(identity,source,bundle);
  const receipt=JSON.parse(fs.readFileSync(path.join(root,'receipt.json'),'utf8'));
  assert.equal(receipt.status,'PASS_A04_REAL_WEB_DESTINATION');
  assert.equal(receipt.source_commit,source);assert.equal(receipt.bundle_sha256,bundle);
  assert.equal(receipt.published,false);assert.equal(receipt.physical_audio_tested,false);
  assert.deepEqual(receipt.reports.map(r=>[r.width,r.height]),[[1280,720],[390,844]]);
  let count=0;
  for(const r of receipt.reports){
    checkBrowserTransfer(r.transfer,bundle,packageBytes);
    assert.deepEqual(r.errors,[]);checkWindows(r.windows);checkNativeTrace(r);
    for(const label of labels){
      const raw=fs.readFileSync(path.join(root,r.width+'x'+r.height+'-'+label+'.json'));
      assert.equal(sha(raw),r.windows[label].sha256,'raw destination digest '+label);
      const samples=JSON.parse(raw.toString('utf8'));
      assert.equal(samples.mode,'worklet');assert(captureReady(samples));
      const summary=audible.has(label)?Probe.requireSignal(samples):Probe.requireQuiet(samples,{requireActive:true});
      assert.deepEqual({sha256:sha(raw),...summary},r.windows[label],'raw destination summary '+label);
      count++;
    }
  }
  assert.equal(count,34);
  return count;
}
async function main(){
  if(process.argv.includes('--replay')){
    const helpers=process.env.TARVOKA_A04_HELPERS||path.join(process.cwd(),'tools');
    const Probe=require(path.join(helpers,'studio_sfx_web_probe.cjs'));
    const count=replayArchive(process.env.TARVOKA_A04_AUDIO_OUT,process.env.A04_EXPECTED_SOURCE,process.env.A04_EXPECTED_BUNDLE,Number(process.env.A04_EXPECTED_PCK_BYTES),Probe);
    console.log('PASS independent A04 Web destination replay: '+count+' raw windows');return;
  }
  if(process.argv.includes('--self-test')){console.log('PASS A04 browser audio contract self-test',JSON.stringify({...selfTest(),async_observation:await observationSelfTest()}));return;}
  const {chromium}=require(path.join(process.cwd(),'node_modules/playwright-core'));
  const helpers=process.env.TARVOKA_A04_HELPERS||path.join(process.cwd(),'tools');
  const Worklet=require(path.join(helpers,'studio_sfx_web_worklet.cjs'));
  const Probe=require(path.join(helpers,'studio_sfx_web_probe.cjs'));
  const {watchA08Packages,requireA08Package}=require(path.join(helpers,'check_a08_shared_webgl.cjs'));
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
  let packageBytes=0;
  for await(const chunk of response.body){hash.update(chunk);packageBytes+=chunk.length;}
  assert.equal(hash.digest('hex'),bundle,'actual served PCK bytes');
  const out=process.env.TARVOKA_A04_AUDIO_OUT||'build/qa/a04-webgl/audio';
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height] of [[1280,720],[390,844]]){
      const view=width+'x'+height, page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const windows={},native={},nativeWindows={},errors=[];
      let cdp=null,transfer=null;
      let windowBefore=null,pendingWindow=null;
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
      async function click(action,pauseGuard=null){
        for(let i=0;i<24;i++){
          const r=await receipt(),b=r?.buttons?.[action];assert(b,'missing real native button '+action);
          if(pauseGuard)assert(activePauseWindow(r,pauseGuard),'A04 pause window expired before click '+action);
          const v=b.visible;
          if(v?.length===4&&v[2]-v[0]>.005&&v[3]-v[1]>.012){
            const p=await point(v);
            const hit=await page.evaluate(({x,y})=>document.elementFromPoint(x,y)?.tagName||'',p);
            assert.equal(hit,'CANVAS','native action is covered by HTML '+action);
            if(pauseGuard)assert(activePauseWindow(await receipt(),pauseGuard),'A04 pause window expired during hit test '+action);
            await page.mouse.click(p.x,p.y);return;
          }
          assert(!pauseGuard,'A04 time-sensitive pause control no longer visible '+action);
          assert(r.scroll?.length===4&&b.full?.length===4,'unreachable '+action);
          const p=await point(r.scroll);await page.mouse.move(p.x,p.y);
          await page.mouse.wheel(0,b.full[1]<r.scroll[1]?-280:280);await page.waitForTimeout(150);
        }
        throw Error('could not reach '+action);
      }
      async function begin(){
        assert.equal(windowBefore,null);
        windowBefore=await page.evaluate(beginNativeWindow);
        assert(windowBefore);
      }
      async function captureWindow(waitForSamples=true){
        assert(windowBefore,'audio window not opened');
        const until=Date.now()+12000;
        let observed;
        do{
          // Bracket the asynchronous audio-thread response with native receipts.
          // This is not an atomic sample/animation clock.
          observed=await page.evaluate(readNativeWindow);
          const raw=observed.raw;
          if(!waitForSamples||raw.errors.length||raw.overflow||captureReady(raw))break;
          await page.waitForTimeout(120);
        }while(Date.now()<until);
        return observed;
      }
      function recordWindow(label,observed){
        assert(!Object.hasOwn(windows,label));
        const {raw,after}=observed;
        const bytes=Buffer.from(JSON.stringify(raw,null,2));
        fs.writeFileSync(path.join(out,view+'-'+label+'.json'),bytes);
        assert.equal(raw.mode,'worklet','real audio-thread samples required');
        assert(captureReady(raw),'insufficient bounded audio window '+label);
        const result=audible.has(label)?Probe.requireSignal(raw):Probe.requireQuiet(raw,{requireActive:true});
        windows[label]={sha256:sha(bytes),...result};
        nativeWindows[label]={before:windowBefore,beforeRead:observed.beforeRead,after};
        windowBefore=null;
      }
      async function end(label){recordWindow(label,await captureWindow());}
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
        cdp=await page.context().newCDPSession(page);
        const transfers=await watchA08Packages(cdp,source,bundle,url.href);
        await page.goto(url.href,{waitUntil:'domcontentloaded'});
        native.initial=await wait(()=>window.__tarvokaA04Entry?.native_viewport===true,'actual common Studio',60000);
        transfer=await requireA08Package(transfers,0);
        checkBrowserTransfer(transfer,bundle,packageBytes);
        assert.equal(native.initial.role,'ucav');assert.equal(native.initial.same_selector,true);
        assert.equal(native.initial.lod,13);assert.equal(native.initial.playback.damage,0);
        checkIdentity(await (await page.request.get(manifestURL.href)).json(),source,bundle);
        await click('damage_0'); // real gesture unlocks Web Audio; static selector must stay quiet.
        await quiet('idle',600);
        for(const [kind,threshold] of [['move',.18],['attack',.30],['impact',.28]]){
          await begin();await click('a04_'+kind);
          const started=await phase(kind,threshold);
          const id=started.playback.playback_id;
          const guard={kind,id,actor:started.actor,threshold};
          assert(activePauseWindow(started,guard),'A04 missing active pause window '+kind);
          // Freeze the measured evidence before pause; defer disk I/O and sample
          // validation until the real gesture is acknowledged. Never poll for more
          // samples while the time-sensitive animation is still running.
          pendingWindow={label:kind+'-active',observed:await captureWindow(false)};
          assert(activePauseWindow(pendingWindow.observed.beforeRead,guard)&&activePauseWindow(pendingWindow.observed.after,guard),'A04 capture exhausted active pause window '+kind);
          await click('a04_'+kind,guard);
          const held=await wait(()=>window.__tarvokaA04Entry?.playback?.paused===true,'native pause');
          assert.equal(held.playback.playback_id,id);assert.equal(held.playback.action,kind);
          assert.equal(held.actor,guard.actor);assert(held.playback.progress>=threshold&&held.playback.progress<.97,'A04 pause missed active interval '+kind);
          recordWindow(pendingWindow.label,pendingWindow.observed);pendingWindow=null;
          await quiet(kind+'-paused');checkHold(held,await receipt());
          let resumeFrom=held,lodProof=null;
          if(kind==='move'){
            await click('a04_lod6');
            const lod=await wait(()=>window.__tarvokaA04Entry?.lod===6,'same-phase LOD');
            checkHold(held,lod);assert.notEqual(lod.actor,held.actor);
            await quiet('move-lod-paused');checkHold(lod,await receipt());resumeFrom=lod;lodProof=lod;
          }
          await begin();await click('a04_'+kind);
          const resumed=await wait(()=>window.__tarvokaA04Entry?.playback?.playing===true,'native resume');
          checkResume(resumeFrom,resumed);
          await page.waitForTimeout(180);await end(kind+'-resumed');
          const completed=await finish(id);
          await quiet(kind+'-complete');
          native[kind]={started,held,resumed,completed};
          if(kind==='move'){
            await click('a04_lod13');const restored=await wait(()=>window.__tarvokaA04Entry?.lod===13,'restore LOD');
            Object.assign(native[kind],{lod:lodProof,restored_lod:restored});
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
        const report={width,height,transfer,native,nativeWindows,windows,errors};checkNativeTrace(report);reports.push(report);
      }catch(e){
        if(pendingWindow){
          fs.writeFileSync(path.join(out,view+'-'+pendingWindow.label+'-unvalidated.json'),JSON.stringify({before:windowBefore,...pendingWindow.observed},null,2));
        }
        await page.screenshot({path:path.join(out,view+'-failure.png')}).catch(()=>{});
        fs.writeFileSync(path.join(out,view+'-failure.json'),JSON.stringify({error:String(e),receipt:await receipt().catch(()=>null),windows,errors},null,2));
        throw e;
      }finally{if(cdp)await cdp.detach().catch(()=>{});await page.close();}
    }
    assert.equal(reports.length,2);
    fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({status:'PASS_A04_REAL_WEB_DESTINATION',source_commit:source,bundle_sha256:bundle,physical_audio_tested:false,published:false,reports},null,2)+'\n');
    console.log('PASS A04 actual Web Audio destination: 34 active/quiet windows across desktop and portrait');
  }finally{await browser.close();}
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
module.exports={checkBrowserTransfer,checkIdentity,checkHold,checkResume,checkComplete,checkWindows,checkNativeTrace,selfTest,observationSelfTest,replayArchive};
