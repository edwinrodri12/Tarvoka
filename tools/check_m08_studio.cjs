'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
const {opaqueRgbSha}=require('./check_m07_studio.cjs');
const PATHS=['M08SurfaceDroneV1','M08StudioControlsV1','M08StudioFrameV1','M07StudioFrameV16','CampUnifiedStudioAdapterV1'].map(x=>'scripts/ui/'+x+'.gd');
const EXPECTED_V17_ART_SHA='b9d9e63fb30d46d8d01a4b25c9287703bcf00c73149714c1145e37181ae75085';
function identity(m,readSource){
  if(!m||typeof m.source_commit!=='string'||!(/^[a-f0-9]{40}$/.test(m.source_commit))||typeof m.bundle_sha256!=='string'||!(/^[a-f0-9]{64}$/.test(m.bundle_sha256))||m.m08_revision!=='V1.7'||m.m08_tactical_revision!=='V1.3'||m.m08_entry!=='?unidad=m08')throw Error('M08 manifest identity');
  const h=m.m08_sources_sha256;
  if(!h||Object.keys(h).length!==PATHS.length||!PATHS.every(p=>Object.hasOwn(h,p)&&typeof h[p]==='string'&&/^[a-f0-9]{64}$/.test(h[p])))throw Error('M08 exact source inventory');
  if(h[PATHS[0]]!==EXPECTED_V17_ART_SHA)throw Error('M08 expected V1.7 art digest differs');
  if(Object.hasOwn(m,'m08_status')&&(typeof m.m08_status!=='string'||!m.m08_status||m.m08_status.trim()!==m.m08_status))throw Error('M08 invalid publication status');
  if(readSource&&!PATHS.every(p=>sha(readSource(p))===h[p]))throw Error('M08 source bytes differ');
  if(!m.m07_inspection_sources_sha256||m.m07_inspection_sources_sha256[PATHS[4]]!==h[PATHS[4]]||m.m07_inspection_sources_sha256[PATHS[3]]!==h[PATHS[3]])throw Error('M07 shared host or frame identity differs');
  return JSON.stringify([m.source_commit,m.bundle_sha256,m.m08_revision,m.m08_tactical_revision,m.m08_entry,m.m08_status??null,...PATHS.map(p=>h[p])]);
}
function checkModel(info,stage){
  if(!info||info.role!=='m08_usv'||info.revision!=='1.7'||info.lod!==13||info.stage!==stage||
    info.same_selector!==true||info.same_viewport!==true||info.controls_visible!==true||info.controls_in_quick_panel!==true||
    info.generic_animation_hidden!==true||info.generic_faction_hidden!==true||info.water_visible!==true||
    info.factions!==9||info.lod_states!==3||info.damage_states!==5||info.smoke_sprites!==4||
    info.visible_smoke!==(stage===3)||info.visible_fire!==(stage===3)||
    info.unexpected_alpha!==0||info.water_cutout_meshes!==0||info.wake_visible!==false||!Number.isInteger(info.normal_mapped_meshes)||info.normal_mapped_meshes<21||
    !Number.isInteger(info.visible_meshes)||info.visible_meshes<20||
    !Number.isInteger(info.frame_points)||info.frame_points<100||
    !Number.isInteger(info.visible_actions)||info.visible_actions<9||
    !Number.isFinite(info.min_touch_height)||info.min_touch_height<44||
    !Number.isFinite(info.viewport_width)||!Number.isFinite(info.viewport_height)||!(info.viewport_width>0&&info.viewport_height>0))throw Error('M08 model or control identity: '+JSON.stringify(info));
  const e=info.envelope;
  if(!e||![e.left,e.top,e.right,e.bottom,e.min_depth,e.max_depth,e.near,e.far].every(Number.isFinite)||
    e.left<0||e.top<0||e.right>1||e.bottom>1||e.left>=e.right||e.top>=e.bottom||
    Math.max(e.right-e.left,e.bottom-e.top)<.4||e.near<=0||e.min_depth<=e.near||e.max_depth>=e.far||e.max_depth<e.min_depth)
    throw Error('M08 animated envelope clipped');
}
function motionPoint(points,label){
  const p=points?.[label];
  if(!Array.isArray(p)||p.length!==2||!p.every(x=>Number.isFinite(x)&&x>0&&x<1))throw Error('M08 native motion button unavailable: '+label);
  return p;
}
function viewportDelta(a,b,w,h){
  if(a.width!==b.width||a.height!==b.height||a.data.length!==a.width*a.height*4||b.data.length!==a.data.length||
    !Number.isInteger(w)||!Number.isInteger(h)||w<=0||h<=45||w>a.width||h>a.height)throw Error('M08 motion raster bounds');
  let count=0;
  for(let y=45;y<h;y++)for(let x=0;x<w;x++){
    const i=4*(y*a.width+x);
    if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>=8)count++;
  }
  return count;
}
function motionContract(drift,moving,stopped){
  if(!Number.isInteger(drift)||drift<0||drift>100||moving.length!==3||stopped.length!==2||
    ![...moving,...stopped].every(n=>Number.isInteger(n)&&n>=0))throw Error('M08 invalid/unstable motion sample');
  const threshold=Math.max(200,drift*4+100),restore=Math.max(30,drift+20);
  if(moving.filter(n=>n>=threshold).length<2||stopped.some(n=>n>restore))throw Error('M08 production navigation or stop raster failed: '+JSON.stringify({drift,moving,stopped,threshold,restore}));
  return {threshold,restore,drift,moving,stopped};
}
async function checkProductionMotion(page,info,width,height,out,PNG){
  // Read-only native geometry plus real canvas input and RGB comparison.
  // The native signal/phase gate is separate; no JS action API is used.
  const w=info.viewport_width,h=info.viewport_height;
  if(!Number.isInteger(w)||!Number.isInteger(h)||w<width*.5||w>width||h!==height)throw Error('M08 production viewport not measurable');
  const frames=[];
  async function capture(label){
    await page.waitForTimeout(300);
    await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
    const bytes=await page.screenshot({path:path.join(out,'m08-'+width+'-motion-'+label+'.png')});
    const png=PNG.sync.read(bytes);
    if(png.width!==width||png.height!==height)throw Error('M08 motion screenshot dimensions');
    frames.push({label,png_sha256:sha(bytes),rgb_sha256:opaqueRgbSha(png)});
    return png;
  }
  async function click(label){
    const p=motionPoint(info.motion_buttons,label);
    const box=await page.locator('canvas').first().boundingBox();
    if(!box||box.width!==width||box.height!==height)throw Error('M08 production motion canvas unavailable');
    const x=box.x+p[0]*box.width,y=box.y+p[1]*box.height;
    const n=await page.evaluate(()=>window.__m08ProductionInputs.length);
    if(width===844)await page.touchscreen.tap(x,y);else await page.mouse.click(x,y);
    const events=await page.evaluate(n=>window.__m08ProductionInputs.slice(n),n);
    const type=width===844?'touchstart':'mousedown';
    if(!events.some(e=>e.type===type&&e.trusted&&e.target==='CANVAS'&&Math.abs(e.x-x)<=3&&Math.abs(e.y-y)<=3))throw Error('M08 production native input not observed: '+label);
    return {label,x,y,events};
  }
  const idle=await capture('idle'),repeat=await capture('idle-repeat');
  const drift=viewportDelta(idle,repeat,w,h);
  const moveInput=await click('Navegar'),moving=[];
  for(let i=0;i<3;i++)moving.push(viewportDelta(idle,await capture('move-'+i),w,h));
  const stopInput=await click('Detener'),stopped=[];
  for(let i=0;i<2;i++)stopped.push(viewportDelta(idle,await capture('stop-'+i),w,h));
  return {scope:'exact production bundle: real canvas input and viewport RGB; native phase separately gated',viewport_width:w,viewport_height:h,moveInput,stopInput,frames,...motionContract(drift,moving,stopped)};
}
function selfTest(){
  const assert=require('node:assert/strict');
  const h=Object.fromEntries(PATHS.map(p=>[p,'a'.repeat(64)]));h[PATHS[0]]=EXPECTED_V17_ART_SHA;
  const m={source_commit:'b'.repeat(40),bundle_sha256:'c'.repeat(64),m08_revision:'V1.7',m08_tactical_revision:'V1.3',m08_entry:'?unidad=m08',m08_sources_sha256:h,m07_inspection_sources_sha256:{[PATHS[3]]:h[PATHS[3]],[PATHS[4]]:h[PATHS[4]]}};
  identity(m);
  const published={...m,m08_status:'EN REVISION'};
  assert.notEqual(identity(published),identity(m),'served publication status missing');
  assert.notEqual(identity(published),identity({...published,m08_status:'OTRO'}),'served publication status changed');
  assert.throws(()=>identity({...m,m08_sources_sha256:{...h,[PATHS[0]]:'d'.repeat(64)}}),'self-consistent but unapproved art');
  for(const bad of [{source_commit:'x'},{source_commit:['b'.repeat(40)]},{bundle_sha256:''},{bundle_sha256:['c'.repeat(64)]},{m08_status:''},{m08_status:' EN REVISION'},{m08_status:null},{m08_status:['EN REVISION']},{m08_sources_sha256:{...h,[PATHS[1]]:['a'.repeat(64)]}},{m08_revision:'V1.5'},{m08_tactical_revision:'V1.2'},{m08_entry:'?unidad=m07'},{m08_sources_sha256:{}},{m07_inspection_sources_sha256:{}}])assert.throws(()=>identity({...m,...bad}));
  const info={role:'m08_usv',revision:'1.7',lod:13,stage:0,same_selector:true,same_viewport:true,controls_visible:true,controls_in_quick_panel:true,generic_animation_hidden:true,generic_faction_hidden:true,water_visible:true,factions:9,lod_states:3,damage_states:5,smoke_sprites:4,visible_smoke:false,visible_fire:false,unexpected_alpha:0,water_cutout_meshes:0,wake_visible:false,normal_mapped_meshes:21,visible_meshes:40,frame_points:120,visible_actions:9,min_touch_height:44,viewport_width:800,viewport_height:600,envelope:{left:.05,top:.08,right:.95,bottom:.92,min_depth:5,max_depth:9,near:.05,far:20}};
  checkModel(info,0);checkModel({...info,stage:3,visible_smoke:true,visible_fire:true},3);
  for(const bad of [{revision:'1.3'},{role:'m07_landing'},{stage:3},{lod:8},{same_viewport:false},{same_viewport:'true'},{same_selector:1},{controls_visible:false},{controls_in_quick_panel:'true'},{water_visible:1},{viewport_width:Infinity},{viewport_height:'600'},{unexpected_alpha:1},{water_cutout_meshes:2},{wake_visible:true},{water_cutout_meshes:'0'},{normal_mapped_meshes:0},{smoke_sprites:3},{visible_smoke:true},{visible_fire:true},{min_touch_height:30},{frame_points:0},{envelope:{...info.envelope,left:-.01}},{envelope:{...info.envelope,max_depth:20}}])assert.throws(()=>checkModel({...info,...bad},0));
  const pts={Navegar:[.73,.84],Detener:[.9,.84]};
  assert.deepEqual(motionPoint(pts,'Navegar'),pts.Navegar);
  for(const p of [undefined,[.7],[0,.4],[1,.4],[NaN,.5],['.4',.5],[.4,Infinity]])assert.throws(()=>motionPoint({Navegar:p},'Navegar'));
  const img=()=>({width:16,height:64,data:new Uint8Array(16*64*4)});
  const a=img(),b=img();b.data[4*(46*16+2)]=9;b.data[4*(46*16+12)]=255;b.data[4*(12*16+2)]=255;
  assert.equal(viewportDelta(a,b,8,64),1,'ignore sidebar and top strip');
  assert.throws(()=>viewportDelta(a,b,17,64));
  assert.throws(()=>viewportDelta(a,b,8,45));
  assert.equal(motionContract(0,[900,850,0],[0,20]).threshold,200);
  for(const args of [[0,[0,0,0],[0,0]],[0,[900,0,0],[0,0]],[0,[900,900,900],[31,0]],[101,[900,900,900],[0,0]],[0,[900,900],[0,0]],[0,[900,900,NaN],[0,0]]])assert.throws(()=>motionContract(...args));
  console.log('PASS M08 browser identity/geometry and motion fixtures');
}
async function selectNativeRole(page, target, expectedRole){
  const before=await page.evaluate(()=>window.__tarvokaM08Selector);
  if(!before||before.menu_open||!Number.isInteger(target)||target<0||target>=before.items||
    !Number.isFinite(before.picker_x)||!Number.isFinite(before.picker_y)||
    before.picker_x<=0||before.picker_x>=1||before.picker_y<=0||before.picker_y>=1)
    throw Error('M08 actual selector geometry or target missing: '+JSON.stringify(before));
  const box=await page.locator('canvas').first().boundingBox();
  if(!box||box.width<=0||box.height<=0)throw Error('M08 actual canvas unavailable');
  await page.mouse.click(box.x+box.width*before.picker_x,box.y+box.height*before.picker_y);
  await page.waitForFunction(()=>window.__tarvokaM08Selector?.menu_open===true,null,{timeout:15000});
  let current=await page.evaluate(()=>window.__tarvokaM08Selector);
  const focusPath=[current.focused];
  for(let n=0;current.focused!==target&&n<before.items+2;n++){
    const last=current.focused;
    await page.keyboard.press(last<0||last<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM08Selector?.menu_open===true&&
      window.__tarvokaM08Selector.focused!==last,last,{timeout:10000});
    current=await page.evaluate(()=>window.__tarvokaM08Selector);
    focusPath.push(current.focused);
  }
  if(current.focused!==target)throw Error('M08 keyboard navigation failed: '+JSON.stringify(focusPath));
  await page.keyboard.press('Enter');
  await page.waitForFunction(({target,expectedRole,beforeId})=>{
    const state=window.__tarvokaM08Selector;
    return state&&!state.menu_open&&state.selected===target&&state.role===expectedRole&&state.model_id!==beforeId;
  },{target,expectedRole,beforeId:before.model_id},{timeout:30000});
  const after=await page.evaluate(()=>window.__tarvokaM08Selector);
  if(!after.same_viewport||after.viewport_id!==before.viewport_id)
    throw Error('M08 manual selector replaced the unified viewport');
  return {before,after,focusPath,input:'canvas mouse click, arrow keys, Enter'};
}


