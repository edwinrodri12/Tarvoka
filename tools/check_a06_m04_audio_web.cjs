'use strict';
// QA-only: real native mouse/touch, exact PCK transfer and audio-thread
// destination observations. No JS game action, audio resume or synthetic cue.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const Probe=require('./studio_sfx_web_probe.cjs');
const SHA=/^[a-f0-9]{64}$/,COMMIT=/^[a-f0-9]{40}$/;
const ACTIONS={
  a06:['a06_move','a06_hover','a06_land','a06_load','a06_unload','a06_impact','damage_4'],
  m04:['move','scan','impact_light','impact_heavy','sink']
};
const ROLES={a06:'transport_heli',m04:'m04_frigate'};
const CUES={
  a06:{a06_move:['rotor_heavy'],a06_hover:['rotor_heavy'],a06_land:['rotor_heavy'],a06_load:['ramp','ramp'],a06_unload:['ramp','ramp'],a06_impact:['impact_airframe'],damage_4:['fire_loop','airframe_crash']},
  m04:{move:['ship_heavy'],scan:['radar'],impact_light:['impact_metal'],impact_heavy:['explosion_heavy'],sink:['fire_loop','sinking_hull']}
};
const VIEWS=[[1280,720,false],[844,390,true]];
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const same=(a,b)=>JSON.stringify(a)===JSON.stringify(b);
const needsStop=(unit,key)=>unit==='m04'&&['move','scan'].includes(key);
function labels(unit){return ['idle',...ACTIONS[unit].flatMap(k=>[k+'-active',k+'-complete']),'repair'];}
function manifestIdentity(m,expected){
  assert(COMMIT.test(expected.source)&&SHA.test(expected.bundle)&&SHA.test(expected.a06)&&SHA.test(expected.m04),'missing independent identities');
  assert.equal(m.source_commit,expected.source);assert.equal(m.bundle_sha256,expected.bundle);
  assert.equal(m.a06,'V1.2 EN REVISION');assert.equal(m.m04_revision,'V1.3');
  assert.equal(m.a06_adapter_sha256,expected.a06);
  assert.equal(m.m04_sources_sha256?.['scripts/ui/M04StudioControlsV1.gd'],expected.m04);
}
function snapshot(unit,r){
  assert(r&&r.role===ROLES[unit]&&r.state&&r.last,'wrong native role or missing receipt');
  assert(typeof r.state.actor==='string'&&/^[0-9]+$/.test(r.state.actor),'missing real actor');
  assert([6,8,13].includes(r.state.lod)&&Number.isInteger(r.state.stage)&&r.state.stage>=0&&r.state.stage<=4);
  assert(typeof r.state.playing==='boolean'&&Number.isFinite(r.state.progress)&&r.state.progress>=0);
  assert(Number.isInteger(r.last.serial)&&r.last.serial>=0&&typeof r.last.action==='string');
  assert(Array.isArray(r.last.cues)&&r.last.cues.length<=32&&r.last.cues.every(c=>typeof c==='string'));
  return r;
}
function compact(r){return {role:r.role,state:r.state,last:r.last};}
function verifyAction(unit,key,r){
  snapshot(unit,r);assert.equal(r.last.action,key);
  assert.deepEqual(r.last.cues,CUES[unit][key],'wrong actual cue sequence');
  const s=r.state;
  if(unit==='a06'){
    const kind=key==='damage_4'?'destroy':key.replace('a06_','');
    assert.equal(s.pose_kind,kind);assert.equal(s.playing,false);assert(s.progress>=.999&&s.progress<=1,'finite A06 motion not completed');
    if(['move','hover','land'].includes(kind))assert(r.last.peak_rotor>.5,'rotor never moved');
    if(['load','unload'].includes(kind))assert(r.last.peak_ramp>2,'ramp never opened');
    if(kind==='impact')assert.equal(r.last.peak_impact,true,'actual impact absent');
    if(kind==='destroy'){assert.equal(s.stage,4);assert.equal(s.fire,true);assert.equal(s.main_blade,false);assert.equal(s.tail_blade,false);}
    else assert.equal(s.stage,0);
  }else if(needsStop(unit,key)){
    assert.equal(s.pose_kind,key);assert.equal(s.playing,true);assert(s.progress>0);
    if(key==='move')assert.equal(s.wake,true);else assert(Math.abs(s.sensor)>.001);
  }else if(key.startsWith('impact_')){
    assert.equal(s.playing,false);assert.equal(s.impact,false);assert.equal(s.impact_phase,1);assert.equal(r.last.peak_impact,true);
  }else if(key==='sink'){
    assert.equal(s.pose_kind,'sink');assert.equal(s.stage,4);assert.equal(s.playing,false);assert.equal(s.progress,1);assert.equal(s.fire,true);
  }else throw Error('unexpected native action '+key);
}
function measured(raw,audible){
  assert.equal(raw?.mode,'worklet','only actual audio-thread destination evidence');
  return audible?Probe.requireSignal(raw):Probe.requireQuiet(raw,{requireActive:true});
}
function checkWindow(unit,w,raw){
  assert(labels(unit).includes(w.label),'unexpected audio window');
  const b=snapshot(unit,w.before),a=snapshot(unit,w.after);
  assert.equal(a.state.actor,b.state.actor,'actor changed during observation');
  assert.equal(a.state.lod,b.state.lod,'LOD changed during observation');
  const active=w.label.endsWith('-active'),key=active?w.label.slice(0,-7):null;
  assert.equal(w.audible,active);
  if(active){
    assert.equal(a.last.serial,b.last.serial+1,'not exactly one native action');
    assert.equal(b.state.stage,0);verifyAction(unit,key,a);
  }else{
    assert.equal(a.last.serial,b.last.serial,'action during quiet measurement');
    assert.equal(a.last.action,b.last.action);
    assert.deepEqual(a.last.cues,b.last.cues,'unexpected cue during quiet measurement');
    assert.equal(a.state.stage,b.state.stage);assert.equal(a.state.playing,false);
    if(unit==='m04')assert.equal(a.state.impact,false);
    if(w.label==='idle'||w.label==='repair'){
      assert.equal(a.state.stage,0);assert.equal(a.last.action,'damage_0');assert.deepEqual(a.last.cues,[]);
    }else{
      const k=w.label.slice(0,-9);
      assert.equal(a.last.action,needsStop(unit,k)?'stop':k);
      assert.deepEqual(a.last.cues,needsStop(unit,k)?[]:CUES[unit][k]);
      if(k==='damage_4'||k==='sink')assert.equal(a.state.stage,4);
      else assert.equal(a.state.stage,0);
    }
  }
  return measured(raw,active);
}
function verifyTimeline(unit,windows){
  assert.deepEqual(windows.map(w=>w.label),labels(unit));
  const first=windows[0].before;
  assert(first.last.serial>0,'missing actual unlocking/repair gesture');
  assert.equal(first.state.lod,13);
  for(let i=1;i<windows.length;i++){
    const p=windows[i-1],w=windows[i];
    assert.equal(w.before.state.actor,first.state.actor);
    assert.equal(w.before.state.lod,13);assert.equal(w.after.state.lod,13);
    const stopped=w.label.endsWith('-complete')&&needsStop(unit,w.label.slice(0,-9));
    assert.equal(w.before.last.serial,p.after.last.serial+(stopped||w.label==='repair'?1:0),'missing or extra native gesture');
  }
}
function checkReport(receipt,expected,read){
  assert.equal(receipt.status,'PASS_A06_M04_REAL_WEB_DESTINATION');
  assert.equal(receipt.published,false);assert.equal(receipt.physical_audio_tested,false);
  manifestIdentity(receipt.manifest,expected);
  assert.equal(receipt.direct.sha256,expected.bundle);
  assert(Number.isInteger(receipt.direct.bytes)&&receipt.direct.bytes>0);
  assert.equal(receipt.reports.length,4);
  let count=0;
  const seen=new Set();
  for(const r of receipt.reports){
    assert(Object.hasOwn(ACTIONS,r.unit));assert(VIEWS.some(v=>same(v,[r.width,r.height,r.touch])));
    const id=r.unit+'-'+r.width+'x'+r.height;
    assert(!seen.has(id));seen.add(id);
    assert.deepEqual(r.errors,[]);
    assert.equal(r.transfer.sha256,expected.bundle);assert.equal(r.transfer.bytes,receipt.direct.bytes);
    const u=new URL(r.transfer.url);assert(u.protocol==='http:'&&['127.0.0.1','localhost'].includes(u.hostname)&&u.port&&!u.username&&!u.password&&u.pathname.endsWith('/index.pck')&&(u.search===''||u.search==='?rev='+expected.source)&&!u.hash,'wrong loopback package transfer');
    verifyTimeline(r.unit,r.windows);
    for(const w of r.windows){
      const name=id+'-'+w.label+'.json';assert.equal(w.file,name);assert(SHA.test(w.sha256));
      const bytes=read(name);assert.equal(sha(bytes),w.sha256,'raw destination digest '+name);
      assert.deepEqual(checkWindow(r.unit,w,JSON.parse(bytes.toString('utf8'))),w.summary);
      count++;
    }
  }
  assert.equal(count,56);return count;
}
function validRect(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];}
function inside(r){return validRect(r)&&r.every(v=>v>=-.001&&v<=1.001);}
function center(r,b){assert(validRect(r)&&b&&b.width>0&&b.height>0);return {x:b.x+b.width*(r[0]+r[2])/2,y:b.y+b.height*(r[1]+r[3])/2};}
function scrollbarDrag(bar,b,dir){
  assert(bar&&inside(bar.rect)&&[bar.value,bar.min,bar.max,bar.page].every(Number.isFinite)&&[-1,1].includes(dir));
  const range=bar.max-bar.min,travel=range-bar.page;assert(bar.page>0&&travel>0);
  const h=(bar.rect[3]-bar.rect[1])*b.height,top=b.y+bar.rect[1]*b.height,thumb=h*Math.min(1,bar.page/range);
  const pos=Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const start=top+thumb/2+(h-thumb)*pos,end=Math.max(top+thumb/2,Math.min(top+h-thumb/2,start+dir*Math.max(18,(h-thumb)*.28)));
  assert(Math.abs(end-start)>2,'native scroll limit');return {x:center(bar.rect,b).x,start,end};
}
async function browserRun(expected,base,out,manifest){
  const {chromium}=require(path.join(process.cwd(),'node_modules/playwright-core'));
  const Worklet=require('./studio_sfx_web_worklet.cjs');
  const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage}=require('./check_a08_shared_webgl.cjs');
  const root=new URL(base);
  assert(root.protocol==='http:'&&['127.0.0.1','localhost'].includes(root.hostname)&&root.port&&!root.username&&!root.password,'private loopback export required');
  assert.deepEqual(await (await fetch(new URL('studio-version.json',root),{cache:'no-store'})).json(),manifest);
  const direct=await verifyPackage(await fetch(new URL('index.pck?rev='+expected.source,root),{cache:'no-store'}),expected.bundle);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  fs.mkdirSync(out,{recursive:true});
  try{
    for(const unit of ['a06','m04'])for(const [width,height,touch] of VIEWS){
      const id=unit+'-'+width+'x'+height;
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch}),errors=[],windows=[];
      let cdp=null;
      const name=unit==='a06'?'__tarvokaA06Controls':'__tarvokaM04Audio';
      const snap=()=>page.evaluate(name=>window[name]||null,name);
      const canvas=page.locator('#canvas');
      async function press(rect){
        const b=await canvas.boundingBox();assert(inside(rect)&&b&&(rect[2]-rect[0])*b.width>=12&&(rect[3]-rect[1])*b.height>=12,'native control not tappable');
        const p=center(rect,b);
        assert.equal(await page.evaluate(({x,y})=>document.elementFromPoint(x,y)?.tagName,p),'CANVAS','native control obscured');
        if(touch)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
      }
      async function reveal(key){
        for(let i=0;i<35;i++){
          const r=snapshot(unit,await snap()),item=r.buttons?.[key],b=await canvas.boundingBox();
          assert(item&&validRect(item.full)&&b,'missing native button '+key);
          if(unit==='a06')assert.equal(item.label_fits,true,'A06 native label clipped');
          if(inside(item.visible)&&(item.visible[3]-item.visible[1])*b.height>=12&&(item.visible[2]-item.visible[0])*b.width>=12)return r;
          assert(inside(r.scroll),'no native scroll viewport');
          const dir=(item.full[1]+item.full[3])/2>(r.scroll[1]+r.scroll[3])/2?1:-1;
          if(touch){
            const {x,start,end}=scrollbarDrag(r.scrollbar,b,dir),prior=r.scrollbar.value;
            const send=(type,y)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,id:0,radiusX:3,radiusY:3,force:1}]});
            await send('touchStart',start);
            try{for(let n=1;n<=16;n++){await send('touchMove',start+(end-start)*n/16);await page.waitForTimeout(20);}}
            finally{await send('touchEnd',end);}
            await page.waitForFunction(({name,prior,dir})=>dir*(window[name]?.scrollbar?.value-prior)>.1,{name,prior,dir},{timeout:5000});
          }else{
            const p=center(r.scroll,b);await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*100);await page.waitForTimeout(300);
          }
        }
        throw Error('unreachable native button '+key);
      }
      async function click(key,previous){
        const live=snapshot(unit,await snap());
        assert.equal(live.last.serial,previous.last.serial);assert.equal(live.state.actor,previous.state.actor);
        await press(live.buttons[key].visible);
        await page.waitForFunction(({name,n})=>window[name]?.last?.serial>n,{name,n:previous.last.serial},{timeout:15000});
        const r=snapshot(unit,await snap());assert.equal(r.last.serial,previous.last.serial+1);assert.equal(r.last.action,key);
        return r;
      }
      async function begin(){await page.evaluate(async()=>{await window.__tarvokaAudioProbe.begin();});return compact(snapshot(unit,await snap()));}
      async function finish(label,before,audible){
        // Read native state after the async audio-thread measurement. The
        // receipt is bracketed, not claimed to share an atomic audio clock.
        const raw=await page.evaluate(async()=>await window.__tarvokaAudioProbe.report());
        const after=compact(snapshot(unit,await snap()));
        const file=id+'-'+label+'.json',bytes=Buffer.from(JSON.stringify(raw,null,2));
        fs.writeFileSync(path.join(out,file),bytes);
        const w={label,file,sha256:sha(bytes),audible,before,after};
        w.summary=checkWindow(unit,w,raw);windows.push(w);
      }
      async function quiet(label,settle=450){await page.waitForTimeout(settle);const b=await begin();await page.waitForTimeout(420);await finish(label,b,false);}
      async function waitAction(key,serial){
        await page.waitForFunction(({name,unit,key,serial})=>{
          const r=window[name],s=r?.state;
          if(r?.last?.serial!==serial||r.last.action!==key||!s)return false;
          if(unit==='a06')return !s.playing&&s.pose_kind===(key==='damage_4'?'destroy':key.slice(4))&&s.progress>=.999;
          if(key==='move'||key==='scan')return s.playing&&s.pose_kind===key&&s.progress>0;
          if(key.startsWith('impact_'))return !s.impact&&s.impact_phase===1&&r.last.peak_impact===true;
          return key==='sink'&&!s.playing&&s.stage===4&&s.progress===1;
        },{name,unit,key,serial},{timeout:20000});
      }
      try{
        page.on('pageerror',e=>errors.push(String(e)));
        page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
        await page.addInitScript(observeA08Canvas);
        await page.addInitScript(Worklet.installStudioWorkletProbe,Worklet.meterSource());
        cdp=await page.context().newCDPSession(page);
        const transfers=await watchA08Packages(cdp,expected.source,expected.bundle,root.href);
        const url=new URL(root);url.searchParams.set('unidad',unit);url.searchParams.set('rev',expected.source);url.searchParams.set('audio_qa','1');
        if(unit==='m04')url.searchParams.set('m04_qa','1');
        assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await page.waitForFunction(({name,role})=>window[name]?.role===role,{name,role:ROLES[unit]},{timeout:180000});
        if(unit==='a06'){
          const r=await snap();if(r.tab!==0){await press(r.animate_tab);await page.waitForFunction(()=>window.__tarvokaA06Controls?.tab===0);}
        }
        const transfer=await requireA08Package(transfers,0);assert.equal(transfer.bytes,direct.bytes);
        await awaitA08Render(page);
        await click('damage_0',await reveal('damage_0'));await quiet('idle',650);
        for(const key of ACTIONS[unit]){
          const visible=await reveal(key);
          const before=await begin();
          assert.equal(before.last.serial,visible.last.serial);
          const ack=await click(key,visible);await waitAction(key,ack.last.serial);
          await page.waitForTimeout(360);await finish(key+'-active',before,true);
          if(needsStop(unit,key))await click('stop',await reveal('stop'));
          const settle=key==='sink'?2400:key==='damage_4'||key==='impact_heavy'?1750:550;
          await quiet(key+'-complete',settle);
        }
        await click('damage_0',await reveal('damage_0'));await quiet('repair',600);
        assert.equal(transfers.length,1);assert.deepEqual(errors,[]);
        verifyTimeline(unit,windows);
        reports.push({unit,width,height,touch,transfer,windows,errors});
      }catch(e){
        await page.screenshot({path:path.join(out,id+'-failure.png')}).catch(()=>{});
        fs.writeFileSync(path.join(out,id+'-failure.json'),JSON.stringify({error:String(e),windows,errors,native:await snap().catch(()=>null)},null,2));throw e;
      }finally{if(cdp)await cdp.detach().catch(()=>{});await page.close();}
    }
  }finally{await browser.close();}
  const receipt={status:'PASS_A06_M04_REAL_WEB_DESTINATION',published:false,physical_audio_tested:false,manifest,direct,reports};
  const count=checkReport(receipt,expected,name=>fs.readFileSync(path.join(out,name)));
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify(receipt,null,2)+'\n');
  console.log('PASS A06/M04 real Web Audio destination: '+count+' raw windows, actual native desktop/touch');
}
function selfTest(){
  const raw=signal=>({schema:2,mode:'worklet',contexts:[{state:'running',rate:48000}],taps:1,errors:[],overflow:false,samples:Array.from({length:20},(_,i)=>({ms:i*22,peak:signal?.04:0,rms:signal?.004:0,runningTaps:1}))});
  const r=(unit,serial,action,extra={})=>({role:ROLES[unit],state:{actor:'123',lod:13,stage:0,playing:false,progress:0,pose_kind:'',impact:false,impact_phase:0,...extra},last:{serial,action,peak_rotor:0,peak_ramp:0,peak_impact:false,cues:[]}});
  const make=(unit,key)=>{const before=r(unit,2,'damage_0'),after=r(unit,3,key);
    if(unit==='a06'){
      const k=key==='damage_4'?'destroy':key.slice(4);
      Object.assign(after.state,{pose_kind:k,progress:1});Object.assign(after.last,{peak_rotor:3,peak_ramp:2.1,peak_impact:true});
      if(k==='destroy')Object.assign(after.state,{stage:4,fire:true,main_blade:false,tail_blade:false});
    }else if(needsStop(unit,key))Object.assign(after.state,{pose_kind:key,progress:.4,playing:true,wake:true,sensor:.3});
    else if(key==='sink')Object.assign(after.state,{pose_kind:'sink',stage:4,progress:1,fire:true});
    else{after.state.impact_phase=1;after.last.peak_impact=true;}
    after.last.cues=[...CUES[unit][key]];
    return {label:key+'-active',audible:true,before,after};};
  let good=0,bad=0;
  for(const unit of ['a06','m04'])for(const key of ACTIONS[unit]){checkWindow(unit,make(unit,key),raw(true));good++;}
  for(const unit of ['a06','m04']){
    const w={label:'idle',audible:false,before:r(unit,1,'damage_0'),after:r(unit,1,'damage_0')};
    checkWindow(unit,w,raw(false));good++;
    const reject=(fn)=>{assert.throws(fn);bad++;};
    reject(()=>checkWindow(unit,w,raw(true)));
    reject(()=>checkWindow(unit,w,{...raw(false),mode:'inactive'}));
    reject(()=>checkWindow(unit,w,{...raw(false),contexts:[{state:'suspended',rate:48000}]}));
    reject(()=>checkWindow(unit,{...w,after:r(unit,2,'damage_0')},raw(false)));
    reject(()=>checkWindow(unit,{...w,after:r(unit,1,'damage_0',{actor:'999'})},raw(false)));
    const active=make(unit,ACTIONS[unit][0]);
    reject(()=>checkWindow(unit,active,raw(false)));
    reject(()=>checkWindow(unit,{...active,after:{...active.after,last:{...active.after.last,serial:4}}},raw(true)));
    reject(()=>checkWindow(unit,{...active,after:{...active.after,state:{...active.after.state,pose_kind:'wrong'}}},raw(true)));
    reject(()=>checkWindow(unit,{...active,after:{...active.after,state:{...active.after.state,actor:'456'}}},raw(true)));
    reject(()=>checkWindow(unit,active,{...raw(true),errors:['audio error']}));
    reject(()=>checkWindow(unit,{...active,after:{...active.after,last:{...active.after.last,cues:['ui_click']}}},raw(true)));
    reject(()=>checkWindow(unit,{...active,after:{...active.after,last:{...active.after.last,cues:[...active.after.last.cues,...active.after.last.cues]}}},raw(true)));
  }
  assert.equal(labels('a06').length+labels('m04').length,28);
  return {positive:good,rejected:bad,planned_windows:56};
}
async function main(){
  if(process.argv.includes('--self-test')){console.log('PASS A06/M04 Web audio contract',JSON.stringify(selfTest()));return;}
  const expected={source:process.env.EXPECTED_SOURCE,bundle:process.env.EXPECTED_BUNDLE,a06:process.env.EXPECTED_A06_ADAPTER,m04:process.env.EXPECTED_M04_CONTROLS};
  const out=process.env.A06_M04_AUDIO_OUT||'build/qa/a06-m04-audio';
  if(process.argv.includes('--replay')){
    const receipt=JSON.parse(fs.readFileSync(path.join(out,'receipt.json'),'utf8'));
    console.log('PASS independent A06/M04 Web destination replay: '+checkReport(receipt,expected,name=>fs.readFileSync(path.join(out,name)))+' raw windows');return;
  }
  const manifest=JSON.parse(fs.readFileSync(process.env.A06_M04_MANIFEST||'build/web/studio-version.json','utf8'));manifestIdentity(manifest,expected);
  await browserRun(expected,process.env.A06_M04_STUDIO_BASE||'http://127.0.0.1:8129/',out,manifest);
}
module.exports={manifestIdentity,checkWindow,verifyTimeline,checkReport,selfTest,labels};
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
