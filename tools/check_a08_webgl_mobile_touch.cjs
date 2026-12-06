// Black-box mobile landscape touch QA on the exact archived native Godot export.
// Observe trusted DOM touch events and rendered pixels only; never invoke the game API.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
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
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const base=process.env.A08_POINTER_BASE||'http://127.0.0.1:8129/';
  const source=process.env.A08_POINTER_SOURCE,model=process.env.A08_POINTER_MODEL,revision=process.env.A08_POINTER_REVISION;
  need(/^[0-9a-f]{40}$/.test(source||'')&&/^[0-9a-f]{64}$/.test(model||'')&&/^[0-9.]+$/.test(revision||''),'Missing source identity');
  const res=await fetch(new URL('studio-version.json',base));
  need(res.ok,'Missing manifest');
  const manifest=await res.json();
  need(manifest.source_commit===source&&manifest.a08_source_sha256===model&&manifest.a08==='V'+revision+' EN REVISION','Wrong archived build');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const frames={},hashes={},errors=[],timings={};
  try{
    // Touch enabled with the exact landscape CSS viewport previously verified.
    // No mobile viewport rescaling, mouse fallback, or game event injection.
    const page=await browser.newPage({viewport:{width:844,height:390},deviceScaleFactor:1,hasTouch:true});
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
    const url=new URL(base);url.searchParams.set('unidad','bombardero');url.searchParams.set('rev',source);
    await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:90000});
    await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
    const receipt=await page.evaluate(()=>window.__tarvokaA08Entry);
    need(receipt.revision===revision&&receipt.lod===13&&receipt.stage===0&&receipt.same_selector&&receipt.transparent===0&&receipt.actions.includes('a08_move'),'Invalid native entry');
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
    const events=await page.evaluate(()=>window.__a08TouchObserved);
    need(events.filter(e=>e.trusted&&e.type==='touchstart').length>=2&&events.some(e=>e.trusted&&e.type==='touchmove')&&events.filter(e=>e.trusted&&e.type==='touchend').length>=2,'Missing trusted touch event sequence');
    need(errors.length===0,errors.join('\n'));
    const report={source,revision,model,manifest,receipt,hashes,modelArea,initialNoise,motion,restoration,first,moved,sidebarDelta,timings,events,errors};
    fs.writeFileSync(out+'/report.json',JSON.stringify(report,null,2));
    console.log('PASS A08 MOBILE TOUCH',JSON.stringify({motion,restoration,first,moved,sidebarDelta,timings}));
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
