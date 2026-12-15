// Real shared Godot WebGL viewer, never a browser-side model or action API.
const assert=require('node:assert/strict');
const PauseAudio=require('./naval_pause_audio.cjs');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
// Browser dependencies are lazy-loaded so the pure raster self-test runs on plain Node.
let chromium,PNG,observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package;
const base=process.env.M06_STUDIO_BASE||'http://127.0.0.1:8142/';
const out=process.env.M06_EVIDENCE_DIR||'build/qa/m06-browser';
const privatePackage=process.argv.includes('--private-package');
const hash=b=>createHash('sha256').update(b).digest('hex');
const valid=r=>Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];
const center=(r,b)=>({x:b.x+(r[0]+r[2])*b.width/2,y:b.y+(r[1]+r[3])*b.height/2});
const inside=r=>valid(r)&&r.every(v=>v>=-0.001&&v<=1.001);
const clipped=r=>valid(r)?[Math.max(0,r[0]),Math.max(0,r[1]),Math.min(1,r[2]),Math.min(1,r[3])]:[];
function checkPrivatePackage(manifest,base){
  const url=new URL(base);
  assert.equal(url.protocol,'http:','private package must use local HTTP');
  assert.equal(url.hostname,'127.0.0.1','private package must stay on loopback');
  assert.equal(manifest.published,false,'private proof must not claim publication');
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.match(manifest.bundle_sha256,/^[a-f0-9]{64}$/);
  assert.equal(manifest.files?.['index.pck'],manifest.bundle_sha256,'private PCK manifest differs');
}
async function state(page){return page.evaluate(()=>window.__tarvokaM06Entry);}
async function wait(page,predicate){await page.waitForFunction(predicate,null,{timeout:15000});return state(page);}
// A clipped sliver or a moving control is not a reliable click target.
// Read-only receipts acknowledge actual Godot signals; no JS action API.
const trace=[];
let activeAlias='unknown';
function sameRect(a,b){return valid(a)&&valid(b)&&a.every((v,i)=>Math.abs(v-b[i])<0.001);}
function tappable(r,b){
  if(!r||!inside(r.visible)||!valid(r.full)||!b)return false;
  const mid=center(r.full,b),v=r.visible;
  return (v[3]-v[1])*b.height>=20&&(v[2]-v[0])*b.width>=20&&
    mid.x>=b.x+v[0]*b.width+6&&mid.x<=b.x+v[2]*b.width-6&&
    mid.y>=b.y+v[1]*b.height+6&&mid.y<=b.y+v[3]*b.height-6;
}
function classifyClick(before,after,key){
  assert(Number.isSafeInteger(before)&&after&&Number.isSafeInteger(after.serial),'invalid native action receipt');
  if(after.serial===before)return 'missed';
  assert.equal(after.serial,before+1,'unexpected number of native actions');
  assert.equal(after.action,key,'wrong native action');
  return 'confirmed';
}
// Touch the actual Godot scroll thumb, rather than dragging dropdowns
// or buttons in the panel body. Same native mechanism used by A08.
function scrollbarDrag(bar,b,dir){
  assert(bar&&inside(bar.rect)&&[bar.value,bar.min,bar.max,bar.page].every(Number.isFinite)&&[-1,1].includes(dir),'missing native M06 scrollbar');
  const range=bar.max-bar.min,travel=range-bar.page;
  assert(bar.page>0&&travel>0,'native sidebar has no scrollable range');
  const h=(bar.rect[3]-bar.rect[1])*b.height,top=b.y+bar.rect[1]*b.height,thumb=h*Math.min(1,bar.page/range);
  const fraction=Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const start=top+thumb/2+(h-thumb)*fraction,end=Math.max(top+thumb/2,Math.min(top+h-thumb/2,start+dir*Math.max(18,(h-thumb)*0.28)));
  assert(Math.abs(end-start)>2,'native scroll limit reached');
  return {x:center(bar.rect,b).x,start,end};
}
function pauseWindow(s,g){
  return !!s&&s.playing===true&&s.paused===false&&s.active_kind===g.kind&&
    s.playback_id===g.id&&s[g.flag]===true&&Number.isFinite(s.phase)&&
    s.phase>=g.marker&&s.phase<0.90;
}
// Read the native phase, button bounds and DOM hit target in one browser task.
async function readPauseSample(page,key){
  return page.evaluate(key=>{
    const s=window.__tarvokaM06Entry,canvas=document.getElementById('canvas');
    if(!s||!canvas)return null;
    const box=canvas.getBoundingClientRect(),b={x:box.x,y:box.y,width:box.width,height:box.height};
    const r=s.buttons?.[key],full=r?.full;
    const p=Array.isArray(full)&&full.length===4?{x:b.x+(full[0]+full[2])*b.width/2,y:b.y+(full[1]+full[3])*b.height/2}:null;
    return {s,r,b,target:p?document.elementFromPoint(p.x,p.y)?.id||'':'',observed_ms:performance.now()};
  },key);
}
function pauseDispatchPoint(first,last,guard,key){
  assert(first&&last&&pauseWindow(first.s,guard)&&pauseWindow(last.s,guard),'pause window expired before dispatch '+key);
  assert(Number.isSafeInteger(first.s.last?.serial)&&last.s.last?.serial===first.s.last.serial,'native action changed before pause '+key);
  assert(tappable(first.r,first.b)&&tappable(last.r,last.b)&&sameRect(first.r.full,last.r.full)&&sameRect(first.r.visible,last.r.visible),'unstable or clipped pause control '+key);
  const a=first.b,b=last.b;
  assert(['x','y','width','height'].every(k=>Number.isFinite(a[k])&&Number.isFinite(b[k])&&Math.abs(a[k]-b[k])<.5),'canvas moved before pause '+key);
  assert.equal(first.target,'canvas','initial pause target covered by HTML '+key);
  assert.equal(last.target,'canvas','pause target covered by HTML '+key);
  assert(Number.isFinite(first.observed_ms)&&Number.isFinite(last.observed_ms)&&last.observed_ms>=first.observed_ms&&last.s.phase>=first.s.phase,'stale pause observation '+key);
  return center(last.r.full,b);
}
async function tapPauseNative(page,key,touch,guard){
  // No intermediate sleeps, scrolling, locator queries or additional DOM round trips.
  // Still require two stable observations and exactly one real native click receipt.
  const first=await readPauseSample(page,key);
  const last=await readPauseSample(page,key);
  const p=pauseDispatchPoint(first,last,guard,key),before=last.s.last.serial;
  const dispatch={first_phase:first.s.phase,last_phase:last.s.phase,first_ms:first.observed_ms,last_ms:last.observed_ms,playback_id:guard.id,serial:before};
  trace.push({alias:activeAlias,key,touch,result:'pause-dispatch',dispatch,point:p});
  if(touch)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
  try{await page.waitForFunction(n=>window.__tarvokaM06Entry?.last?.serial>n,before,{timeout:1800});}catch(e){if(e.name!=='TimeoutError')throw e;}
  const after=await state(page),result=classifyClick(before,after?.last,key);
  trace.push({alias:activeAlias,key,touch,attempt:0,result,before,after:after.last,stage:after.stage,lod:after.lod,point:p,dispatch,paused:after.paused,phase:after.phase,playback_id:after.playback_id});
  assert.equal(result,'confirmed','time-sensitive pause click was not acknowledged '+key);
  assert.equal(after.playback_id,guard.id,'pause restarted playback');
  assert.equal(after.paused,true,'pause was not acknowledged by native playback');
  assert.equal(after.active_kind,guard.kind,'wrong paused action');
  assert(after.phase>=guard.marker&&after.phase>=last.s.phase&&after.phase<0.97,'pause missed active interval '+guard.kind);
}
async function tapNative(page,cdp,key,touch,pauseGuard=null){
  if(pauseGuard)return tapPauseNative(page,key,touch,pauseGuard);
  for(let i=0;i<35;i++){
    const s=await state(page),r=s?.buttons?.[key],b=await page.locator('#canvas').boundingBox();
    assert(r&&valid(r.full)&&b&&Number.isSafeInteger(s.last?.serial),'missing real control '+key);
    if(tappable(r,b)){
      await page.waitForTimeout(220);
      const stable=await state(page),r2=stable?.buttons?.[key],b2=await page.locator('#canvas').boundingBox();
      if(!r2||!tappable(r2,b2)||!sameRect(r.full,r2.full)||!sameRect(r.visible,r2.visible)||stable.last.serial!==s.last.serial)continue;
      const p=center(r2.full,b2),before=stable.last.serial;
      const target=await page.evaluate(({x,y})=>document.elementFromPoint(x,y)?.id||'',p);
      assert.equal(target,'canvas','native control covered by HTML: '+key);
      if(touch) await page.touchscreen.tap(p.x,p.y); else await page.mouse.click(p.x,p.y);
      try{await page.waitForFunction(n=>window.__tarvokaM06Entry?.last?.serial>n,before,{timeout:1800});}catch(e){if(e.name!=='TimeoutError')throw e;}
      const after=await state(page),result=classifyClick(before,after?.last,key);
      trace.push({alias:activeAlias,key,touch,attempt:i,result,before,after:after.last,stage:after.stage,lod:after.lod,point:p});
      if(result==='confirmed')return;
      continue;
    }
    const scroll=clipped(s.scroll);
    assert(inside(scroll),'missing native scroll area');
    const dir=(r.full[1]+r.full[3])>(scroll[1]+scroll[3])?1:-1;
    const p=center(scroll,b);
    if(touch){
      const bar=s.scrollbar,{x,start,end}=scrollbarDrag(bar,b,dir),before=bar.value;
      const hit=await page.evaluate(({x,y})=>document.elementFromPoint(x,y)?.id||'',{x,y:start});
      assert.equal(hit,'canvas','HTML covers native scrollbar');
      const gesture=(type,y)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
      await gesture('touchStart',start);
      try{for(let j=1;j<=16;j++){await gesture('touchMove',start+(end-start)*j/16);await page.waitForTimeout(20);}}
      finally{await gesture('touchEnd',end);}
      await page.waitForFunction(({before,dir})=>dir*(window.__tarvokaM06Entry?.scrollbar?.value-before)>0.1,{before,dir},{timeout:5000});
      const after=await state(page);
      assert(dir*(r.full[1]-after.buttons[key].full[1])>0,'native scrollbar moved without moving control');
      assert.equal(after.last.serial,s.last.serial,'scroll must not activate any action');
      trace.push({alias:activeAlias,key,touch,attempt:i,result:'scroll',before,after:after.scrollbar.value,direction:dir});
    }else{
      await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*90);
    }
    await page.waitForTimeout(touch?650:400);
  }
  throw Error('native control never acknowledged: '+key);
}
function verifyResumed(held,after){
  assert(Number.isSafeInteger(held.playback_id)&&held.playback_id>0,'missing playback id');
  assert.equal(after.playback_id,held.playback_id,'resume restarted playback');
  assert.equal(after.resumes,held.resumes+1,'resume transition was not recorded');
  assert.equal(after.paused,false,'native playback remained paused');
  assert(after.playing===true||after.completed_id===held.playback_id,'resume neither active nor completed');
}
function rasterChange(a,b){
  assert(a&&b&&a.width===b.width&&a.height===b.height,'native viewport dimensions changed between captures');
  assert(Number.isSafeInteger(a.width)&&Number.isSafeInteger(a.height)&&a.width>0&&a.height>0,'invalid viewport dimensions');
  assert(Array.isArray(a.crop)&&Array.isArray(b.crop)&&a.crop.length===4&&b.crop.length===4&&a.crop.every(Number.isSafeInteger)&&b.crop.every(Number.isSafeInteger),'invalid viewport crop');
  assert(a.crop[0]>=0&&a.crop[1]>=0&&a.crop[2]-a.crop[0]===a.width&&a.crop[3]-a.crop[1]===a.height,'invalid crop size');
  assert.deepEqual(a.crop,b.crop,'native viewport moved between captures; raster comparison invalid');
  assert.equal(a.bytes.length,a.width*a.height*4);
  assert.equal(b.bytes.length,b.width*b.height*4);
  let changed=0,warmChanged=0;
  for(let i=0;i<a.bytes.length;i+=4){
    const r=b.bytes[i],g=b.bytes[i+1],blue=b.bytes[i+2];
    if(Math.max(Math.abs(a.bytes[i]-r),Math.abs(a.bytes[i+1]-g),Math.abs(a.bytes[i+2]-blue))>=12){
      changed++;
      if(r>130&&r>g+20&&g>blue+10)warmChanged++;
    }
  }
  return {changed_pixels:changed,warm_changed_pixels:warmChanged};
}
const rasterEvidence=new Map();
async function capture(page,name){
  const s=await state(page),b=await page.locator('#canvas').boundingBox(),bytes=await page.screenshot({path:path.join(out,name+'.png')});
  assert(valid(s.holder)&&b);
  const png=PNG.sync.read(bytes),x0=Math.max(0,Math.ceil(b.x+b.width*s.holder[0])),x1=Math.min(png.width,Math.floor(b.x+b.width*s.holder[2])),y0=Math.max(0,Math.ceil(b.y+b.height*s.holder[1])),y1=Math.min(png.height,Math.floor(b.y+b.height*s.holder[3]));
  assert(x1-x0>=80&&y1-y0>=80);
  const pixels=[],colors=new Set();let warm=0;
  for(let y=y0;y<y1;y++){
    pixels.push(png.data.subarray((y*png.width+x0)*4,(y*png.width+x1)*4));
    for(let x=x0;x<x1;x++){
      const i=(y*png.width+x)*4,[r,g,b]=png.data.subarray(i,i+3);
      if(r>130&&r>g+20&&g>b+10)warm++;
      if(y%4===0&&x%4===0)colors.add(png.data.readUInt32BE(i));
    }
  }
  assert(colors.size>=12,'native viewport is blank or flat');
  const crop=Buffer.concat(pixels);
  rasterEvidence.set(name,{width:x1-x0,height:y1-y0,crop:[x0,y0,x1,y1],bytes:crop});
  return {frame:hash(bytes),viewport:hash(crop),colors:colors.size,warm,crop:[x0,y0,x1,y1]};
}
function rasterSelfTest(){
  const frame=(width=10,height=10,x=0,y=0)=>({width,height,crop:[x,y,x+width,y+height],bytes:Buffer.alloc(width*height*4)});
  const a=frame(),b=frame();
  let passed=0;
  const check=(label,fn)=>{fn();passed++;console.log('PASS '+label);};
  check('identical RGB',()=>assert.deepEqual(rasterChange(a,b),{changed_pixels:0,warm_changed_pixels:0}));
  b.bytes[0]=11;
  check('delta 11 ignored',()=>assert.equal(rasterChange(a,b).changed_pixels,0));
  b.bytes[0]=12;
  check('delta 12 counted',()=>assert.equal(rasterChange(a,b).changed_pixels,1));
  for(let i=0;i<35;i++){b.bytes[i*4]=200;b.bytes[i*4+1]=100;b.bytes[i*4+2]=60;}
  check('35 real warm pixels',()=>assert.deepEqual(rasterChange(a,b),{changed_pixels:35,warm_changed_pixels:35}));
  b.bytes[35*4+3]=255;
  check('alpha-only difference ignored',()=>assert.equal(rasterChange(a,b).changed_pixels,35));
  check('dimension mismatch',()=>assert.throws(()=>rasterChange(a,frame(20,5)),/dimensions changed/));
  check('shifted crop',()=>assert.throws(()=>rasterChange(a,frame(10,10,1,0)),/viewport moved/));
  check('missing crop',()=>assert.throws(()=>rasterChange(a,{...b,crop:null}),/invalid viewport crop/));
  check('fractional crop',()=>assert.throws(()=>rasterChange(a,{...b,crop:[0.5,0,10.5,10]}),/invalid viewport crop/));
  check('wrong crop size',()=>assert.throws(()=>rasterChange({...a,crop:[0,0,9,10]},b),/invalid crop size/));
  check('truncated RGBA',()=>assert.throws(()=>rasterChange(a,{...b,bytes:Buffer.alloc(399)})));
  check('empty viewport',()=>assert.throws(()=>rasterChange(frame(0,10),frame(0,10)),/invalid viewport dimensions/));
  check('full native button center',()=>assert(tappable({full:[.1,.2,.3,.3],visible:[.1,.2,.3,.3]},{x:0,y:0,width:1000,height:600})));
  check('clipped sliver rejected',()=>assert(!tappable({full:[.1,.2,.3,.3],visible:[.1,.28,.3,.3]},{x:0,y:0,width:1000,height:600})));
  check('moving rect rejected',()=>assert(!sameRect([.1,.2,.3,.3],[.1,.21,.3,.31])));
  check('missed click retriable',()=>assert.equal(classifyClick(3,{serial:3,action:'old'},'damage_2'),'missed'));
  check('actual native receipt',()=>assert.equal(classifyClick(3,{serial:4,action:'damage_2'},'damage_2'),'confirmed'));
  check('wrong action rejected',()=>assert.throws(()=>classifyClick(3,{serial:4,action:'damage_1'},'damage_2'),/wrong native action/));
  check('duplicate action rejected',()=>assert.throws(()=>classifyClick(3,{serial:5,action:'damage_2'},'damage_2'),/unexpected number/));
  const bar={rect:[.99,0,1,1],value:0,min:0,max:1040,page:390},canvas={x:0,y:0,width:844,height:390};
  check('touch scroll starts on native thumb',()=>{const p=scrollbarDrag(bar,canvas,1);assert(p.x>835&&p.start>0&&p.end>p.start);});
  check('touch scroll returns upward',()=>{const p=scrollbarDrag({...bar,value:650},canvas,-1);assert(p.end<p.start);});
  check('scroll end limit rejected',()=>assert.throws(()=>scrollbarDrag({...bar,value:650},canvas,1),/limit/));
  check('invalid native scrollbar rejected',()=>assert.throws(()=>scrollbarDrag({...bar,page:1040},canvas,1),/range/));
  const held={playback_id:9,resumes:2,paused:true};
  check('resume still active',()=>verifyResumed(held,{playback_id:9,resumes:3,paused:false,playing:true,completed_id:8}));
  check('resume already naturally completed',()=>verifyResumed(held,{playback_id:9,resumes:3,paused:false,playing:false,completed_id:9}));
  check('resume restart rejected',()=>assert.throws(()=>verifyResumed(held,{playback_id:10,resumes:3,paused:false,playing:true}),/restarted/));
  check('false completion rejected',()=>assert.throws(()=>verifyResumed(held,{playback_id:9,resumes:3,paused:false,playing:false,completed_id:8}),/neither/));
  check('no resume receipt rejected',()=>assert.throws(()=>verifyResumed(held,{playback_id:9,resumes:2,paused:false,playing:true}),/recorded/));
  const g={kind:'attack',flag:'attack',id:9,marker:.22};
  const live={playing:true,paused:false,active_kind:'attack',playback_id:9,attack:true,phase:.4};
  check('time-sensitive pause active',()=>assert(pauseWindow(live,g)));
  for(const [label,patch] of Object.entries({'late phase':{phase:.9},'early phase':{phase:.1},'stale playback':{playback_id:10},'wrong action':{active_kind:'impact'},'completed action':{playing:false},'already paused':{paused:true},'missing visual marker':{attack:false}}))
    check('time-sensitive pause rejects '+label,()=>assert(!pauseWindow({...live,...patch},g)));
  const sample={s:{...live,last:{serial:4}},r:{full:[.1,.2,.3,.3],visible:[.1,.2,.3,.3]},b:{x:0,y:0,width:1000,height:600},target:'canvas',observed_ms:100};
  const next={...sample,s:{...sample.s,phase:.45},observed_ms:101};
  check('atomic native pause dispatch',()=>assert.deepEqual(pauseDispatchPoint(sample,next,g,'m06_attack'),{x:200,y:150}));
  for(const [label,patch] of Object.entries({
    'expired phase':{s:{...next.s,phase:.95}},
    'changed serial':{s:{...next.s,last:{serial:5}}},
    'moved button':{r:{full:[.1,.21,.3,.31],visible:[.1,.21,.3,.31]}},
    'clipped button':{r:{full:[.1,.2,.3,.3],visible:[.1,.29,.3,.3]}},
    'moved canvas':{b:{...next.b,x:5}},
    'covered canvas':{target:'overlay'},
    'stale clock':{observed_ms:99},
    'regressed phase':{s:{...next.s,phase:.35}}
  }))check('atomic pause rejects '+label,()=>assert.throws(()=>pauseDispatchPoint(sample,{...next,...patch},g,'m06_attack')));
  const privateIdentity={published:false,source_commit:'a'.repeat(40),bundle_sha256:'b'.repeat(64),files:{'index.pck':'b'.repeat(64)}};
  check('private immutable package identity',()=>checkPrivatePackage(privateIdentity,'http://127.0.0.1:8129/'));
  for(const [label,manifest,url] of [
    ['published',{...privateIdentity,published:true},'http://127.0.0.1:8129/'],
    ['nonlocal',privateIdentity,'https://example.com/'],
    ['wrong PCK',{...privateIdentity,files:{'index.pck':'c'.repeat(64)}},'http://127.0.0.1:8129/'],
    ['bad source',{...privateIdentity,source_commit:'latest'},'http://127.0.0.1:8129/']
  ])check('private package rejects '+label,()=>assert.throws(()=>checkPrivatePackage(manifest,url)));
  console.log('PASS M06 raster and control self-test: '+passed+' cases');
}
// Test the real asynchronous input path with a deterministic page double.
// This does not certify a physical touch, browser rendering or audio output.
async function dispatchSelfTest(){
  const guard={kind:'attack',flag:'attack',id:9,marker:.3};
  const sample={s:{playing:true,paused:false,active_kind:'attack',attack:true,phase:.4,playback_id:9,last:{serial:4}},r:{full:[.1,.2,.3,.3],visible:[.1,.2,.3,.3]},b:{x:0,y:0,width:1000,height:600},target:'canvas',observed_ms:100};
  let cases=0;
  for(const scenario of ['mouse','touch','late','wrong-id','no-ack','overlay','duplicate','regressed-ack']){
    const calls=[];
    let reads=0;
    const after={...sample.s,phase:.5,paused:true,playing:false,last:{serial:5,action:'m06_attack'}};
    if(scenario==='late')after.phase=.99;
    if(scenario==='wrong-id')after.playback_id=10;
    if(scenario==='no-ack')after.last={serial:4,action:'old'};
    if(scenario==='duplicate')after.last.serial=6;
    if(scenario==='regressed-ack')after.phase=.35;
    const page={
      evaluate:async()=>{calls.push('evaluate');reads++;return reads===1?sample:reads===2?{...sample,observed_ms:101,target:scenario==='overlay'?'overlay':'canvas'}:after;},
      mouse:{click:async(x,y)=>{assert.deepEqual([x,y],[200,150]);calls.push('mouse');}},
      touchscreen:{tap:async(x,y)=>{assert.deepEqual([x,y],[200,150]);calls.push('touch');}},
      waitForFunction:async()=>{calls.push('ack');}
    };
    const start=trace.length;
    let error=null;
    try{await tapNative(page,null,'m06_attack',scenario==='touch',guard);}catch(e){error=e;}
    const good=scenario==='mouse'||scenario==='touch';
    assert.equal(error===null,good,'unexpected async result '+scenario);
    assert.deepEqual(calls,scenario==='overlay'?['evaluate','evaluate']:['evaluate','evaluate',scenario==='touch'?'touch':'mouse','ack','evaluate']);
    if(good){
      assert.equal(trace.length,start+2);
      assert.equal(trace[start].result,'pause-dispatch');
      assert.equal(trace[start+1].result,'confirmed');
      assert.equal(trace[start+1].phase,.5);
      assert.deepEqual(trace[start].dispatch,trace[start+1].dispatch);
    }else if(scenario==='overlay')assert.equal(trace.length,start);
    cases++;
  }
  trace.length=0;
  console.log('PASS M06 asynchronous native pause dispatch self-test: '+cases+' cases');
}
if(process.argv.includes('--self-test')){rasterSelfTest();dispatchSelfTest().catch(e=>{console.error(e);process.exitCode=1;});}
else (async()=>{
  ({chromium}=require(process.cwd()+'/node_modules/playwright-core'));
  ({PNG}=require(process.cwd()+'/node_modules/pngjs'));
  ({observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package}=require('./check_a08_shared_webgl.cjs'));
  fs.mkdirSync(out,{recursive:true});
  const manifestUrl=new URL(privatePackage?'a04-qa-identity.json':'studio-version.json',base);
  manifestUrl.searchParams.set('rev',process.env.EXPECTED_SOURCE||'');
  const response=await fetch(manifestUrl,{headers:{'Cache-Control':'no-cache'}});
  assert(response.ok,'manifest HTTP '+response.status);
  const manifest=await response.json();
  if(privatePackage)checkPrivatePackage(manifest,base);
  for(const [key,value] of Object.entries({source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,m06_revision:process.env.EXPECTED_M06_REVISION,m06_source_sha256:process.env.EXPECTED_M06_SOURCE,m06_entry:'?unidad=m06'})){
    assert.equal(typeof value,'string','missing expectation '+key);
    assert.equal(manifest[key],value,key);
    if(process.env.M06_MANIFEST)assert.equal(manifest[key],JSON.parse(fs.readFileSync(process.env.M06_MANIFEST,'utf8'))[key],'served manifest '+key);
  }
  assert.match(manifest.m06_source_sha256,/^[a-f0-9]{64}$/);
  if(process.env.EXPECTED_M06_COMBAT_SOURCE||manifest.m06_combat_source_sha256){
    assert.match(process.env.EXPECTED_M06_COMBAT_SOURCE||'',/^[a-f0-9]{64}$/,'missing exact combat source expectation');
    assert.equal(manifest.m06_combat_source_sha256,process.env.EXPECTED_M06_COMBAT_SOURCE,'exact M06 combat source');
    if(process.env.M06_MANIFEST)assert.equal(manifest.m06_combat_source_sha256,JSON.parse(fs.readFileSync(process.env.M06_MANIFEST,'utf8')).m06_combat_source_sha256,'served combat source');
  }
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height,touch] of [['m06',1280,720,false],['submarino',844,390,true]]){
      activeAlias=alias;
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch});
      const errors=[];
      try{
        page.on('pageerror',e=>errors.push(String(e)));
        page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed/i.test(m.text()))errors.push(m.text());});
        await page.addInitScript(observeA08Canvas);
        await PauseAudio.install(page);
        const cdp=await page.context().newCDPSession(page);
        const transfers=await watchA08Packages(cdp,manifest.source_commit,manifest.bundle_sha256,base);
        const url=new URL(base);url.searchParams.set('unidad',alias);
        assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        // Private exports intentionally use the unmodified Godot HTML shell.
        // Production shared viewer retains all catalog/navigation assertions.
        if(!privatePackage){
          const link=page.locator('#tarvoka-engineer-build a[href="?unidad=m06"]');
          assert.equal(await link.count(),1,'single link in same viewer');
          assert.equal(await link.evaluate(el=>el.href),new URL(manifest.m06_entry,base).href);
          const menu=page.locator('#tarvoka-a02-compact-nav');
          assert.equal(await menu.count(),1);assert.equal(await menu.evaluate(el=>el.open),false);
        }
        await page.waitForFunction(()=>window.__tarvokaM06Entry?.native_viewport===true,null,{timeout:180000});
        const render=await awaitA08Render(page),entry=await state(page),transfer=await requireA08Package(transfers,0);
        assert.equal(entry.role,'submarine');assert.equal(entry.revision,manifest.m06_revision);
        assert.equal(entry.same_selector,true);assert.equal(entry.lod,13);assert.equal(entry.stage,0);
        const frames={idle:await capture(page,alias+'-idle')};
        const heldPhases={};
        const pauseAudio=PauseAudio.session(page,out,alias);
        for(const key of ['move','attack','impact']){
          const action='m06_'+key,flag=key==='move'?'wake':key;
          const marker=PauseAudio.marker(key);
          await pauseAudio.begin();
          await tapNative(page,cdp,action,touch);
          await page.waitForFunction(({key,flag,marker})=>{
            const s=window.__tarvokaM06Entry;
            return s?.playing===true&&s.active_kind===key&&s[flag]===true&&s.phase>=marker&&s.phase<0.75;
          },{key,flag,marker},{timeout:15000});
          // Same visible native action toggles pause; pin the exact in-flight playback.
          const active=await state(page);
          const guard={kind:key,flag,id:active.playback_id,marker};
          assert(Number.isSafeInteger(guard.id)&&guard.id>0&&pauseWindow(active,guard),'missing active native pause window '+key);
          await tapNative(page,cdp,action,touch,guard);
          const held=await wait(page,()=>window.__tarvokaM06Entry?.paused===true);
          assert(held.phase>=marker,'pause occurred before audio marker');
          await pauseAudio.end(key+'-active');
          await page.waitForTimeout(300);
          await pauseAudio.begin();
          assert.equal(held.active_kind,key);assert.equal(held[flag],true);
          assert(held.phase>0.1&&held.phase<0.97,'pause missed active interval '+key);
          const draws=await page.evaluate(()=>window.__a08CanvasAudit.draws);
          await page.waitForFunction(n=>window.__a08CanvasAudit.draws>=n+64,draws,{timeout:30000});
          frames[key]=await capture(page,alias+'-'+key);
          const frozen=await state(page);
          assert.equal(frozen.paused,true);assert.equal(frozen.phase,held.phase);assert.equal(frozen[flag],true);
          heldPhases[key]={phase:held.phase,draws_before:draws,draws_after:await page.evaluate(()=>window.__a08CanvasAudit.draws),receipt:held};
          const proof=rasterChange(rasterEvidence.get(alias+'-idle'),rasterEvidence.get(alias+'-'+key));
          assert(proof.changed_pixels>=35,'insufficient paused actual raster change '+key+' '+JSON.stringify(proof));
          await page.waitForTimeout(450);
          await pauseAudio.end(key+'-paused');
          await pauseAudio.begin();
          await tapNative(page,cdp,action,touch);
          const resumed=await state(page);
          verifyResumed(held,resumed);
          await page.waitForFunction(id=>{const s=window.__tarvokaM06Entry;return s?.completed_id===id&&s.playback_id===id&&!s.playing&&!s.paused;},held.playback_id,{timeout:15000});
          heldPhases[key].resumed=resumed;
          heldPhases[key].completed=await state(page);
          await pauseAudio.end(key+'-resumed');
          await page.waitForTimeout(300);await pauseAudio.begin();await page.waitForTimeout(450);await pauseAudio.end(key+'-complete');
          PauseAudio.assertReceipt(key,held,resumed,heldPhases[key].completed);
        }
        await tapNative(page,cdp,'m06_dive',touch);
        const dive=await wait(page,()=>window.__tarvokaM06Entry?.depth===1&&!window.__tarvokaM06Entry?.playing);
        assert(dive.sink_y < -1);
        await tapNative(page,cdp,'m06_lod6',touch);
        const low=await wait(page,()=>window.__tarvokaM06Entry?.lod===6);
        assert.notEqual(low.actor,dive.actor);assert.equal(low.depth,1);assert.equal(low.sink_y,dive.sink_y);
        await tapNative(page,cdp,'m06_lod13',touch);
        const high=await wait(page,()=>window.__tarvokaM06Entry?.lod===13);
        assert.notEqual(high.actor,low.actor);assert.equal(high.depth,1);
        await tapNative(page,cdp,'m06_surface',touch);
        const surface=await wait(page,()=>window.__tarvokaM06Entry?.depth===0&&!window.__tarvokaM06Entry?.playing);
        assert.equal(surface.sink_y,0);frames.surface=await capture(page,alias+'-surface');
        await tapNative(page,cdp,'damage_2',touch);
        await wait(page,()=>window.__tarvokaM06Entry?.stage===2&&window.__tarvokaM06Entry?.smoke&&!window.__tarvokaM06Entry?.fire);
        frames.d2=await capture(page,alias+'-d2');
        await tapNative(page,cdp,'damage_3',touch);
        await wait(page,()=>window.__tarvokaM06Entry?.stage===3&&window.__tarvokaM06Entry?.fire);
        frames.d3=await capture(page,alias+'-d3');
        await tapNative(page,cdp,'damage_4',touch);
        const settled=await wait(page,()=>window.__tarvokaM06Entry?.stage===4&&window.__tarvokaM06Entry?.sink_phase===1&&!window.__tarvokaM06Entry?.playing);
        assert(settled.sink_y< -2);
        await tapNative(page,cdp,'m06_attack',touch);
        const blocked=await state(page);
        assert.equal(blocked.sink_y,settled.sink_y);assert.equal(blocked.playing,false);
        await tapNative(page,cdp,'damage_0',touch);
        const restored=await wait(page,()=>window.__tarvokaM06Entry?.stage===0&&!window.__tarvokaM06Entry?.playing);
        assert.equal(restored.sink_y,0);assert.equal(restored.depth,0);assert.equal(restored.smoke,false);assert.equal(restored.fire,false);
        frames.restored=await capture(page,alias+'-restored');
        const pixelProof={};
        for(const [key,a,b] of [['move','idle','move'],['attack','idle','attack'],['impact','attack','impact'],['fire','d2','d3'],['repair','d3','restored']]){
          const proof=rasterChange(rasterEvidence.get(alias+'-'+a),rasterEvidence.get(alias+'-'+b));
          assert(proof.changed_pixels>=35,'insufficient actual raster change '+key);pixelProof[key]=proof;
        }
        assert(pixelProof.fire.warm_changed_pixels>=10,'D3 needs visible warm pixels');
        rasterEvidence.clear();assert.deepEqual(errors,[]);
        reports.push({alias,width,height,touch,entry,render,transfer,dive,low,high,surface,settled,blocked,restored,heldPhases,frames,pixelProof,pause_audio:pauseAudio.reports,pause_audio_hashes:pauseAudio.hashes});
        await cdp.detach();await page.close();
      }catch(error){
        const snapshot=await state(page).catch(()=>null);
        fs.writeFileSync(path.join(out,alias+'-failure.json'),JSON.stringify({error:String(error),snapshot,trace,errors},null,2));
        await page.screenshot({path:path.join(out,alias+'-failure.png')}).catch(()=>{});
        throw error;
      }
    }
  }finally{await browser.close();}
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({manifest,reports,trace,private_package:privatePackage,pause_dispatch_schema:1},null,2));
  console.log('PASS M06 NAVAL PAUSE AUDIO: 24 raw destination windows on exact native views');
  console.log(privatePackage?'PASS M06 PRIVATE WEBGL: exact bundle, desktop/touch native controls':'PASS M06 REAL SHARED WEBGL: exact bundle, desktop/touch native controls');
})().catch(e=>{console.error(e);process.exitCode=1;});
