const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const fs=require('node:fs');
const {createHash}=require('node:crypto');
// Observe the actual Godot canvas without creating a context or issuing draws.
function observeA08Canvas(host=window){
  const audit={contexts:0,draws:0,lost:0};
  const tracked=new WeakSet();
  host.__a08CanvasAudit=audit;
  const originalContext=host.HTMLCanvasElement.prototype.getContext;
  host.HTMLCanvasElement.prototype.getContext=function(type,...args){
    const context=originalContext.call(this,type,...args);
    if(context&&this.id==='canvas'&&(type==='webgl2'||type==='webgl')&&!tracked.has(context)){
      tracked.add(context);audit.contexts++;
      this.addEventListener('webglcontextlost',()=>audit.lost++);
    }
    return context;
  };
  for(const ctor of [host.WebGLRenderingContext,host.WebGL2RenderingContext]){
    if(!ctor)continue;
    for(const name of ['drawElements','drawArrays','drawElementsInstanced','drawArraysInstanced']){
      const original=Object.getOwnPropertyDescriptor(ctor.prototype,name)?.value;
      if(typeof original!=='function')continue;
      ctor.prototype[name]=function(...args){
        const result=original.apply(this,args);
        if(tracked.has(this))audit.draws++;
        return result;
      };
    }
  }
}
function verifyA08Render(start,end){
  if(!start||!end||!Number.isInteger(start.contexts)||start.contexts<1||end.contexts!==start.contexts||start.lost!==0||end.lost!==0||!Number.isInteger(start.draws)||start.draws<16||!Number.isInteger(end.draws)||end.draws<start.draws+16)throw Error('Actual A08 WebGL draws not sustained');
  return {contexts:end.contexts,draws:end.draws,delta:end.draws-start.draws,lost:end.lost};
}
async function awaitA08Render(page){
  await page.waitForFunction(()=>window.__a08CanvasAudit?.contexts>0&&window.__a08CanvasAudit.draws>=16,null,{timeout:120000});
  await page.locator('#status').waitFor({state:'hidden',timeout:120000});
  await page.locator('#canvas').waitFor({state:'visible',timeout:15000});
  const start=await page.evaluate(()=>({...window.__a08CanvasAudit}));
  await page.waitForFunction(n=>window.__a08CanvasAudit.draws>=n+16||window.__a08CanvasAudit.lost>0,start.draws,{timeout:30000});
  return verifyA08Render(start,await page.evaluate(()=>({...window.__a08CanvasAudit})));
}
function isA08PackageResponse(url,base){
  const expected=new URL('index.pck',base),actual=new URL(url);
  return actual.origin===expected.origin&&actual.pathname===expected.pathname;
}
async function verifyBrowserPackage(response,expected,base,source){
  const url=response.url(),root=new URL('index.pck',base).href;
  if(!isA08PackageResponse(url,base)||![root,root+'?rev='+source].includes(url)||response.status()!==200||response.fromServiceWorker()||!/^[0-9a-f]{64}$/.test(expected||''))throw Error('Wrong actual browser PCK response');
  const bytes=await response.body();
  if(!bytes.length||bytes.length>128*1024*1024||createHash('sha256').update(bytes).digest('hex')!==expected)throw Error('Actual browser Godot PCK bytes differ');
  return {url,sha256:expected,bytes:bytes.length};
}
// Dedicated CDP buffer: Playwright's default inspector cache evicted the
// 36 MB package in run 47993847592. Observe completed native transfers only.
async function watchA08Packages(client,source,bundle,base){
  const receipts=[],pending=new Map();
  await client.send('Network.enable',{maxTotalBufferSize:256*1024*1024,maxResourceBufferSize:128*1024*1024});
  await client.send('Network.setCacheDisabled',{cacheDisabled:true});
  await client.send('Network.setBypassServiceWorker',{bypass:true});
  client.on('Network.responseReceived',event=>{
    const r=event.response;
    if(!isA08PackageResponse(r.url,base))return;
    let complete;
    const promise=new Promise(resolve=>{complete=resolve;});
    receipts.push(promise);
    pending.set(event.requestId,{r,complete});
  });
  client.on('Network.loadingFailed',event=>{
    const entry=pending.get(event.requestId);
    if(entry){pending.delete(event.requestId);entry.complete({error:event.errorText||'PCK transfer failed'});}
  });
  client.on('Network.loadingFinished',event=>{
    const entry=pending.get(event.requestId);
    if(!entry)return;
    pending.delete(event.requestId);
    const r=entry.r;
    (async()=>{
      if(r.fromDiskCache||r.fromPrefetchCache)throw Error('Actual browser PCK unexpectedly cached');
      return verifyBrowserPackage({url:()=>r.url,status:()=>r.status,fromServiceWorker:()=>Boolean(r.fromServiceWorker),
        body:async()=>{
          const body=await client.send('Network.getResponseBody',{requestId:event.requestId});
          if(body.base64Encoded!==true)throw Error('Expected binary PCK response');
          return Buffer.from(body.body,'base64');
        }},bundle,base,source);
    })().then(value=>entry.complete({value}),error=>entry.complete({error:String(error)}));
  });
  return receipts;
}
async function requireA08Package(receipts,index){
  if(receipts.length!==index+1)throw Error('Expected exactly one new native PCK transfer, got '+(receipts.length-index));
  const observed=await receipts[index];
  if(!observed.value)throw Error(observed.error||'Missing native PCK receipt');
  return observed.value;
}
// Native Godot Control coordinates are normalized to the real canvas.
// Never invoke native actions from JavaScript.
function a08ValidRect(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];}
function a08Inside(r){return a08ValidRect(r)&&r.every(v=>v>=-0.001&&v<=1.001);}
function a08Center(r,b){
  if(!a08ValidRect(r)||!b||!(b.width>0&&b.height>0))throw Error('Invalid A08 native control geometry');
  return {x:b.x+b.width*(r[0]+r[2])/2,y:b.y+b.height*(r[1]+r[3])/2};
}
function a08ScrollbarDrag(bar,b,dir){
  if(!bar||!a08Inside(bar.rect)||![bar.value,bar.min,bar.max,bar.page].every(Number.isFinite)||![-1,1].includes(dir))throw Error('Missing native A08 scrollbar');
  const range=bar.max-bar.min,travel=range-bar.page;
  if(!(bar.page>0&&travel>0))throw Error('A08 sidebar has no scrollable range');
  const h=(bar.rect[3]-bar.rect[1])*b.height,top=b.y+bar.rect[1]*b.height,thumb=h*Math.min(1,bar.page/range);
  const position=Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const start=top+thumb/2+(h-thumb)*position,end=Math.max(top+thumb/2,Math.min(top+h-thumb/2,start+dir*Math.max(18,(h-thumb)*0.28)));
  if(Math.abs(end-start)<=2)throw Error('A08 scroll reached native limit');
  return {x:a08Center(bar.rect,b).x,start,end};
}
async function auditA08NativeControls(page,mobile,{production=false}={}){
  const canvas=page.locator('#canvas'),client=mobile?await page.context().newCDPSession(page):null;
  const snap=()=>page.evaluate(()=>window.__tarvokaA08Controls);
  const trace=[];
  function modeState(s){
    return s.wing_requested===!production&&(!production||(s.production_version==='1.11.0'&&s.production_active===true));
  }
  async function press(rect){
    const b=await canvas.boundingBox();
    if(!a08Inside(rect)||!b||(rect[2]-rect[0])*b.width<8||(rect[3]-rect[1])*b.height<8)throw Error('A08 control not visibly clickable');
    const p=a08Center(rect,b);
    if(mobile)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
  }
  async function select(key){
    for(let attempt=0;attempt<35;attempt++){
      const c=await snap(),item=c?.buttons?.[key],b=await canvas.boundingBox();
      if(!item||!a08ValidRect(item.full)||!a08Inside(c.scroll)||!b||item.label_fits!==true)throw Error('Missing or clipped native A08 control '+key);
      const v=item.visible;
      if(a08Inside(v)&&(v[3]-v[1])*b.height>=12&&(v[2]-v[0])*b.width>=12){
        const before=c.last.serial;
        await press(v);
        await page.waitForFunction(n=>window.__tarvokaA08Controls?.last?.serial>n,before,{timeout:15000});
        const after=await snap();
        if(after.last.serial!==before+1||after.last.action!==key)throw Error('Wrong actual A08 native action '+JSON.stringify(after.last));
        trace.push({key,attempt,before,after:after.last.serial});
        return after;
      }
      const dir=(item.full[1]+item.full[3])/2>(c.scroll[1]+c.scroll[3])/2?1:-1;
      if(mobile){
        const {x,start,end}=a08ScrollbarDrag(c.scrollbar,b,dir),before=c.scrollbar.value;
        const touch=(type,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
        await touch('touchStart',start);
        try{for(let i=1;i<=16;i++){await touch('touchMove',start+(end-start)*i/16);await page.waitForTimeout(20);}}
        finally{await touch('touchEnd',end);}
        await page.waitForFunction(({before,dir})=>dir*(window.__tarvokaA08Controls?.scrollbar?.value-before)>0.1,{before,dir},{timeout:5000});
        const after=await snap();
        if(!(dir*(item.full[1]-after.buttons[key].full[1])>0))throw Error('A08 scrollbar moved without native control');
      }else{
        const p=a08Center(c.scroll,b);await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*100);await page.waitForTimeout(450);
      }
    }
    throw Error('A08 native control unreachable '+key);
  }
  try{
    await page.waitForFunction(()=>window.__tarvokaA08Controls?.role==='bomber',null,{timeout:15000});
    let initial=await snap();
    if(initial.tab!==0){await press(initial.animate_tab);await page.waitForFunction(()=>window.__tarvokaA08Controls?.tab===0);initial=await snap();}
    if(!modeState(initial.state)||initial.state.lod!==13||initial.state.stage!==0||initial.state.wing_active!==true||initial.state.wing_visible!==6)throw Error('Wrong initial native A08 control state');
    let actor=initial.state.actor;
    await select('a08_attack');
    await page.waitForFunction(()=>window.__tarvokaA08Controls?.last?.peak_bay_angle>0.5&&window.__tarvokaA08Controls.state.playing===false&&window.__tarvokaA08Controls.state.bay_angle<0.001,null,{timeout:15000});
    const attack=await snap();
    if(attack.state.actor!==actor||!modeState(attack.state))throw Error('A08 bomb bay action replaced actor');
    await select('damage_4');
    await page.waitForFunction(()=>window.__tarvokaA08Controls?.state?.stage===4&&window.__tarvokaA08Controls.state.playing===false,null,{timeout:15000});
    const wreck=await snap();
    if(wreck.state.actor!==actor||!modeState(wreck.state)||wreck.state.wing_visible!==5)throw Error('Actual destroyed fitting not hidden');
    const repaired=await select('damage_0');
    if(repaired.state.actor!==actor||!modeState(repaired.state)||repaired.state.stage!==0||repaired.state.wing_visible!==6)throw Error('Actual native repair failed');
    const lods=[];
    for(const lod of [6,8,13]){
      const result=await select('a08_lod'+lod),s=result.state;
      if(s.actor===actor||s.lod!==lod||s.stage!==0||!modeState(s)||s.wing_active!==(lod===13)||s.wing_visible!==(lod===13?6:0))throw Error('Wrong real A08 LOD change '+JSON.stringify(s));
      actor=s.actor;lods.push(s);
    }
    await awaitA08Render(page);
    return {input:mobile?'touch':'mouse',trace,attack:attack.last,wreck:wreck.state,repaired:repaired.state,lods};
  }finally{if(client)await client.detach();}
}
// Compare only the 3D viewport, with a small raster allowance around
// actual projected fitting vertices. UI and navigation text cannot pass.
function compareA08WingRaster(before,after,neutral,wing,canvas,receiptKey='wing_fittings',expectedParts=6){
  if(before.width!==after.width||before.height!==after.height||!canvas||!(canvas.width>0&&canvas.height>0))throw Error('Incompatible A08 raster dimensions');
  const holder=wing[receiptKey]?.holder;
  if(!a08Inside(holder)||!a08Inside(neutral.model_holder)||!a08Inside(wing.model_holder))throw Error('Invalid actual A08 viewport rectangle');
  if(holder.some((v,i)=>Math.abs(v-neutral.model_holder[i])>0.001||Math.abs(v-wing.model_holder[i])>0.001))throw Error('A08 wing comparison changed viewport');
  const scaleRect=(r,pad=0)=>[
    Math.max(0,Math.floor(canvas.x+r[0]*canvas.width)-pad),
    Math.max(0,Math.floor(canvas.y+r[1]*canvas.height)-pad),
    Math.min(before.width,Math.ceil(canvas.x+r[2]*canvas.width)+pad),
    Math.min(before.height,Math.ceil(canvas.y+r[3]*canvas.height)+pad)];
  const region=scaleRect(holder),parts=wing[receiptKey].parts.map(p=>{
    const r=p.screen_rect;
    if(!a08Inside(r)||r[0]<holder[0]-0.001||r[1]<holder[1]-0.001||r[2]>holder[2]+0.001||r[3]>holder[3]+0.001)throw Error('Invalid projected A08 fitting '+p.path);
    return {path:p.path,rect:scaleRect(r,4),changed:0};
  });
  if(region[2]-region[0]<100||region[3]-region[1]<100||parts.length!==expectedParts)throw Error('Invalid A08 raster inventory');
  let inside=0,outside=0,maxOutside=0;
  const colorsBefore=new Set(),colorsAfter=new Set();
  for(let y=region[1];y<region[3];y++)for(let x=region[0];x<region[2];x++){
    const i=(y*before.width+x)*4;
    if(before.data[i+3]!==255||after.data[i+3]!==255)throw Error('Nonopaque actual A08 viewport');
    colorsBefore.add((before.data[i]<<16)|(before.data[i+1]<<8)|before.data[i+2]);
    colorsAfter.add((after.data[i]<<16)|(after.data[i+1]<<8)|after.data[i+2]);
    const delta=Math.max(...[0,1,2].map(k=>Math.abs(before.data[i+k]-after.data[i+k])));
    if(delta<=6)continue;
    const fitting=parts.filter(p=>x>=p.rect[0]&&x<p.rect[2]&&y>=p.rect[1]&&y<p.rect[3]);
    if(fitting.length){inside++;for(const p of fitting)p.changed++;}
    else{outside++;maxOutside=Math.max(maxOutside,delta);}
  }
  // The native fitting-mask audit is stricter than this browser projection
  // check. A small allowance covers antialiasing and browser raster noise.
  if(colorsBefore.size<32||colorsAfter.size<32||inside<12||outside>Math.max(12,Math.ceil(inside*.05)))throw Error('A08 wing raster changes not local to actual fittings '+JSON.stringify({inside,outside,maxOutside}));
  return {region,inside,outside,maxOutside,colorsBefore:colorsBefore.size,colorsAfter:colorsAfter.size,parts};
}
// Independent byte proof; a matching JSON manifest alone cannot certify a PCK.
async function verifyPackage(response,expected){
  if(!/^[0-9a-f]{64}$/.test(expected||'')||!response.ok||!response.body)throw Error('Invalid A08 package response or digest');
  const hash=createHash('sha256');let bytes=0;
  for await(const chunk of response.body){hash.update(chunk);bytes+=chunk.byteLength;}
  const actual=hash.digest('hex');
  if(bytes===0||actual!==expected)throw Error('Served A08 Godot package differs from manifest');
  return {sha256:actual,bytes};
}
// A total triangle count could be forged by unrelated meshes: require all six
// actual named, opaque, UV-mapped wing fittings with their shared atlases.
function verifyWingFittings(info){
  const evidence=info.wing_fittings;
  if(!evidence||evidence.triangles!==168||evidence.materials!==2||evidence.atlases!==2||evidence.visible_count!==6||!Array.isArray(evidence.parts)||evidence.parts.length!==6)throw Error('Missing actual A08 wing hardware receipt');
  const expected=new Set([-1,1].flatMap(side=>[['LeadingEdgeArmor','ReviewLeadingJoint'],['DorsalShoulder','ReviewShoulderService'],['OuterWing','ReviewOuterService']].map(([support,name])=>'Airframe/Wing_'+side+'/'+support+'/'+name)));
  for(const part of evidence.parts){
    if(!expected.delete(part.path)||part.triangles!==28||!Number.isInteger(part.vertices)||part.vertices<3||part.uv_count!==part.vertices||part.opaque!==true||part.visible!==true||part.support_visible!==true||JSON.stringify(part.albedo_size)!=='[64,64]'||JSON.stringify(part.roughness_size)!=='[64,64]')throw Error('Invalid A08 wing hardware '+JSON.stringify(part));
  }
  if(expected.size)throw Error('Missing named A08 wing fitting');
}
module.exports={observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,compareA08WingRaster,verifyWingFittings,auditA08NativeControls};
if(require.main===module){
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_EVIDENCE_DIR||'build/qa/a08-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^V[0-9.]+ EN REVISION$/.test(manifest.a08||''))throw Error('Missing A08 manifest');
  if(!/^[0-9a-f]{40}$/.test(manifest.source_commit||'')||!/^[0-9a-f]{64}$/.test(manifest.bundle_sha256||''))throw Error('Invalid A08 build identity');
  if(process.env.EXPECTED_SOURCE&&manifest.source_commit!==process.env.EXPECTED_SOURCE)throw Error('Wrong A08 build source');
  if(process.env.EXPECTED_BUNDLE&&manifest.bundle_sha256!==process.env.EXPECTED_BUNDLE)throw Error('Wrong A08 build bundle');
  if(!/^[0-9a-f]{64}$/.test(manifest.a08_source_sha256||''))throw Error('Missing model digest');
  if(process.env.EXPECTED_A08&&manifest.a08!==process.env.EXPECTED_A08)throw Error('Wrong A08 revision');
  if(process.env.EXPECTED_A08_SOURCE&&manifest.a08_source_sha256!==process.env.EXPECTED_A08_SOURCE)throw Error('Wrong A08 model digest');
  const finish=manifest.a08_finish_source_sha256;
  if(finish!==undefined&&!/^[0-9a-f]{64}$/.test(finish))throw Error('Invalid A08 finish digest');
  if(process.env.EXPECTED_A08_FINISH&&finish!==process.env.EXPECTED_A08_FINISH)throw Error('Wrong A08 finish digest');
  const exhaust=manifest.a08_exhaust_source_sha256;
  if(exhaust!==undefined&&(!/^[0-9a-f]{64}$/.test(exhaust)||finish===undefined))throw Error('Invalid A08 exhaust dependency digest');
  if(process.env.EXPECTED_A08_EXHAUST!==undefined&&(exhaust||'')!==process.env.EXPECTED_A08_EXHAUST)throw Error('Wrong A08 exhaust dependency digest');
  const neutralSource=manifest.a08_neutral_source_sha256;
  if(neutralSource!==undefined&&(!/^[0-9a-f]{64}$/.test(neutralSource)||!exhaust))throw Error('Invalid A08 neutral dependency digest');
  if(process.env.EXPECTED_A08_NEUTRAL!==undefined&&(neutralSource||'')!==process.env.EXPECTED_A08_NEUTRAL)throw Error('Wrong A08 neutral dependency digest');
  const wingSeated=manifest.a08_wing_seated_source_sha256,wingSource=manifest.a08_wing_source_sha256;
  if((wingSeated===undefined)!==(wingSource===undefined)||[wingSeated,wingSource].some(v=>v!==undefined&&!/^[0-9a-f]{64}$/.test(v)))throw Error('Invalid A08 wing dependency digests');
  for(const [key,value] of [['EXPECTED_A08_WING_SEATED',wingSeated],['EXPECTED_A08_WING',wingSource]])
    if(process.env[key]!==undefined&&(value||'')!==process.env[key])throw Error('Wrong A08 wing dependency '+key);
  const revision=manifest.a08.split(' ')[0].slice(1);
  const manifestUrl=new URL('studio-version.json',base);
  manifestUrl.searchParams.set('rev',manifest.source_commit);
  const res=await fetch(manifestUrl,{headers:{'Cache-Control':'no-cache'}});
  if(!res.ok)throw Error('Manifest HTTP '+res.status);
  const served=await res.json();
  for(const key of ['source_commit','bundle_sha256','a08','a08_source_sha256','a08_finish_source_sha256','a08_exhaust_source_sha256'])
    if(served[key]!==manifest[key])throw Error('Wrong served '+key);
  const optional=manifest.a08_optional_review;
  if(optional!==undefined&&optional!=='structural-v1')throw Error('Unknown optional A08 review');
  if(served.a08_optional_review!==optional)throw Error('Wrong served optional A08 review');
  const cockpit=manifest.a08_cockpit_review;
  if(cockpit!==undefined&&(cockpit!=='conformal-v1'||optional!=='structural-v1'))throw Error('Unknown or unsupported A08 cockpit review');
  if(served.a08_cockpit_review!==cockpit)throw Error('Wrong served A08 cockpit review');
  const exhaustReview=manifest.a08_exhaust_review;
  if(process.env.EXPECTED_A08_EXHAUST_REVIEW!==undefined&&(exhaustReview||'')!==process.env.EXPECTED_A08_EXHAUST_REVIEW)throw Error('Missing or unexpected required A08 exhaust capability');
  if(exhaustReview!==undefined&&(exhaustReview!=='conformal-v1'||cockpit!=='conformal-v1'||!exhaust))throw Error('Unknown or unsupported A08 exhaust review');
  if(served.a08_exhaust_review!==exhaustReview)throw Error('Wrong served exhaust review');
  const macroCap=manifest.a08_engine_macro;
  if(process.env.EXPECTED_A08_ENGINE_MACRO!==undefined&&(macroCap||'')!==process.env.EXPECTED_A08_ENGINE_MACRO)throw Error('Missing or unexpected required A08 engine macro capability');
  if(macroCap!==undefined&&(macroCap!=='rear-pair-v1'||exhaustReview!=='conformal-v1'))throw Error('Unknown A08 macro capability');
  if(served.a08_engine_macro!==macroCap)throw Error('Wrong served A08 macro capability');
  if(served.a08_neutral_source_sha256!==neutralSource)throw Error('Wrong served A08 neutral dependency digest');
  const neutralCap=manifest.a08_neutral_review;
  if(process.env.EXPECTED_A08_NEUTRAL_REVIEW!==undefined&&(neutralCap||'')!==process.env.EXPECTED_A08_NEUTRAL_REVIEW)throw Error('Missing or unexpected required A08 neutral capability');
  if(neutralCap!==undefined&&(neutralCap!=='neutral-v1'||exhaustReview!=='conformal-v1'||!neutralSource))throw Error('Unknown A08 neutral capability');
  if(served.a08_neutral_review!==neutralCap)throw Error('Wrong served A08 neutral capability');
  const wingCap=manifest.a08_wing_review;
  if(process.env.EXPECTED_A08_WING_REVIEW!==undefined&&(wingCap||'')!==process.env.EXPECTED_A08_WING_REVIEW)throw Error('Missing or unexpected required A08 wing capability');
  if(wingCap!==undefined&&(wingCap!=='wing-v1'||neutralCap!=='neutral-v1'||!wingSource||!wingSeated))throw Error('Unknown A08 wing capability');
  for(const key of ['a08_wing_review','a08_wing_source_sha256','a08_wing_seated_source_sha256'])
    if(served[key]!==manifest[key])throw Error('Wrong served '+key);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[],optionalReports=[],cockpitReports=[],exhaustReports=[],neutralReports=[],wingReports=[];
  try{
    const packageUrl=new URL('index.pck',base);
    packageUrl.searchParams.set('rev',manifest.source_commit);
    const packageProof=await verifyPackage(await fetch(packageUrl,{headers:{'Cache-Control':'no-cache'}}),manifest.bundle_sha256);
    fs.writeFileSync(out+'/package-proof.json',JSON.stringify({source_commit:manifest.source_commit,...packageProof},null,2));
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const mobile=alias==='bombardero';
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      await page.addInitScript(observeA08Canvas);
      const activate=locator=>mobile?locator.tap():locator.click();
      const renderReceipts=[];
      const capture=async path=>{
        const runtime=await awaitA08Render(page);
        const shot=await page.screenshot({path});
        renderReceipts.push({path,url:page.url(),runtime});
        return shot;
      };
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      const url=new URL(base);
      url.searchParams.set('unidad',alias);
      if(manifest.a08_release==='1.11.0')url.searchParams.set('arte','base');
      url.searchParams.set('rev',manifest.source_commit);
      const packageClient=await page.context().newCDPSession(page);
      const loaded=await watchA08Packages(packageClient,manifest.source_commit,manifest.bundle_sha256,base);
      const navigation=await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      if(!navigation?.ok())throw Error('A08 initial page HTTP failure');
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const actualPackage=await requireA08Package(loaded,0);
      if(actualPackage.bytes!==packageProof.bytes)throw Error('Browser and direct package length mismatch');
      const info=await page.evaluate(()=>window.__tarvokaA08Entry);
      if(info.revision!==revision||!info.same_selector||info.lod!==13||info.stage!==0||info.factions!==8||info.damage_states!==5||info.visible_meshes<20||info.triangles<500||info.transparent!==0||info.width_ratio>0.84||info.height_ratio>0.80)throw Error(JSON.stringify(info));
      if(optional&&(info.review!==undefined||info.visible_meshes!==83||info.triangles!==3656))throw Error('Standard A08 entry changed: '+JSON.stringify(info));
      for(const a of ['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop'])if(!info.actions.includes(a))throw Error('Missing '+a);
      const menu=page.locator('#tarvoka-a02-compact-nav');
      await activate(menu.locator('summary'));
      // Catalog navigation and the optional standard-finish link may share an href.
      // The real Pages catalog entry is in the build badge, not map navigation.
      const catalogA08=menu.locator('#tarvoka-engineer-build a[href="?unidad=a08"]');
      if(await catalogA08.count()!==1||!(await catalogA08.isVisible()))throw Error('Missing or duplicate shared A08 catalog link');
      const reviewMenu=menu.locator('#tarvoka-a08-review-menu');
      if(await reviewMenu.count()){
        if(!(await reviewMenu.isVisible()))throw Error('Hidden A08 finish navigation');
        const historical=manifest.a08_release==='1.11.0'?'base':'';
        const standardLink=reviewMenu.locator('a[data-a08-mode="'+historical+'"]');
        if(await standardLink.count()!==1||!(await standardLink.isVisible()))throw Error('Missing or duplicate standard finish link');
        const target=new URL(await standardLink.getAttribute('href'),page.url());
        if(target.searchParams.get('unidad')!==alias||(target.searchParams.get('arte')||'')!==historical)throw Error('Historical finish link lost alias or retains an experimental mode');
        if(await standardLink.getAttribute('aria-current')!=='page')throw Error('Wrong initial A08 finish selection');
      }
      if(await reviewMenu.locator('a[data-a08-view="motores"]').count()!==(macroCap?1:0))throw Error('A08 macro link differs from manifest capability');
      if(await reviewMenu.locator('a[data-a08-mode="revision-paneles"]').count()!==(neutralCap?1:0))throw Error('A08 panel link differs from manifest capability');
      if(await reviewMenu.locator('a[data-a08-mode="revision-alas"]').count()!==(wingCap?1:0))throw Error('A08 wing link differs from manifest capability');
      await activate(menu.locator('summary'));
      await page.waitForTimeout(1000);
      const canvas=page.locator('canvas').first();
      if(!(await canvas.isVisible()))throw Error('Missing actual Godot canvas');
      const shot=await capture(out+'/a08-'+alias+'.png');
      const {PNG}=require(process.cwd()+'/node_modules/pngjs');
      const png=PNG.sync.read(shot);
      if(png.width!==width||png.height!==height)throw Error('Wrong screenshot dimensions');
      if(errors.length)throw Error(errors.join('\n'));
      reports.push({alias,width,height,url:page.url(),info,errors,actualPackage,input:mobile?'touch':'mouse',renderReceipts});
      if(optional){
        // Navigate within the same real Studio, not a parallel viewer.
        url.searchParams.set('arte','revision-estructural');
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaA08Entry?.review_active===true,null,{timeout:180000});
        const review=await page.evaluate(()=>window.__tarvokaA08Entry);
        if(review.role!=='bomber'||review.revision!==revision||review.review!=='structural'||!review.review_active||review.review_extra_triangles!==476||!review.same_selector||review.lod!==13||review.stage!==0||review.factions!==8||review.damage_states!==5||review.visible_meshes!==100||review.triangles!==4132||review.transparent!==0||!(review.width_ratio>0&&review.width_ratio<=0.84)||!(review.height_ratio>0&&review.height_ratio<=0.80))throw Error('Wrong optional A08 runtime '+JSON.stringify(review));
        if(JSON.stringify(review.actions)!==JSON.stringify(info.actions))throw Error('Optional mode changed native controls');
        await page.waitForTimeout(1000);
        if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing optional native canvas');
        const reviewShot=await capture(out+'/a08-review-'+alias+'.png');
        const reviewPng=PNG.sync.read(reviewShot);
        if(reviewPng.width!==width||reviewPng.height!==height)throw Error('Wrong optional screenshot dimensions');
        let changed=0;
        for(let i=0;i<png.data.length;i+=4){
          if(reviewPng.data[i+3]!==255||png.data[i+3]!==255)throw Error('Nonopaque browser framebuffer');
          if(Math.max(...[0,1,2].map(c=>Math.abs(reviewPng.data[i+c]-png.data[i+c])))>18)changed++;
        }
        if(changed<100)throw Error('Optional review not visibly different');
        optionalReports.push({alias,width,height,url:page.url(),info:review,changed,errors:[...errors]});
        if(cockpit){
          url.searchParams.set('arte','revision-cabina');
          await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
          await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='cockpit'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
          const third=await page.evaluate(()=>window.__tarvokaA08Entry);
          if(third.role!=='bomber'||third.revision!==revision||third.review!=='cockpit'||!third.review_active||third.review_extra_triangles!==916||!third.same_selector||third.lod!==13||third.stage!==0||third.factions!==8||third.damage_states!==5||third.visible_meshes!==106||third.triangles!==4572||third.transparent!==0||!(third.width_ratio>0&&third.width_ratio<=0.84)||!(third.height_ratio>0&&third.height_ratio<=0.80))throw Error('Wrong cockpit A08 runtime '+JSON.stringify(third));
          if(JSON.stringify(third.actions)!==JSON.stringify(info.actions))throw Error('Cockpit mode changed native controls');
          await page.waitForTimeout(1000);
          if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing cockpit native canvas');
          const cockpitShot=await capture(out+'/a08-cockpit-'+alias+'.png');
          const cockpitPng=PNG.sync.read(cockpitShot);
          if(cockpitPng.width!==width||cockpitPng.height!==height)throw Error('Wrong cockpit screenshot dimensions');
          let difference=0;
          for(let i=0;i<reviewPng.data.length;i+=4){
            if(cockpitPng.data[i+3]!==255)throw Error('Nonopaque cockpit framebuffer');
            if(Math.max(...[0,1,2].map(c=>Math.abs(cockpitPng.data[i+c]-reviewPng.data[i+c])))>18)difference++;
          }
          if(difference<100)throw Error('Cockpit mode not visibly different from structural review');
          cockpitReports.push({alias,width,height,url:page.url(),info:third,changed:difference,errors:[...errors]});
          if(exhaustReview){
            url.searchParams.set('arte','revision-motores');
            await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
            await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
            const fourth=await page.evaluate(()=>window.__tarvokaA08Entry);
            if(fourth.role!=='bomber'||fourth.revision!==revision||fourth.review!=='exhaust'||!fourth.review_active||fourth.review_extra_triangles!==1164||!fourth.same_selector||fourth.lod!==13||fourth.stage!==0||fourth.factions!==8||fourth.damage_states!==5||fourth.visible_meshes!==110||fourth.triangles!==4820||fourth.transparent!==0||!(fourth.width_ratio>0&&fourth.width_ratio<=0.84)||!(fourth.height_ratio>0&&fourth.height_ratio<=0.80))throw Error('Wrong exhaust A08 runtime '+JSON.stringify(fourth));
            if(JSON.stringify(fourth.actions)!==JSON.stringify(info.actions))throw Error('Exhaust mode changed native controls');
            await page.waitForTimeout(1000);
            if(!(await page.locator('canvas').first().isVisible()))throw Error('Missing exhaust native canvas');
            const fourthShot=await capture(out+'/a08-exhaust-'+alias+'.png');
            const fourthPng=PNG.sync.read(fourthShot);
            if(fourthPng.width!==width||fourthPng.height!==height)throw Error('Wrong exhaust screenshot dimensions');
            for(let i=0;i<fourthPng.data.length;i+=4)if(fourthPng.data[i+3]!==255)throw Error('Nonopaque exhaust framebuffer');
            exhaustReports.push({alias,width,height,url:page.url(),info:fourth,errors:[...errors]});
            if(macroCap){
              await activate(menu.locator('summary'));
              const macroLink=reviewMenu.locator('a[data-a08-view="motores"]');
              const macroTarget=new URL(await macroLink.getAttribute('href'),page.url());
              if(macroTarget.searchParams.get('unidad')!==alias||macroTarget.searchParams.get('arte')!=='revision-motores'||macroTarget.searchParams.get('vista')!=='motores')throw Error('Wrong macro menu destination');
              await Promise.all([page.waitForURL(u=>u.searchParams.get('vista')==='motores'),activate(macroLink)]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.focus==='engines',null,{timeout:180000});
              const macro=await page.evaluate(()=>window.__tarvokaA08Entry);
              for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
                if(macro[field]!==fourth[field])throw Error('Macro altered exhaust geometry/state: '+field);
              if(!Number.isFinite(macro.center_x_ratio)||!Number.isFinite(macro.center_y_ratio)||Math.abs(macro.center_x_ratio)>=.01||Math.abs(macro.center_y_ratio)>=.01||!(macro.width_ratio>0&&macro.width_ratio<=.84)||!(macro.height_ratio>0&&macro.height_ratio<=.80))throw Error('Macro framing incorrect');
              await page.waitForTimeout(700);
              const macroPng=PNG.sync.read(await capture(out+'/a08-macro-'+alias+'.png'));
              if(macroPng.width!==width||macroPng.height!==height)throw Error('Wrong macro screenshot dimensions');
              let macroChanged=0;
              for(let i=0;i<macroPng.data.length;i+=4){
                if(macroPng.data[i+3]!==255)throw Error('Nonopaque macro framebuffer');
                if(Math.max(...[0,1,2].map(k=>Math.abs(macroPng.data[i+k]-fourthPng.data[i+k])))>18)macroChanged++;
              }
              if(macroChanged<500)throw Error('Macro view not visibly different');
              await activate(menu.locator('summary'));
              const active=reviewMenu.locator('[aria-current="page"]');
              if(await active.count()!==1||await active.getAttribute('data-a08-view')!=='motores')throw Error('Wrong active macro menu link');
              await Promise.all([page.waitForURL(u=>!u.searchParams.has('vista')&&u.searchParams.get('arte')==='revision-motores'),activate(reviewMenu.locator('a[data-a08-mode="revision-motores"]'))]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const general=await page.evaluate(()=>window.__tarvokaA08Entry);
              if(general.focus!==undefined||general.triangles!==fourth.triangles||Math.abs(general.width_ratio-fourth.width_ratio)>.001||Math.abs(general.height_ratio-fourth.height_ratio)>.001)throw Error('Macro menu failed general-view restoration');
              fs.writeFileSync(out+'/macro-'+alias+'.json',JSON.stringify({alias,macro,general,macroChanged},null,2));
            }
            if(neutralCap){
              await activate(menu.locator('summary'));
              const neutralLink=reviewMenu.locator('a[data-a08-mode="revision-paneles"]');
              const target=new URL(await neutralLink.getAttribute('href'),page.url());
              if(target.searchParams.get('unidad')!==alias||target.searchParams.get('arte')!=='revision-paneles'||target.searchParams.has('vista'))throw Error('Invalid neutral menu destination');
              await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-paneles'),activate(neutralLink)]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='neutral'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const neutral=await page.evaluate(()=>window.__tarvokaA08Entry);
              for(const key of ['role','revision','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
                if(neutral[key]!==fourth[key])throw Error('Neutral material mode changed geometry/state: '+key);
              if(neutral.focus!==undefined||JSON.stringify(neutral.actions)!==JSON.stringify(fourth.actions)||!(neutral.width_ratio>0&&neutral.width_ratio<=.84)||!(neutral.height_ratio>0&&neutral.height_ratio<=.80))throw Error('Wrong neutral native state or frame');
              await page.waitForTimeout(1000);
              const neutralPng=PNG.sync.read(await capture(out+'/a08-neutral-'+alias+'.png'));
              if(neutralPng.width!==width||neutralPng.height!==height)throw Error('Wrong neutral screenshot dimensions');
              let changed=0;
              for(let i=0;i<neutralPng.data.length;i+=4){
                if(neutralPng.data[i+3]!==255)throw Error('Nonopaque neutral framebuffer');
                if(Math.max(...[0,1,2].map(k=>Math.abs(neutralPng.data[i+k]-fourthPng.data[i+k])))>6)changed++;
              }
              if(changed<100)throw Error('Neutral material mode not visibly different');
              await activate(menu.locator('summary'));
              const active=reviewMenu.locator('[aria-current="page"]');
              if(await active.count()!==1||await active.getAttribute('data-a08-mode')!=='revision-paneles')throw Error('Wrong active neutral mode');
              if(wingCap){
                const wingLink=reviewMenu.locator('a[data-a08-mode="revision-alas"]');
                const wingTarget=new URL(await wingLink.getAttribute('href'),page.url());
                if(wingTarget.searchParams.get('unidad')!==alias||wingTarget.searchParams.get('arte')!=='revision-alas'||wingTarget.searchParams.has('vista'))throw Error('Invalid wing menu destination');
                await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-alas'),activate(wingLink)]);
                await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='wing'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
                const wing=await page.evaluate(()=>window.__tarvokaA08Entry);
                verifyWingFittings(wing);
                for(const key of ['role','revision','same_selector','lod','stage','factions','damage_states','transparent'])
                  if(wing[key]!==neutral[key])throw Error('Wing mode changed native state: '+key);
                if(wing.triangles!==4988||wing.visible_meshes!==116||wing.triangles!==neutral.triangles+168||wing.visible_meshes!==neutral.visible_meshes+6||wing.review_extra_triangles!==1332)throw Error('Unexpected wing geometry budget');
                if(wing.focus!==undefined||JSON.stringify(wing.actions)!==JSON.stringify(neutral.actions)||!(wing.width_ratio>0&&wing.width_ratio<=.84)||!(wing.height_ratio>0&&wing.height_ratio<=.80))throw Error('Wrong wing state or frame');
                await page.waitForTimeout(1000);
                const wingPng=PNG.sync.read(await capture(out+'/a08-wing-'+alias+'.png'));
                if(wingPng.width!==width||wingPng.height!==height)throw Error('Wrong wing screenshot dimensions');
                let wingChanged=0;
                for(let i=0;i<wingPng.data.length;i+=4){
                  if(wingPng.data[i+3]!==255)throw Error('Nonopaque wing framebuffer');
                  if(Math.max(...[0,1,2].map(k=>Math.abs(wingPng.data[i+k]-neutralPng.data[i+k])))>6)wingChanged++;
                }
                if(wingChanged<20)throw Error('Wing finish not visibly different');
                const canvasBounds=await page.locator('#canvas').boundingBox();
                const wingRaster=compareA08WingRaster(neutralPng,wingPng,neutral,wing,canvasBounds);
                const nativeControls=await auditA08NativeControls(page,mobile);
                await activate(menu.locator('summary'));
                if(await active.count()!==1||await active.getAttribute('data-a08-mode')!=='revision-alas')throw Error('Wrong active wing mode');
                await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-paneles'),activate(reviewMenu.locator('a[data-a08-mode="revision-paneles"]'))]);
                await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='neutral'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
                const restoredNeutral=await page.evaluate(()=>window.__tarvokaA08Entry);
                if(restoredNeutral.wing_fittings!==undefined||neutral.wing_fittings!==undefined)throw Error('Wing hardware leaked into previous mode');
                for(const key of ['review','review_active','review_extra_triangles','triangles','visible_meshes','lod','stage'])
                  if(restoredNeutral[key]!==neutral[key])throw Error('Wing mode failed neutral restoration: '+key);
                if(Math.abs(restoredNeutral.width_ratio-neutral.width_ratio)>.001||Math.abs(restoredNeutral.height_ratio-neutral.height_ratio)>.001)throw Error('Wing mode failed frame restoration');
                wingReports.push({alias,width,height,wing,wingChanged,wingRaster,nativeControls,restoredNeutral,errors:[...errors]});
                await activate(menu.locator('summary'));
              }
              await Promise.all([page.waitForURL(u=>u.searchParams.get('arte')==='revision-motores'),activate(reviewMenu.locator('a[data-a08-mode="revision-motores"]'))]);
              await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='exhaust'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
              const restored=await page.evaluate(()=>window.__tarvokaA08Entry);
              if(restored.focus!==undefined||restored.triangles!==fourth.triangles||restored.visible_meshes!==fourth.visible_meshes||Math.abs(restored.width_ratio-fourth.width_ratio)>.001||Math.abs(restored.height_ratio-fourth.height_ratio)>.001)throw Error('Neutral mode failed to restore prior finish');
              neutralReports.push({alias,width,height,info:neutral,changed,errors:[...errors]});
            }
            url.searchParams.set('arte','revision-cabina');
            await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
            await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='cockpit'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
            const priorCockpit=await page.evaluate(()=>window.__tarvokaA08Entry);
            for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
              if(priorCockpit[field]!==third[field])throw Error('Cockpit mode failed restoration: '+field);
          }
          // Explicitly return to the previous optional mode before standard.
          url.searchParams.set('arte','revision-estructural');
          await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
          await page.waitForFunction(()=>window.__tarvokaA08Entry?.review==='structural'&&window.__tarvokaA08Entry.review_active===true,null,{timeout:180000});
          const prior=await page.evaluate(()=>window.__tarvokaA08Entry);
          for(const field of ['role','revision','review','review_active','review_extra_triangles','same_selector','lod','stage','factions','damage_states','visible_meshes','triangles','transparent'])
            if(prior[field]!==review[field])throw Error('Structural mode failed restoration: '+field);
        }
        if(manifest.a08_release==='1.11.0')url.searchParams.set('arte','base');else url.searchParams.delete('arte');
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
        const restored=await page.evaluate(()=>window.__tarvokaA08Entry);
        if(restored.review!==undefined||restored.visible_meshes!==83||restored.triangles!==3656||restored.stage!==0||restored.lod!==13||restored.revision!==revision)throw Error('Standard entry failed restoration');
        if(errors.length)throw Error(errors.join('\n'));
      }
      if(renderReceipts.length!==(1+(optional?1:0)+(cockpit?1:0)+(exhaustReview?1:0)+(macroCap?1:0)+(neutralCap?1:0)+(wingCap?1:0)))throw Error('Missing A08 frame runtime receipts');
      fs.writeFileSync(out+'/runtime-'+alias+'.json',JSON.stringify({actualPackage,input:mobile?'touch':'mouse',renderReceipts},null,2));
      // Each reload of the real Studio must load the same exact package.
      const transfers=await Promise.all(loaded);
      if(transfers.some(x=>!x.value||x.value.sha256!==manifest.bundle_sha256||x.value.bytes!==packageProof.bytes))throw Error('Later native package transfer differed or failed');
      fs.writeFileSync(out+'/package-transfers-'+alias+'.json',JSON.stringify(transfers,null,2));
      await packageClient.detach();
      await page.close();
    }
    if(optional){
      fs.writeFileSync(out+'/optional-review.json',JSON.stringify({manifest,served,base,reports:optionalReports},null,2));
      console.log('PASS A08 OPTIONAL REAL WEBGL',optional);
    }
    if(cockpit){
      fs.writeFileSync(out+'/cockpit-review.json',JSON.stringify({manifest,served,base,reports:cockpitReports},null,2));
      console.log('PASS A08 COCKPIT REAL WEBGL',cockpit);
    }
    if(exhaustReview){
      fs.writeFileSync(out+'/exhaust-review.json',JSON.stringify({manifest,served,base,reports:exhaustReports},null,2));
      console.log('PASS A08 EXHAUST REAL WEBGL',exhaustReview);
    }
    if(neutralCap){
      fs.writeFileSync(out+'/neutral-review.json',JSON.stringify({manifest,served,base,reports:neutralReports},null,2));
      console.log('PASS A08 NEUTRAL REAL WEBGL',neutralCap);
    }
    if(wingCap){
      if(wingReports.length!==2)throw Error('Missing wing browser layouts');
      fs.writeFileSync(out+'/wing-review.json',JSON.stringify({manifest,served,base,reports:wingReports},null,2));
      console.log('PASS A08 WING REAL WEBGL',wingCap);
    }
    fs.writeFileSync(out+'/report.json',JSON.stringify({manifest,served,base,reports},null,2));
    console.log('PASS A08 REAL UNIFIED WEBGL',revision);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
}
