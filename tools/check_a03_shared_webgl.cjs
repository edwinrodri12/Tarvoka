'use strict';
// Real common Studio interaction: observe the native receipt, use only mouse/touch.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
const {verify,inside,rect,center,pausedReplacement}=require('./a03_browser_contract.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
const snap=page=>page.evaluate(()=>window.__tarvokaA03Entry);
const wait=async(page,predicate,arg)=>{await page.waitForFunction(predicate,arg,{timeout:20000});return snap(page);};

function scrollbarDrag(bar,b,dir){
  assert(inside(bar?.rect)&&[bar.value,bar.min,bar.max,bar.page].every(Number.isFinite));
  const range=bar.max-bar.min,travel=range-bar.page;
  assert(bar.page>0&&travel>0,'Native sidebar is not scrollable');
  const height=(bar.rect[3]-bar.rect[1])*b.height,top=b.y+bar.rect[1]*b.height;
  const thumb=height*Math.min(1,bar.page/range);
  const start=top+thumb/2+(height-thumb)*Math.max(0,Math.min(1,(bar.value-bar.min)/travel));
  const end=Math.max(top+thumb/2,Math.min(top+height-thumb/2,start+dir*Math.max(18,(height-thumb)*.28)));
  assert(Math.abs(end-start)>2,'Native scrollbar reached limit');
  return {x:center(bar.rect,b).x,start,end};
}

async function runControls(page,touch,save){
  const canvas=page.locator('#canvas'),client=touch?await page.context().newCDPSession(page):null;
  const trace=[];
  async function press(r){
    const b=await canvas.boundingBox();
    assert(inside(r)&&b&&(r[2]-r[0])*b.width>=8&&(r[3]-r[1])*b.height>=8,'Control not visibly clickable');
    const p=center(r,b);
    if(touch)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
  }
  async function show(key){
    for(let attempt=0;attempt<40;attempt++){
      const s=await snap(page),item=s?.buttons?.[key],b=await canvas.boundingBox();
      assert(item&&rect(item.full)&&inside(s.scroll)&&b,'Missing native control '+key);
      const v=item.visible;
      if(inside(v)&&(v[2]-v[0])*b.width>=12&&(v[3]-v[1])*b.height>=12)return v;
      const dir=(item.full[1]+item.full[3])>(s.scroll[1]+s.scroll[3])?1:-1;
      if(touch){
        const {x,start,end}=scrollbarDrag(s.scrollbar,b,dir),before=s.scrollbar.value;
        const send=(type,y)=>client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y,id:0,radiusX:3,radiusY:3,force:1}]});
        await send('touchStart',start);
        try{for(let i=1;i<=12;i++){await send('touchMove',start+(end-start)*i/12);await page.waitForTimeout(20);}}
        finally{await send('touchEnd',end);}
        await page.waitForFunction(({before,dir})=>dir*(window.__tarvokaA03Entry?.scrollbar?.value-before)>.1,{before,dir},{timeout:5000});
      }else{
        const p=center(s.scroll,b);await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*110);await page.waitForTimeout(300);
      }
    }
    throw Error('Native control unreachable: '+key);
  }
  async function select(key,last){
    const r=await show(key),before=await snap(page);
    await press(r);
    const after=await wait(page,({serial,last})=>{const p=window.__tarvokaA03Entry?.playback;return p&&p.serial>serial&&p.last===last;},{serial:before.playback.serial,last});
    assert(after.playback.serial===before.playback.serial+1,'Unexpected native action count: '+key);
    trace.push({key,last,before:before.playback.serial,after:after.playback.serial});
    return after;
  }
  try{
    let initial=verify(await snap(page),13,0);
    if(initial.tab!==0){await press(initial.animate_tab);initial=verify(await wait(page,()=>window.__tarvokaA03Entry?.tab===0),13,0);}
    await save('initial',initial);
    let s=await select('a03_move','start:move');
    assert(s.playback.playing&&s.actor===initial.actor);
    assert.equal(s.buttons.a03_move.label,'Pausar vuelo');
    const moving=await wait(page,()=>{const p=window.__tarvokaA03Entry?.playback;return p?.playing&&p.progress>.04&&p.progress<.8;});
    assert(moving.pose.some(v=>Math.abs(v)>1e-5),'No visible movement pose');
    const paused=await select('a03_move','pause');
    assert(paused.playback.paused&&paused.playback.progress>0);
    assert.equal(paused.buttons.a03_move.label,'Continuar vuelo');
    await save('paused',paused);
    await page.waitForTimeout(350);
    const still=await snap(page);
    assert.equal(still.playback.progress,paused.playback.progress);
    assert.deepEqual(still.pose,paused.pose);
    const low=await select('a03_lod6','bind');pausedReplacement(paused,low,6);await save('lod6',low);
    const medium=await select('a03_lod8','bind');pausedReplacement(low,medium,8);await save('lod8',medium);
    const high=await select('a03_lod13','bind');pausedReplacement(medium,high,13);
    const resumed=await select('a03_move','resume');
    assert(resumed.playback.playing&&resumed.playback.playback_id===paused.playback.playback_id);
    const complete=await wait(page,id=>{const p=window.__tarvokaA03Entry?.playback;return p&&!p.playing&&!p.paused&&p.completed_id===id;},paused.playback.playback_id);
    verify(complete,13,0);
    const impact=await select('a03_impact','start:impact');
    assert(impact.playback.playing);
    await wait(page,id=>window.__tarvokaA03Entry?.playback?.completed_id===id,impact.playback.playback_id);
    let prior=complete.actor;
    for(const stage of [1,2,3]){
      s=verify(await select('damage_'+stage,'damage:'+stage),13,stage);
      assert(s.actor===prior&&s.body_visible);
      if(stage>=2)assert(s.smoke>=2,'Missing damage smoke');
      if(stage===3)await save('damage3',s);
    }
    const retiring=await select('a03_destroy','start:destroy');
    assert(retiring.stage===4&&retiring.playback.playing);
    const destroyed=verify(await wait(page,id=>{const p=window.__tarvokaA03Entry?.playback;return p&&!p.playing&&!p.paused&&p.completed_id===id;},retiring.playback.playback_id),13,4);
    assert(!destroyed.body_visible&&destroyed.smoke===0&&!destroyed.flash);
    assert(destroyed.buttons.a03_move.disabled&&destroyed.buttons.a03_impact.disabled&&!destroyed.buttons.a03_destroy.disabled);
    await save('destroyed',destroyed);
    const restored=verify(await select('damage_0','damage:0'),13,0);
    assert(restored.actor===prior&&restored.faction===initial.faction&&restored.smoke===0&&!restored.flash);
    assert(!restored.buttons.a03_move.disabled&&!restored.buttons.a03_impact.disabled);
    assert.equal(restored.buttons.a03_move.label,'Vuelo');
    await save('restored',restored);
    return {trace,initial,paused,low,medium,restored};
  }finally{if(client)await client.detach();}
}