async function main(){
  selfTest();
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.M08_STUDIO_BASE||'http://127.0.0.1:8127/';
  const out=process.env.M08_EVIDENCE_DIR||'build/qa/m08-browser';
  fs.mkdirSync(out,{recursive:true});
  const m=JSON.parse(fs.readFileSync(process.env.M08_MANIFEST||'build/web/studio-version.json','utf8'));
  const expected=identity(m,p=>fs.readFileSync(path.join(process.env.M08_SOURCE_ROOT||process.cwd(),p)));
  if(process.env.EXPECTED_SOURCE&&m.source_commit!==process.env.EXPECTED_SOURCE)throw Error('M08 source commit differs');
  if(process.env.EXPECTED_BUNDLE&&m.bundle_sha256!==process.env.EXPECTED_BUNDLE)throw Error('M08 expected bundle differs');
  if(process.env.M08_REQUIRE_PUBLIC_MENU==='1'&&m.m08_status!=='EN REVISION')throw Error('M08 production status differs');
  const manifestURL=new URL('studio-version.json',base);manifestURL.searchParams.set('rev',m.source_commit);
  const response=await fetch(manifestURL,{cache:'no-store',signal:AbortSignal.timeout(45000)});
  if(!response.ok||identity(await response.json())!==expected)throw Error('M08 served manifest differs');
  const bundleURL=new URL('index.pck',base);bundleURL.searchParams.set('rev',m.source_commit);
  const bundle=await fetch(bundleURL,{cache:'no-store',signal:AbortSignal.timeout(180000)});
  if(!bundle.ok||!bundle.body)throw Error('M08 bundle unavailable');
  const hash=crypto.createHash('sha256');
  let bytes=0;
  for await(const chunk of bundle.body){bytes+=chunk.length;if(bytes>512*1024*1024)throw Error('M08 PCK exceeds limit');hash.update(chunk)}
  if(hash.digest('hex')!==m.bundle_sha256)throw Error('M08 served PCK identity differs');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height,alias] of [[1280,720,'m08'],[844,390,'usv']]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:width===844});
      await page.addInitScript(()=>{
        window.__m08ProductionInputs=[];
        for(const type of ['touchstart','mousedown'])document.addEventListener(type,e=>{
          const t=e.changedTouches?.[0]||e;
          window.__m08ProductionInputs.push({type,trusted:e.isTrusted,target:e.target.tagName,x:t.clientX,y:t.clientY});
        },{capture:true,passive:true});
      });
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',msg=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(msg.text()))errors.push(msg.text())});
      const pixels=[];
      for(const stage of [0,3]){
        const url=new URL(base);
        for(const [k,v] of Object.entries({unidad:alias,rev:m.source_commit,dano:String(stage),m08_qa:'1'}))url.searchParams.set(k,v);
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(stage=>window.__tarvokaM08Entry?.stage===stage,stage,{timeout:180000});
        const direct=await page.evaluate(()=>window.__tarvokaM08Entry);checkModel(direct,stage);
        let manual=null,motion=null,motionInfo=null;
        if(stage===0){
          await page.waitForFunction(()=>window.__tarvokaM08Selector?.usv===true,null,{timeout:15000});
          const initial=await page.evaluate(()=>window.__tarvokaM08Selector);
          if(initial.selected!==initial.usv_index||initial.bastion_index<0||initial.bastion_index===initial.usv_index)throw Error('M08 selector inventory');
          const bastion=await selectNativeRole(page,initial.bastion_index,'apc');
          if(bastion.after.usv)throw Error('M08 preview not released');
          const returned=await selectNativeRole(page,initial.usv_index,'m08_usv');
          checkModel(returned.after.model,0);
          motionInfo=returned.after.model;
          if(!returned.after.usv||returned.after.model_id===initial.model_id)throw Error('M08 manual rebuild did not replace actor');
          manual={route:['m08_usv','apc','m08_usv'],viewport_id:initial.viewport_id,initial:initial.model_id,returned:returned.after.model_id,focus:[bastion.focusPath,returned.focusPath],passed:true};
        }
        if(process.env.M08_REQUIRE_PUBLIC_MENU==='1'){
          const menu=page.locator('#tarvoka-a02-compact-nav'),summary=menu.locator('summary');
          if(await menu.count()!==1||await menu.getAttribute('open')!==null||!(await summary.isVisible()))throw Error('M08 compact navigation missing');
          await summary.click();
          const link=menu.locator('#tarvoka-engineer-build a[href="?unidad=m08"]');
          if(await link.count()!==1||!(await link.isVisible())||(await link.innerText())!=='M08 Dron naval V1.7')throw Error('M08 versioned menu link missing');
          await summary.click();
          if(await menu.getAttribute('open')!==null||await link.isVisible())throw Error('M08 compact menu did not close');
        }
        if(stage===0)motion=await checkProductionMotion(page,motionInfo,width,height,out,PNG);
        await page.waitForTimeout(500);
        const shot=await page.screenshot({path:path.join(out,'m08-'+width+'-D'+stage+'.png')});
        const png=PNG.sync.read(shot);
        if(png.width!==width||png.height!==height||errors.length)throw Error('M08 framebuffer/errors: '+errors.join('\n'));
        const rgb=opaqueRgbSha(png);pixels.push(rgb);
        reports.push({source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,width,height,stage,direct,manual,motion,png_sha256:sha(shot),rgb_sha256:rgb,url:page.url(),errors:[...errors]});
      }
      if(pixels.length!==2||pixels[0]===pixels[1])throw Error('M08 D0 and D3 pixels identical');
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2));
    console.log('PASS M08 REAL WEBGL: same selector, viewport, V1.7 identity, native motion input and D0/D3 frames',m.source_commit);
  }finally{await browser.close()}
}
module.exports={identity,checkModel,selfTest,motionPoint,viewportDelta,motionContract};
if(require.main===module){if(process.argv.includes('--self-test'))selfTest();else main().catch(e=>{console.error(e);process.exitCode=1})}
