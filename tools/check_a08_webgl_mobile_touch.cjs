// Black-box mobile landscape touch QA on the exact archived native Godot export.
// Observe trusted DOM touch events and rendered pixels only; never invoke the game API.
const fs=require('node:fs'),crypto=require('node:crypto');
const need=(ok,msg)=>{if(!ok)throw Error(msg)};
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const out='build/qa/a08-webgl-touch';
const modelArea={x:8,y:42,w:514,h:340};
function delta(a,b,area=modelArea){
  need(a.width===844&&a.height===390&&b.width===844&&b.height===390,'Wrong mobile viewport');
  let n=0;
  for(let y=area.y;y<area.y+area.h;y++)for(let x=area.x;x<area.x+area.w;x++){
    const i=(y*a.width+x)*4;
    if(Math.max(...[0,1,2].map(k=>Math.abs(a.data[i+k]-b.data[i+k])))>18)n++;
  }
  return n;
}
function thumb(png){
  const ys=[];
  for(let y=0;y<390;y++){
    const i=(y*844+840)*4;
    if(png.data[i]>=95&&png.data[i]<=160&&Math.abs(png.data[i]-png.data[i+1])<8&&Math.abs(png.data[i]-png.data[i+2])<8)ys.push(y);
  }
  need(ys.length>40,'Missing native scrollbar thumb');
  return {top:ys[0],bottom:ys.at(-1),count:ys.length};
}
const PUBLIC_BASE='https://edwinrodri12.github.io/Tarvoka/';
const REVIEW_MODES={
  '':{key:'',extra:0,topology:[83,3656],capabilities:{}},
  structural:{key:'revision-estructural',extra:476,topology:[100,4132],capabilities:{a08_optional_review:'structural-v1'}},
  cockpit:{key:'revision-cabina',extra:916,topology:[106,4572],capabilities:{a08_optional_review:'structural-v1',a08_cockpit_review:'conformal-v1'}},
  exhaust:{key:'revision-motores',extra:1164,topology:[110,4820],capabilities:{a08_optional_review:'structural-v1',a08_cockpit_review:'conformal-v1',a08_exhaust_review:'conformal-v1'}},
  neutral:{key:'revision-paneles',extra:1164,topology:[110,4820],capabilities:{a08_optional_review:'structural-v1',a08_cockpit_review:'conformal-v1',a08_exhaust_review:'conformal-v1',a08_neutral_review:'neutral-v1'}},
  wing:{key:'revision-alas',extra:1332,topology:[116,4988],capabilities:{a08_optional_review:'structural-v1',a08_cockpit_review:'conformal-v1',a08_exhaust_review:'conformal-v1',a08_neutral_review:'neutral-v1',a08_wing_review:'wing-v1'}}
};
function reviewSpec(mode){need(Object.hasOwn(REVIEW_MODES,mode),'Invalid independent review mode');return REVIEW_MODES[mode];}
function reviewKey(mode){return reviewSpec(mode).key;}
function checkCapabilities(manifest,mode){
  for(const [k,v] of Object.entries(reviewSpec(mode).capabilities))need(manifest[k]===v,'Missing review capability '+k);
}
function checkReview(v,mode,lod,stage,manifest){
  const spec=reviewSpec(mode);
  checkCapabilities(manifest,mode);
  if(mode){
    need(v.review===mode&&v.review_active===(lod===13)&&v.review_extra_triangles===(lod===13?spec.extra:0),'Wrong optional review state');
  }else need(!Object.keys(v).some(k=>k.startsWith('review')),'Unexpected optional review state');
  if(manifest.a08_optional_review==='structural-v1'&&stage===0){
    const expected=lod===6?[37,1412]:lod===8?[46,2016]:spec.topology;
    need(v.visible_meshes===expected[0]&&v.triangles===expected[1],'Wrong exact review topology');
  }
}
function publicUrls(base,source,bundle,mode=''){
  need(base===PUBLIC_BASE,'Unexpected public Studio origin');
  need(/^[0-9a-f]{40}$/.test(source||'')&&/^[0-9a-f]{64}$/.test(bundle||''),'Missing independent public package identity');
  const pack=new URL('index.pck',base);pack.searchParams.set('rev',source);
  const page=new URL(base);page.searchParams.set('unidad','bombardero');page.searchParams.set('rev',source);
  const key=reviewKey(mode);if(key)page.searchParams.set('arte',key);
  return {pack:pack.href,page:page.href};
}
async function publicPackDigest(url,expected,fetcher=fetch){
  const response=await fetcher(url,{redirect:'error',headers:{'Cache-Control':'no-cache'},signal:AbortSignal.timeout(90000)});
  need(response.status===200&&response.url===url&&response.body,'Unexpected public PCK response');
  const hash=crypto.createHash('sha256');let size=0;
  for await(const chunk of response.body){size+=chunk.length;need(size<=128*1024*1024,'Oversized public PCK');hash.update(chunk)}
  need(size>0,'Empty public PCK');
  const actual=hash.digest('hex');
  need(actual===expected,'Public PCK differs from tested package');
  return actual;
}
function loadedPckUrl(url,source,base=PUBLIC_BASE){
  return url===base+'index.pck'||url===base+'index.pck?rev='+source;
}
async function browserPckProof(response,source,bundle,base=PUBLIC_BASE){
  const url=response.url();
  need(loadedPckUrl(url,source,base)&&response.status()===200&&!response.fromServiceWorker(),'Unexpected browser PCK response');
  const body=await response.body();
  need(body.length>0&&body.length<=128*1024*1024,'Invalid browser PCK size');
  const actual=sha(body);
  need(actual===bundle,'Browser-loaded PCK differs from tested package');
  return {url,sha256:actual,bytes:body.length};
}
// A separate CDP Network agent owns the large-response buffer. Playwright's
// default response cache can evict a 35+ MB PCK before response.body().
async function watchBrowserPck(client,source,bundle,base=PUBLIC_BASE){
  const expected=new URL('index.pck',base);
  const loaded=[],pending=new Map();
  await client.send('Network.enable',{maxTotalBufferSize:256*1024*1024,maxResourceBufferSize:128*1024*1024});
  await client.send('Network.setCacheDisabled',{cacheDisabled:true});
  await client.send('Network.setBypassServiceWorker',{bypass:true});
  client.on('Network.responseReceived',event=>{
    const response=event.response,u=new URL(response.url);
    if(u.origin!==expected.origin||u.pathname!==expected.pathname)return;
    let complete;
    const receipt=new Promise(resolve=>{complete=resolve});
    loaded.push(receipt);
    pending.set(event.requestId,{response,complete});
  });
  client.on('Network.loadingFailed',event=>{
    const entry=pending.get(event.requestId);
    if(entry){pending.delete(event.requestId);entry.complete({error:event.errorText||'PCK network failure'});}
  });
  client.on('Network.loadingFinished',event=>{
    const entry=pending.get(event.requestId);
    if(!entry)return;
    pending.delete(event.requestId);
    const r=entry.response;
    (async()=>{
      need(!r.fromDiskCache&&!r.fromPrefetchCache,'Browser PCK unexpectedly cached');
      return browserPckProof({
        url:()=>r.url,status:()=>r.status,fromServiceWorker:()=>Boolean(r.fromServiceWorker),
        body:async()=>{
          const content=await client.send('Network.getResponseBody',{requestId:event.requestId});
          need(content.base64Encoded===true,'Expected binary PCK response');
          return Buffer.from(content.body,'base64');
        }
      },source,bundle,base);
    })().then(value=>entry.complete({value}),error=>entry.complete({error:String(error)}));
  });
  return loaded;
}
async function selfTest(){
  const assert=require('node:assert/strict'),source='a'.repeat(40),data=Buffer.from('fixture'),expected=sha(data);
  const urls=publicUrls(PUBLIC_BASE,source,expected);
  assert.equal(urls.pack,PUBLIC_BASE+'index.pck?rev='+source);
  assert.equal(urls.page,PUBLIC_BASE+'?unidad=bombardero&rev='+source);
  for(const base of ['http://edwinrodri12.github.io/Tarvoka/','https://example.org/','https://edwinrodri12.github.io/Tarvoka/?x=1'])
    assert.throws(()=>publicUrls(base,source,expected),/origin/);
  assert.throws(()=>publicUrls(PUBLIC_BASE,source,''),/identity/);
  const response=(bytes=data,overrides={})=>({status:200,url:urls.pack,body:[bytes],...overrides});
  assert.equal(await publicPackDigest(urls.pack,expected,async()=>response()),expected);
  await assert.rejects(publicPackDigest(urls.pack,expected,async()=>response(Buffer.from('mutated'))),/differs/);
  await assert.rejects(publicPackDigest(urls.pack,expected,async()=>response(data,{url:PUBLIC_BASE})),/response/);
  await assert.rejects(publicPackDigest(urls.pack,expected,async()=>response(data,{status:206})),/response/);
  await assert.rejects(publicPackDigest(urls.pack,expected,async()=>response(Buffer.alloc(0))),/Empty/);
  const loaded=(bytes=data,overrides={})=>({url:()=>PUBLIC_BASE+'index.pck',status:()=>200,fromServiceWorker:()=>false,body:async()=>bytes,...overrides});
  assert.deepEqual(await browserPckProof(loaded(),source,expected),{url:PUBLIC_BASE+'index.pck',sha256:expected,bytes:data.length});
  assert.equal((await browserPckProof(loaded(data,{url:()=>urls.pack}),source,expected)).sha256,expected);
  await assert.rejects(browserPckProof(loaded(Buffer.from('mutated')),source,expected),/differs/);
  for(const overrides of [{url:()=>PUBLIC_BASE+'index.pck?rev='+'b'.repeat(40)},{url:()=> 'https://example.org/index.pck'},{status:()=>206},{fromServiceWorker:()=>true}])
    await assert.rejects(browserPckProof(loaded(data,overrides),source,expected),/response/);
  await assert.rejects(browserPckProof(loaded(Buffer.alloc(0)),source,expected),/size/);
  const {EventEmitter}=require('node:events');
  class FakeNetwork extends EventEmitter{
    async send(method,params){
      if(method==='Network.getResponseBody'){
        assert.equal(params.requestId,'pck');
        return {base64Encoded:true,body:data.toString('base64')};
      }
      if(method==='Network.enable')assert.ok(params.maxResourceBufferSize>=128*1024*1024);
      return {};
    }
  }
  const agent=new FakeNetwork(),receipts=await watchBrowserPck(agent,source,expected);
  agent.emit('Network.responseReceived',{requestId:'other',response:{url:PUBLIC_BASE+'index.js'}});
  agent.emit('Network.responseReceived',{requestId:'pck',response:{url:urls.pack,status:200}});
  agent.emit('Network.loadingFinished',{requestId:'pck'});
  assert.equal(receipts.length,1);
  assert.deepEqual(await receipts[0],{value:{url:urls.pack,sha256:expected,bytes:data.length}});
  agent.emit('Network.responseReceived',{requestId:'failed',response:{url:urls.pack,status:200}});
  agent.emit('Network.loadingFailed',{requestId:'failed',errorText:'fixture failure'});
  assert.deepEqual(await receipts[1],{error:'fixture failure'});
  agent.emit('Network.responseReceived',{requestId:'cached',response:{url:urls.pack,status:200,fromDiskCache:true}});
  agent.emit('Network.loadingFinished',{requestId:'cached'});
  assert.match((await receipts[2]).error,/cached/);
  const manifest={a08_optional_review:'structural-v1'};
  const row={review:'structural',review_active:true,review_extra_triangles:476,visible_meshes:100,triangles:4132};
  checkReview(row,'structural',13,0,manifest);
  checkReview({...row,review_active:false,review_extra_triangles:0,visible_meshes:46,triangles:2016},'structural',8,0,manifest);
  assert.throws(()=>checkReview(row,'',13,0,manifest),/Unexpected optional/);
  assert.throws(()=>checkReview({...row,review_extra_triangles:0},'structural',13,0,manifest),/review state/);
  assert.throws(()=>checkReview({...row,triangles:4133},'structural',13,0,manifest),/topology/);
  assert.throws(()=>checkReview(row,'structural',13,0,{}),/capability/);
  assert.throws(()=>publicUrls(PUBLIC_BASE,source,expected,'bogus'),/review mode/);
  assert.equal(publicUrls(PUBLIC_BASE,source,expected,'structural').page,urls.page+'&arte=revision-estructural');
  const third={...row,review:'cockpit',review_extra_triangles:916,visible_meshes:106,triangles:4572};
  const three={...manifest,a08_cockpit_review:'conformal-v1'};
  checkReview(third,'cockpit',13,0,three);
  checkReview({...third,review_active:false,review_extra_triangles:0,visible_meshes:37,triangles:1412},'cockpit',6,0,three);
  assert.throws(()=>checkReview(third,'cockpit',13,0,manifest),/capability/);
  assert.throws(()=>checkReview(third,'structural',13,0,three),/review state/);
  assert.throws(()=>checkReview({...third,triangles:4132},'cockpit',13,0,three),/topology/);
  assert.equal(publicUrls(PUBLIC_BASE,source,expected,'cockpit').page,urls.page+'&arte=revision-cabina');
  for(const mode of ['exhaust','neutral','wing']){
    const spec=reviewSpec(mode),manifest={...spec.capabilities};
    const receipt={review:mode,review_active:true,review_extra_triangles:spec.extra,visible_meshes:spec.topology[0],triangles:spec.topology[1]};
    checkReview(receipt,mode,13,0,manifest);
    checkReview({...receipt,review_active:false,review_extra_triangles:0,visible_meshes:46,triangles:2016},mode,8,0,manifest);
    assert.throws(()=>checkReview({...receipt,triangles:1},mode,13,0,manifest),/topology/);
    const bad={...manifest};delete bad[Object.keys(spec.capabilities).at(-1)];
    assert.throws(()=>checkReview(receipt,mode,13,0,bad),/capability/);
    assert.equal(new URL(publicUrls(PUBLIC_BASE,source,expected,mode).page).searchParams.get('arte'),spec.key);
  }
  const local='http://127.0.0.1:8129/';
  assert.equal((await browserPckProof(loaded(data,{url:()=>local+'index.pck'}),source,expected,local)).sha256,expected);
  await assert.rejects(browserPckProof(loaded(),source,expected,local),/response/);
  console.log('PASS A08 public and archived six-mode touch package contract');
}
if(process.argv.includes('--self-test')){
  selfTest().catch(e=>{console.error(e);process.exitCode=1});
}else{
(async()=>{
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  fs.mkdirSync(out,{recursive:true});
  const base=process.env.A08_POINTER_BASE||'http://127.0.0.1:8129/';
  const source=process.env.A08_POINTER_SOURCE,model=process.env.A08_POINTER_MODEL,revision=process.env.A08_POINTER_REVISION;
  need(/^[0-9a-f]{40}$/.test(source||'')&&/^[0-9a-f]{64}$/.test(model||'')&&/^[0-9.]+$/.test(revision||''),'Missing source identity');
  const finish=process.env.A08_POINTER_FINISH||'';
  const parts=revision.split('.').map(Number);
  need(/^[0-9]+(?:\.[0-9]+)+$/.test(revision)&&parts.every(Number.isSafeInteger),'Invalid revision');
  const modern=parts[0]>1||(parts[0]===1&&(parts[1]>10||(parts[1]===10&&(parts[2]||0)>=3)));
  need(modern ? /^[0-9a-f]{64}$/.test(finish) : finish==='','Missing or unexpected finish identity');
  const publicMode=process.env.A08_POINTER_PUBLIC==='true';
  need(publicMode||base==='http://127.0.0.1:8129/','Non-public proof must use archived local Studio');
  const expectedBundle=process.env.A08_POINTER_BUNDLE;
  const mode=process.env.A08_POINTER_REVIEW||'';
  const key=reviewKey(mode);
  need(!mode||process.env.A08_EXTENDED_TOUCH==='true','Optional review requires extended touch');
  const urls=publicMode?publicUrls(base,source,expectedBundle,mode):null;
  const manifestUrl=new URL('studio-version.json',base);
  if(publicMode)manifestUrl.searchParams.set('rev',source);
  const res=await fetch(manifestUrl,{redirect:'error',headers:{'Cache-Control':'no-cache'}});
  need(res.ok,'Missing manifest');
  const manifest=await res.json();
  need(manifest.source_commit===source&&manifest.a08_source_sha256===model&&manifest.a08==='V'+revision+' EN REVISION','Wrong archived build');
  need(modern ? manifest.a08_finish_source_sha256===finish : !Object.hasOwn(manifest,'a08_finish_source_sha256'),'Wrong inspection finish identity');
  checkCapabilities(manifest,mode);
  const archiveProofRequired=process.env.A08_ARCHIVE_LOADED==='true';
  if(archiveProofRequired)need(!publicMode&&/^[0-9a-f]{64}$/.test(expectedBundle||'')&&manifest.bundle_sha256===expectedBundle,'Wrong archived package identity');
  let publicProof,archiveLoaded;
  if(publicMode){
    need(manifest.bundle_sha256===expectedBundle,'Public manifest differs from tested package');
    publicProof={page:urls.page,pck_url:urls.pack,before:await publicPackDigest(urls.pack,expectedBundle)};
  }
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const frames={},hashes={},errors=[],timings={},lodReceipts={},lodDeltas={};
  const extended=process.env.A08_EXTENDED_TOUCH==='true';
  let page;
  try{
    // Touch enabled with the exact landscape CSS viewport previously verified.
    // No mobile viewport rescaling, mouse fallback, or game event injection.
    page=await browser.newPage({viewport:{width:844,height:390},deviceScaleFactor:1,hasTouch:true});
    await page.addInitScript(()=>{
      window.__a08TouchObserved=[];
      for(const type of ['touchstart','touchmove','touchend','touchcancel']){
        document.addEventListener(type,e=>{
          const t=e.changedTouches[0];
          if(t)window.__a08TouchObserved.push({type, trusted:e.isTrusted,x:t.clientX,y:t.clientY,target:e.target.tagName});
        },{capture:true,passive:true});
      }
    });
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text())});
    const network=(publicMode||archiveProofRequired)?await page.context().newCDPSession(page):null;
    const loaded=network?await watchBrowserPck(network,source,expectedBundle,base):[];
    const url=new URL(base);url.searchParams.set('unidad','bombardero');url.searchParams.set('rev',source);
    if(key)url.searchParams.set('arte',key);
    await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:90000});
    await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
    if(network){
      need(loaded.length===1,'Expected exactly one actual browser PCK response, got '+loaded.length);
      const observed=await loaded[0];
      need(!observed.error,observed.error);
      if(publicMode)publicProof.loaded=observed.value;
      else archiveLoaded=observed.value;
    }
    const receipt=await page.evaluate(()=>window.__tarvokaA08Entry);
    need(receipt.revision===revision&&receipt.lod===13&&receipt.stage===0&&receipt.same_selector&&receipt.transparent===0&&receipt.actions.includes('a08_move'),'Invalid native entry');
    checkReview(receipt,mode,13,0,manifest);
    const canvas=page.locator('canvas').first();
    const rect=await canvas.boundingBox();
    need(rect&&rect.x===0&&rect.y===0&&rect.width===844&&rect.height===390,'Review mobile layout before changing coordinates');
    async function capture(name){
      const b=await page.screenshot({path:out+'/'+name+'.png'});
      frames[name]=PNG.sync.read(b);hashes[name]=sha(b);
    }
    await page.waitForTimeout(1000);await capture('initial');await capture('initial-repeat');
    const initialNoise=delta(frames.initial,frames['initial-repeat']);
    need(initialNoise<=100,'Unstable initial model');
    const first=thumb(frames.initial);
    need(first.top<=5,'Expected initial scroll position');
    // Actual visible "Vuelo y alabeo" native button in archived 844×390 capture.
    const start=Date.now();
    await page.touchscreen.tap(680,362);
    for(let i=0;i<3;i++){
      await capture('flight-'+i);timings['flight-'+i]=Date.now()-start;
      if(i!==2)await page.waitForTimeout(80);
    }
    await page.waitForTimeout(1400);await capture('flight-restored');
    const motion=[0,1,2].map(i=>delta(frames.initial,frames['flight-'+i]));
    const restoration=delta(frames.initial,frames['flight-restored']);
    need(Math.max(...motion)>500,'Touch did not cause visible flight animation: '+motion);
    need(restoration<=100,'Flight did not restore idle pose: '+restoration);
    // Native touch drag on the sidebar scrollbar (not a mouse wheel).
    const client=await page.context().newCDPSession(page);
    const touch=(type,x,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
    const y0=Math.floor((first.top+first.bottom)/2);
    await touch('touchStart',840,y0);
    for(let i=1;i<=16;i++){await touch('touchMove',840,y0+i*7);await page.waitForTimeout(20)}
    await touch('touchEnd',840,y0+112);
    await page.waitForTimeout(650);await capture('scrolled');
    const moved=thumb(frames.scrolled);
    const sidebarDelta=delta(frames['flight-restored'],frames.scrolled,{x:538,y:4,w:294,h:382});
    need(moved.top>first.top+20&&sidebarDelta>500,'Touch failed to scroll native sidebar: '+JSON.stringify({first,moved,sidebarDelta}));
    need(delta(frames['flight-restored'],frames.scrolled)<=100,'Sidebar touch unexpectedly moved aircraft');
    const report={source,revision,model,...(modern?{finish}:{}),...(mode?{review:mode}:{}),manifest,receipt,hashes,modelArea,initialNoise,motion,restoration,first,moved,sidebarDelta,timings,errors};
    if(extended){
    // These row centers are measured from the actual archived scrolled
    // landscape capture. Each tap must produce a native LOD/stage receipt.
    async function readState(lod,stage){
      await page.waitForFunction(({lod,stage,revision})=>{const v=window.__tarvokaA08Entry;return v?.role==='bomber'&&v.revision===revision&&v.lod===lod&&v.stage===stage&&v.same_selector===true},{lod,stage,revision},{timeout:20000});
      const v=await page.evaluate(()=>window.__tarvokaA08Entry);
      need(v.transparent===0&&v.factions===8&&v.damage_states===5&&v.triangles>0,'Invalid native state');
      checkReview(v,mode,lod,stage,manifest);
      return v;
    }
    async function tap(x,y){need(y>=12&&y<=378,'Target outside mobile safe area '+y);await page.touchscreen.tap(x,y)}
    for(const [lod,y] of [[6,233],[8,280],[13,327]]){
      await tap(680,y);
      lodReceipts['lod'+lod]=await readState(lod,0);
      await page.waitForTimeout(250);await capture('lod'+lod);
    }
    need(lodReceipts.lod6.triangles<lodReceipts.lod8.triangles&&lodReceipts.lod8.triangles<lodReceipts.lod13.triangles&&lodReceipts.lod13.triangles===receipt.triangles,'Wrong LOD geometry ordering');
    for(const [a,b] of [['scrolled','lod6'],['lod6','lod8'],['lod8','lod13']]){
      lodDeltas[a+' -> '+b]=delta(frames[a],frames[b]);
      need(lodDeltas[a+' -> '+b]>100,'Invisible touch LOD change');
    }
    // Further genuine touch drag; calculate button positions from the
    // measured thumb displacement using the verified first scroll geometry.
    const y1=Math.floor((moved.top+moved.bottom)/2);
    await touch('touchStart',840,y1);
    for(let i=1;i<=12;i++){await touch('touchMove',840,y1+i*7);await page.waitForTimeout(20)}
    await touch('touchEnd',840,y1+84);
    await page.waitForTimeout(650);await capture('damage-menu');
    const deeper=thumb(frames['damage-menu']);
    need(deeper.top>moved.top+60,'Damage controls not revealed');
    const shift=Math.round((deeper.top-moved.top)*270/(moved.top-first.top));
    const yLOD8=280-shift,yLOD13=327-shift,yD0=374-shift,yD4=562-shift;
    for(const y of [yLOD8,yLOD13,yD0,yD4])need(y>=12&&y<=378,'Damage row outside viewport: '+JSON.stringify({deeper,shift,y}));
    await tap(680,yD4);lodReceipts.destroyed13=await readState(13,4);await page.waitForTimeout(2300);await capture('damage4');
    await tap(680,yLOD8);lodReceipts.destroyed8=await readState(8,4);await page.waitForTimeout(250);await capture('damage4-lod8');
    await tap(680,yD0);lodReceipts.restored8=await readState(8,0);await page.waitForTimeout(350);await capture('restored-lod8');
    await tap(680,yLOD13);lodReceipts.restored13=await readState(13,0);await page.waitForTimeout(350);await capture('restored-lod13');
    const damageDelta=delta(frames.lod13,frames.damage4),damageRestore=delta(frames.lod13,frames['restored-lod13']);
    need(damageDelta>1000,'Destruction was not visible');
    need(delta(frames.lod8,frames['damage4-lod8'])>1000,'Damage not preserved at LOD8');
    const damageRestore8=delta(frames.lod8,frames['restored-lod8']);
    for(const lod of [8,13]){
      const restored=lodReceipts['restored'+lod],original=lodReceipts['lod'+lod];
      need(restored.triangles===original.triangles&&restored.visible_meshes===original.visible_meshes,'D0 LOD'+lod+' geometry differs');
      for(const key of ['width_ratio','height_ratio']){
        need([original[key],restored[key]].every(v=>Number.isFinite(v)&&v>0&&v<=1)&&Math.abs(restored[key]-original[key])<=0.001,'D0 LOD'+lod+' camera framing differs');
      }
    }
    need(damageRestore8<=100&&damageRestore<=100,'Damage restoration failed LOD8='+damageRestore8+' LOD13='+damageRestore);
    Object.assign(report,{lodReceipts,lodDeltas,deeper,shift,damageDelta,damageRestore,damageRestore8});
    }
    const events=await page.evaluate(()=>window.__a08TouchObserved);
    need(events.filter(e=>e.trusted&&e.type==='touchstart').length>=2&&events.some(e=>e.trusted&&e.type==='touchmove')&&events.filter(e=>e.trusted&&e.type==='touchend').length>=2,'Missing trusted touch event sequence');
    need(errors.length===0,errors.join('\n'));
    report.events=events;
    if(archiveProofRequired){
      need(loaded.length===1&&archiveLoaded?.sha256===expectedBundle,'Missing exact archived loader proof');
      report.archiveLoaded=archiveLoaded;
    }
    if(publicMode){
      need(page.url()===urls.page,'Unexpected final public page URL');
      need(loaded.length===1,'Expected exactly one actual browser PCK response, got '+loaded.length);
      need(publicProof.loaded?.sha256===expectedBundle,'Missing actual loader receipt');
      const final=await fetch(manifestUrl,{redirect:'error',headers:{'Cache-Control':'no-cache'}});
      need(final.status===200,'Missing final public manifest');
      const after=await final.json();
      for(const key of ['source_commit','bundle_sha256','a08','a08_source_sha256','a08_finish_source_sha256','a08_optional_review','a08_cockpit_review','a08_exhaust_review','a08_neutral_review','a08_wing_review','a08_exhaust_source_sha256','a08_neutral_source_sha256','a08_wing_seated_source_sha256','a08_wing_source_sha256'])
        need(after[key]===manifest[key],'Public manifest changed during touch proof: '+key);
      publicProof.after=await publicPackDigest(urls.pack,expectedBundle);
      report.publicProof=publicProof;
    }
    fs.writeFileSync(out+'/report.json',JSON.stringify(report,null,2));
    console.log('PASS A08 MOBILE TOUCH',JSON.stringify(report));
  }catch(error){
    // Preserve partial evidence without producing a successful receipt.
    const comparisons={};
    for(const [x,y] of [['lod8','restored-lod8'],['lod13','restored-lod13'],['lod13','damage4'],['lod8','damage4-lod8']]){
      if(frames[x]&&frames[y])comparisons[x+' -> '+y]=delta(frames[x],frames[y]);
    }
    let events=[],lastState=null;
    if(page){try{({events,lastState}=await page.evaluate(()=>({events:window.__a08TouchObserved||[],lastState:window.__tarvokaA08Entry||null})));}catch(_){}}
    fs.writeFileSync(out+'/failure.json',JSON.stringify({source,model,revision,manifest,hashes,errors,error:String(error),timings,lodReceipts,lodDeltas,comparisons,events,lastState},null,2));
    throw error;
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
}