async function main(){
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage}=require('./check_a08_shared_webgl.cjs');
  const base=process.env.A03_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out='build/qa/a03-browser',source=process.env.EXPECTED_SOURCE||process.env.GITHUB_SHA;
  assert.match(source||'',/^[0-9a-f]{40}$/);
  const manifest=JSON.parse(fs.readFileSync('build/web/studio-version.json','utf8'));
  assert.equal(manifest.source_commit,source);assert.equal(manifest.a03,'V1.6.0 EN REVISION');
  const bundle=sha(fs.readFileSync('build/web/index.pck'));assert.equal(manifest.bundle_sha256,bundle);
  const assembled=process.env.A03_ASSEMBLED_STUDIO==='1';
  assert.equal(manifest.a03_source_scope,assembled?'assembled_studio':undefined);
  const sources={a03_source_sha256:'A03LoiteringArtV1',a03_playback_sha256:'A03InspectionPlaybackV1',a03_actions_sha256:'A03BattleActionsV1',a03_factory_sha256:'UnitModels3D',a03_adapter_sha256:'BastionStudioAdapter',a03_terrain_sha256:'BattleTerrain3D'};
  if(assembled)assert.equal(manifest.a03_map_sha256,undefined);
  else sources.a03_map_sha256='Battle3DMapView';
  for(const [key,file] of Object.entries(sources))assert.equal(manifest[key],sha(fs.readFileSync('scripts/ui/'+file+'.gd')));
  const served=await fetch(new URL('studio-version.json?rev='+source,base),{headers:{'Cache-Control':'no-cache'}});
  assert(served.ok);assert.deepEqual(await served.json(),manifest);
  const direct=await verifyPackage(await fetch(new URL('index.pck?rev='+source,base),{headers:{'Cache-Control':'no-cache'}}),bundle);
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME_BIN||'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height,touch] of [['a03',1280,720,false],['municion_merodeadora',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch}),errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      const cdp=await page.context().newCDPSession(page);
      try{
        const transfers=await watchA08Packages(cdp,source,bundle,base);
        const url=new URL(base);url.searchParams.set('unidad',alias);url.searchParams.set('rev',source);
        assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await page.waitForFunction(()=>window.__tarvokaA03Entry?.role==='loitering'&&window.__tarvokaA03Entry.native_viewport===true,null,{timeout:180000});
        const render=await awaitA08Render(page),transfer=await requireA08Package(transfers,0);
        assert.equal(transfer.bytes,direct.bytes);
        const frames={};
        async function save(tag,state){
          await awaitA08Render(page);
          const file=path.join(out,alias+'-'+tag+'.png'),bytes=await page.screenshot({path:file}),png=PNG.sync.read(bytes);
          assert.equal(png.width,width);assert.equal(png.height,height);
          frames[tag]={file,sha256:sha(bytes),actor:state.actor,lod:state.lod,stage:state.stage};
        }
        const native=await runControls(page,touch,save);
        assert.deepEqual(errors,[]);assert.equal(transfers.length,1);
        assert(new Set(Object.values(frames).map(f=>f.sha256)).size>=6,'Repeated captures');
        reports.push({alias,width,height,touch,render,transfer,native,frames});
      }finally{await cdp.detach();await page.close();}
    }
  }finally{await browser.close();}
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({source_commit:source,bundle_sha256:bundle,manifest,direct,reports,browser_runtime_tested:true,artistic_approval:false,publication_verified:false},null,2));
  console.log('PASS A03 REAL WEBGL: two aliases, real mouse/touch, pause/LOD/restore and exact package');
}
module.exports={scrollbarDrag,runControls};
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
