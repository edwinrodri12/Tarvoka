// A06 real shared Studio: no calls into native actions from JS.
// Use independently supplied source and package hashes, actual mouse/touch.
const assert=require('node:assert/strict'),fs=require('node:fs');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage}=require('./check_a08_shared_webgl.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
const REQUIRED=['a06_move','a06_hover','a06_land','a06_load','a06_unload','a06_impact','a06_lod6','a06_lod8','a06_lod13','damage_0','damage_1','damage_2','damage_3','damage_4','stop'];
function verifyEntry(info,lod=13,stage=0){
  if(!info||info.role!=='transport_heli'||info.candidate!==true||info.same_selector!==true||info.lod!==lod||info.stage!==stage)throw Error('A06 identity or state');
  if(info.factions!==8||info.damage_states!==5||!Number.isInteger(info.faction)||info.faction<0||info.faction>7)throw Error('A06 faction controls');
  if(!Number.isInteger(info.meshes)||info.meshes<=0||!Number.isInteger(info.triangles)||info.triangles<=0||info.triangles>{6:2700,8:3800,13:5000}[lod]||info.transparent!==0)throw Error('A06 visible inventory');
  if(!Array.isArray(info.actions)||info.actions.length!==REQUIRED.length||new Set(info.actions).size!==REQUIRED.length||REQUIRED.some(k=>!info.actions.includes(k)))throw Error('A06 action catalog');
  if(JSON.stringify(info.livery_size)!==JSON.stringify(lod===6?[]:[128,48]))throw Error('A06 livery texture');
  if(info.near!==0.5||info.far!==24||info.depth_ok!==true||info.inside_frame!==true||!inside(info.model_holder))throw Error('A06 framing');
  return info;
}

function validRect(r){return Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];}
function inside(r){return validRect(r)&&r.every(v=>v>=-0.001&&v<=1.001);}
function center(r,b){
  if(!validRect(r)||!b||!(b.width>0&&b.height>0))throw Error('Invalid A06 native control geometry');
  return {x:b.x+b.width*(r[0]+r[2])/2,y:b.y+b.height*(r[1]+r[3])/2};
}
function scrollbarDrag(bar,b,dir){
  if(!bar||!inside(bar.rect)||![bar.value,bar.min,bar.max,bar.page].every(Number.isFinite)||![-1,1].includes(dir))throw Error('Missing native A06 scrollbar');
  const range=bar.max-bar.min,travel=range-bar.page;
  if(!(bar.page>0&&travel>0))throw Error('A06 sidebar has no scrollable range');
  const h=(bar.rect[3]-bar.rect[1])*b.height,top=b.y+bar.rect[1]*b.height,thumb=h*Math.min(1,bar.page/range);
  const position=Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const start=top+thumb/2+(h-thumb)*position,end=Math.max(top+thumb/2,Math.min(top+h-thumb/2,start+dir*Math.max(18,(h-thumb)*0.28)));
  if(Math.abs(end-start)<=2)throw Error('A06 scroll reached native limit');
  return {x:center(bar.rect,b).x,start,end};
}
async function auditNativeControls(page,mobile){
  const canvas=page.locator('#canvas'),client=mobile?await page.context().newCDPSession(page):null;
  const snap=()=>page.evaluate(()=>window.__tarvokaA06Controls);
  const trace=[];
  async function press(rect){
    const b=await canvas.boundingBox();
    if(!inside(rect)||!b||(rect[2]-rect[0])*b.width<8||(rect[3]-rect[1])*b.height<8)throw Error('A06 control not visibly clickable');
    const p=center(rect,b);
    if(mobile)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
  }
  async function select(key){
    for(let attempt=0;attempt<35;attempt++){
      const c=await snap(),item=c?.buttons?.[key],b=await canvas.boundingBox();
      if(!item||!validRect(item.full)||!inside(c.scroll)||!b||item.label_fits!==true)throw Error('Missing or clipped native A06 control '+key);
      const v=item.visible;
      if(inside(v)&&(v[3]-v[1])*b.height>=12&&(v[2]-v[0])*b.width>=12){
        const before=c.last.serial;
        await press(v);
        await page.waitForFunction(n=>window.__tarvokaA06Controls?.last?.serial>n,before,{timeout:15000});
        const after=await snap();
        if(after.last.serial!==before+1||after.last.action!==key)throw Error('Wrong actual A06 native action '+JSON.stringify(after.last));
        trace.push({key,attempt,before,after:after.last.serial});
        return after;
      }
      const dir=(item.full[1]+item.full[3])/2>(c.scroll[1]+c.scroll[3])/2?1:-1;
      if(mobile){
        const {x,start,end}=scrollbarDrag(c.scrollbar,b,dir),before=c.scrollbar.value;
        const touch=(type,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,radiusX:3,radiusY:3,force:1,id:0}]});
        await touch('touchStart',start);
        try{for(let i=1;i<=16;i++){await touch('touchMove',start+(end-start)*i/16);await page.waitForTimeout(20);}}
        finally{await touch('touchEnd',end);}
        await page.waitForFunction(({before,dir})=>dir*(window.__tarvokaA06Controls?.scrollbar?.value-before)>0.1,{before,dir},{timeout:5000});
        const after=await snap();
        if(!(dir*(item.full[1]-after.buttons[key].full[1])>0))throw Error('A06 scrollbar moved without native control');
      }else{
        const p=center(c.scroll,b);await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*100);await page.waitForTimeout(450);
      }
    }
    throw Error('A06 native control unreachable '+key);
  }

  try{
    await page.waitForFunction(()=>window.__tarvokaA06Controls?.role==='transport_heli',null,{timeout:15000});
    let initial=await snap();
    if(initial.tab!==0){await press(initial.animate_tab);await page.waitForFunction(()=>window.__tarvokaA06Controls?.tab===0);initial=await snap();}
    assert.equal(initial.state.lod,13);assert.equal(initial.state.stage,0);
    assert.equal(initial.state.main_blade,true);assert.equal(initial.state.tail_blade,true);
    assert.deepEqual(Object.keys(initial.buttons).sort(),REQUIRED.slice().sort());
    let actor=initial.state.actor;
    await select('a06_load');
    await page.waitForFunction(()=>window.__tarvokaA06Controls?.last?.peak_ramp>2.0&&!window.__tarvokaA06Controls.state.playing&&Math.abs(window.__tarvokaA06Controls.state.ramp)<0.001,null,{timeout:15000});
    const load=await snap();assert.equal(load.state.actor,actor);
    await select('a06_move');
    await page.waitForFunction(()=>window.__tarvokaA06Controls?.last?.peak_rotor>0.5&&!window.__tarvokaA06Controls.state.playing,null,{timeout:15000});
    const move=await snap();assert.equal(move.state.actor,actor);
    await select('damage_4');
    await page.waitForFunction(()=>window.__tarvokaA06Controls?.state?.stage===4&&!window.__tarvokaA06Controls.state.playing,null,{timeout:15000});
    const wreck=await snap();assert.equal(wreck.state.actor,actor);assert.equal(wreck.state.main_blade,false);assert.equal(wreck.state.tail_blade,false);assert.equal(wreck.state.smoke,true);assert.equal(wreck.state.fire,true);
    const repaired=await select('damage_0');
    assert.equal(repaired.state.actor,actor);assert.equal(repaired.state.stage,0);assert.equal(repaired.state.main_blade,true);assert.equal(repaired.state.tail_blade,true);assert.equal(repaired.state.smoke,false);assert.equal(repaired.state.fire,false);
    const lods=[];
    for(const lod of [6,8,13]){
      const next=await select('a06_lod'+lod);assert.notEqual(next.state.actor,actor);assert.equal(next.state.lod,lod);assert.equal(next.state.stage,0);actor=next.state.actor;
      await page.waitForFunction(l=>window.__tarvokaA06Entry?.lod===l,lod,{timeout:15000});
      lods.push(verifyEntry(await page.evaluate(()=>window.__tarvokaA06Entry),lod));
    }
    await awaitA08Render(page);
    return {input:mobile?'touch':'mouse',trace,load:load.last,move:move.last,wreck:wreck.state,repaired:repaired.state,lods};
  }finally{if(client)await client.detach();}
}
async function main(){
  const base=process.env.A06_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A06_EVIDENCE_DIR||'build/qa/a06-browser';
  const manifest=JSON.parse(fs.readFileSync(process.env.A06_MANIFEST||'build/web/studio-version.json','utf8'));
  const source=process.env.EXPECTED_SOURCE,bundle=process.env.EXPECTED_BUNDLE,model=process.env.EXPECTED_A06_MODEL,adapter=process.env.EXPECTED_A06_ADAPTER;
  assert.match(source||'',/^[a-f0-9]{40}$/);for(const d of [bundle,model,adapter])assert.match(d||'',/^[a-f0-9]{64}$/);
  assert.equal(manifest.source_commit,source);assert.equal(manifest.bundle_sha256,bundle);assert.equal(manifest.a06_source_sha256,model);assert.equal(manifest.a06_adapter_sha256,adapter);assert.equal(manifest.a06,'V1 EN REVISION');
  assert.deepEqual(await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json(),manifest);
  const direct=await verifyPackage(await fetch(new URL('index.pck?rev='+source,base),{headers:{'Cache-Control':'no-cache'}}),bundle);
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height,touch] of [['a06',1280,720,false],['helicoptero_transporte',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch}),errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      const cdp=await page.context().newCDPSession(page),transfers=await watchA08Packages(cdp,source,bundle,base);
      const url=new URL(base);url.searchParams.set('unidad',alias);url.searchParams.set('rev',source);
      assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      await page.waitForFunction(()=>window.__tarvokaA06Entry?.role==='transport_heli'&&window.__tarvokaA06Entry?.inside_frame===true,null,{timeout:180000});
      const initial=verifyEntry(await page.evaluate(()=>window.__tarvokaA06Entry)),transfer=await requireA08Package(transfers,0);
      assert.equal(transfer.bytes,direct.bytes);const render=await awaitA08Render(page);
      const frame=await page.screenshot({path:out+'/'+alias+'-initial.png'});
      const png=PNG.sync.read(frame);assert.equal(png.width,width);assert.equal(png.height,height);
      const native=await auditNativeControls(page,touch);
      const final=await page.screenshot({path:out+'/'+alias+'-restored.png'});
      assert.deepEqual(errors,[]);assert.equal(transfers.length,1);
      reports.push({alias,width,height,touch,initial,transfer,render,native,initial_png:sha(frame),restored_png:sha(final)});
      await cdp.detach();await page.close();
    }
  }finally{await browser.close();}
  fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,direct,reports},null,2));
  console.log('PASS A06 REAL WEBGL: two aliases, exact transfers, real mouse/touch ramp, rotors, damage and LOD');
}
module.exports={verifyEntry};
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
