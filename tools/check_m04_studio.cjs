'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
const {opaqueRgbSha}=require('./check_m07_studio.cjs');
const PATHS=['M04FrigateV1','M04StudioControlsV1','M04StudioFrameV1','M07StudioFrameV16','CampUnifiedStudioAdapterV1'].map(x=>'scripts/ui/'+x+'.gd');
function identity(m,readSource){
  if(!m||!(/^[a-f0-9]{40}$/.test(m.source_commit))||!(/^[a-f0-9]{64}$/.test(m.bundle_sha256))||m.m04_revision!=='V1.3'||m.m04_tactical_revision!=='V1.2'||m.m04_entry!=='?unidad=m04')throw Error('M04 manifest identity');
  const h=m.m04_sources_sha256;
  if(!h||Object.keys(h).length!==PATHS.length||!PATHS.every(p=>Object.hasOwn(h,p)&&/^[a-f0-9]{64}$/.test(h[p])))throw Error('M04 exact source inventory');
  if(readSource&&!PATHS.every(p=>sha(readSource(p))===h[p]))throw Error('M04 source bytes differ');
  if(!m.m07_inspection_sources_sha256||m.m07_inspection_sources_sha256[PATHS[4]]!==h[PATHS[4]]||m.m07_inspection_sources_sha256[PATHS[3]]!==h[PATHS[3]]||!m.m08_sources_sha256||m.m08_sources_sha256[PATHS[4]]!==h[PATHS[4]]||m.m08_sources_sha256[PATHS[3]]!==h[PATHS[3]])throw Error('M07/M08 shared host or frame identity differs');
  return JSON.stringify([m.source_commit,m.bundle_sha256,m.m04_revision,m.m04_tactical_revision,m.m04_entry,...PATHS.map(p=>h[p])]);
}
function checkModel(info,stage){
  if(!info||info.role!=='m04_frigate'||info.revision!=='1.3'||info.lod!==13||info.stage!==stage||
    !info.same_selector||!info.same_viewport||!info.controls_visible||!info.controls_in_quick_panel||
    !info.generic_animation_hidden||!info.generic_faction_hidden||!info.water_visible||
    info.factions!==9||info.lod_states!==3||info.damage_states!==5||info.visible_sprites!==(stage===3?4:0)||
    info.visible_smoke!==(stage===3)||info.visible_fire!==(stage===3)||
    info.unexpected_alpha!==0||!Number.isInteger(info.normal_mapped_meshes)||info.normal_mapped_meshes<75||
    !Number.isInteger(info.visible_meshes)||info.visible_meshes<20||
    !Number.isInteger(info.frame_points)||info.frame_points<100||
    !Number.isInteger(info.visible_actions)||info.visible_actions<11||
    !Number.isFinite(info.min_touch_height)||info.min_touch_height<44||
    !(info.viewport_width>0&&info.viewport_height>0))throw Error('M04 model or control identity: '+JSON.stringify(info));
  const e=info.envelope;
  if(!e||![e.left,e.top,e.right,e.bottom,e.min_depth,e.max_depth,e.near,e.far].every(Number.isFinite)||
    e.left<0||e.top<0||e.right>1||e.bottom>1||e.left>=e.right||e.top>=e.bottom||
    Math.max(e.right-e.left,e.bottom-e.top)<.4||e.near<=0||e.min_depth<=e.near||e.max_depth>=e.far||e.max_depth<e.min_depth)
    throw Error('M04 animated envelope clipped');
}
function selfTest(){
  const assert=require('node:assert/strict');
  const h=Object.fromEntries(PATHS.map(p=>[p,'a'.repeat(64)]));
  const m={source_commit:'b'.repeat(40),bundle_sha256:'c'.repeat(64),m04_revision:'V1.3',m04_tactical_revision:'V1.2',m04_entry:'?unidad=m04',m04_sources_sha256:h,m07_inspection_sources_sha256:{[PATHS[3]]:h[PATHS[3]],[PATHS[4]]:h[PATHS[4]]},m08_sources_sha256:{[PATHS[3]]:h[PATHS[3]],[PATHS[4]]:h[PATHS[4]]}};
  identity(m);
  for(const bad of [{source_commit:'x'},{bundle_sha256:''},{m04_revision:'V1.2'},{m04_tactical_revision:'V1.3'},{m04_entry:'?unidad=m07'},{m04_sources_sha256:{}},{m07_inspection_sources_sha256:{}}])assert.throws(()=>identity({...m,...bad}));
  const info={role:'m04_frigate',revision:'1.3',lod:13,stage:0,same_selector:true,same_viewport:true,controls_visible:true,controls_in_quick_panel:true,generic_animation_hidden:true,generic_faction_hidden:true,water_visible:true,factions:9,lod_states:3,damage_states:5,visible_sprites:0,visible_smoke:false,visible_fire:false,unexpected_alpha:0,normal_mapped_meshes:133,visible_meshes:139,frame_points:120,visible_actions:11,min_touch_height:44,viewport_width:800,viewport_height:600,envelope:{left:.05,top:.08,right:.95,bottom:.92,min_depth:5,max_depth:9,near:.05,far:20}};
  checkModel(info,0);checkModel({...info,stage:3,visible_sprites:4,visible_smoke:true,visible_fire:true},3);
  for(const bad of [{revision:'1.2'},{role:'m07_landing'},{stage:3},{lod:8},{same_viewport:false},{controls_visible:false},{unexpected_alpha:1},{normal_mapped_meshes:0},{visible_sprites:3},{visible_smoke:true},{visible_fire:true},{min_touch_height:30},{frame_points:0},{envelope:{...info.envelope,left:-.01}},{envelope:{...info.envelope,max_depth:20}}])assert.throws(()=>checkModel({...info,...bad},0));
  console.log('PASS M04 browser identity/geometry fixtures');
}
async function selectNativeRole(page, target, expectedRole){
  const before=await page.evaluate(()=>window.__tarvokaM04Selector);
  if(!before||before.menu_open||!Number.isInteger(target)||target<0||target>=before.items||
    !Number.isFinite(before.picker_x)||!Number.isFinite(before.picker_y)||
    before.picker_x<=0||before.picker_x>=1||before.picker_y<=0||before.picker_y>=1)
    throw Error('M04 actual selector geometry or target missing: '+JSON.stringify(before));
  const box=await page.locator('canvas').first().boundingBox();
  if(!box||box.width<=0||box.height<=0)throw Error('M04 actual canvas unavailable');
  await page.mouse.click(box.x+box.width*before.picker_x,box.y+box.height*before.picker_y);
  await page.waitForFunction(()=>window.__tarvokaM04Selector?.menu_open===true,null,{timeout:15000});
  let current=await page.evaluate(()=>window.__tarvokaM04Selector);
  const focusPath=[current.focused];
  for(let n=0;current.focused!==target&&n<before.items+2;n++){
    const last=current.focused;
    await page.keyboard.press(last<0||last<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM04Selector?.menu_open===true&&
      window.__tarvokaM04Selector.focused!==last,last,{timeout:10000});
    current=await page.evaluate(()=>window.__tarvokaM04Selector);
    focusPath.push(current.focused);
  }
  if(current.focused!==target)throw Error('M04 keyboard navigation failed: '+JSON.stringify(focusPath));
  await page.keyboard.press('Enter');
  await page.waitForFunction(({target,expectedRole,beforeId})=>{
    const state=window.__tarvokaM04Selector;
    return state&&!state.menu_open&&state.selected===target&&state.role===expectedRole&&state.model_id!==beforeId;
  },{target,expectedRole,beforeId:before.model_id},{timeout:30000});
  const after=await page.evaluate(()=>window.__tarvokaM04Selector);
  if(!after.same_viewport||after.viewport_id!==before.viewport_id)
    throw Error('M04 manual selector replaced the unified viewport');
  return {before,after,focusPath,input:'canvas mouse click, arrow keys, Enter'};
}


async function main(){
  selfTest();
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.M04_STUDIO_BASE||'http://127.0.0.1:8127/';
  const out=process.env.M04_EVIDENCE_DIR||'build/qa/m04-browser';
  fs.mkdirSync(out,{recursive:true});
  const m=JSON.parse(fs.readFileSync(process.env.M04_MANIFEST||'build/web/studio-version.json','utf8'));
  const expected=identity(m,p=>fs.readFileSync(path.join(process.env.M04_SOURCE_ROOT||process.cwd(),p)));
  if(process.env.M04_REQUIRE_PUBLIC_MENU==='1'&&m.m04_status!=='ARTE APROBADO')throw Error('M04 publication approval status differs');
  if(process.env.EXPECTED_SOURCE&&m.source_commit!==process.env.EXPECTED_SOURCE)throw Error('M04 source commit differs');
  if(process.env.EXPECTED_BUNDLE&&m.bundle_sha256!==process.env.EXPECTED_BUNDLE)throw Error('M04 expected bundle differs');
  const manifestURL=new URL('studio-version.json',base);manifestURL.searchParams.set('rev',m.source_commit);
  const response=await fetch(manifestURL,{cache:'no-store',signal:AbortSignal.timeout(45000)});
  if(!response.ok||identity(await response.json())!==expected)throw Error('M04 served manifest differs');
  const bundleURL=new URL('index.pck',base);bundleURL.searchParams.set('rev',m.source_commit);
  const bundle=await fetch(bundleURL,{cache:'no-store',signal:AbortSignal.timeout(180000)});
  if(!bundle.ok||!bundle.body)throw Error('M04 bundle unavailable');
  const hash=crypto.createHash('sha256');
  let bytes=0;
  for await(const chunk of bundle.body){bytes+=chunk.length;if(bytes>512*1024*1024)throw Error('M04 PCK exceeds limit');hash.update(chunk)}
  if(hash.digest('hex')!==m.bundle_sha256)throw Error('M04 served PCK identity differs');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height,alias] of [[1280,720,'m04'],[844,390,'frigate']]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',msg=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(msg.text()))errors.push(msg.text())});
      const pixels=[];
      for(const stage of [0,3]){
        const url=new URL(base);
        for(const [k,v] of Object.entries({unidad:alias,rev:m.source_commit,dano:String(stage),m04_qa:'1'}))url.searchParams.set(k,v);
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(stage=>window.__tarvokaM04Entry?.stage===stage,stage,{timeout:180000});
        const direct=await page.evaluate(()=>window.__tarvokaM04Entry);checkModel(direct,stage);
        let manual=null;
        if(stage===0){
          await page.waitForFunction(()=>window.__tarvokaM04Selector?.frigate===true,null,{timeout:15000});
          const initial=await page.evaluate(()=>window.__tarvokaM04Selector);
          if(initial.selected!==initial.frigate_index||initial.bastion_index<0||initial.bastion_index===initial.frigate_index)throw Error('M04 selector inventory');
          const bastion=await selectNativeRole(page,initial.bastion_index,'apc');
          if(bastion.after.frigate)throw Error('M04 preview not released');
          const returned=await selectNativeRole(page,initial.frigate_index,'m04_frigate');
          checkModel(returned.after.model,0);
          if(!returned.after.frigate||returned.after.model_id===initial.model_id)throw Error('M04 manual rebuild did not replace actor');
          manual={route:['m04_frigate','apc','m04_frigate'],viewport_id:initial.viewport_id,initial:initial.model_id,returned:returned.after.model_id,focus:[bastion.focusPath,returned.focusPath],passed:true};
        }
        if(process.env.M04_REQUIRE_PUBLIC_MENU==='1'){
          const menu=page.locator('#tarvoka-a02-compact-nav'),summary=menu.locator('summary');
          if(await menu.count()!==1||await menu.getAttribute('open')!==null||!(await summary.isVisible()))throw Error('M04 compact navigation missing');
          await summary.click();
          const link=menu.locator('#tarvoka-engineer-build a[href="?unidad=m04"]');
          if(await link.count()!==1||!(await link.isVisible())||(await link.innerText())!=='M04 Fragata V1.3')throw Error('M04 versioned menu link missing');
          await summary.click();
          if(await menu.getAttribute('open')!==null||await link.isVisible())throw Error('M04 compact menu did not close');
        }
        await page.waitForTimeout(500);
        const shot=await page.screenshot({path:path.join(out,'m04-'+width+'-D'+stage+'.png')});
        const png=PNG.sync.read(shot);
        if(png.width!==width||png.height!==height||errors.length)throw Error('M04 framebuffer/errors: '+errors.join('\n'));
        const rgb=opaqueRgbSha(png);pixels.push(rgb);
        reports.push({source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,width,height,stage,direct,manual,png_sha256:sha(shot),rgb_sha256:rgb,url:page.url(),errors:[...errors]});
      }
      if(pixels.length!==2||pixels[0]===pixels[1])throw Error('M04 D0 and D3 pixels identical');
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2));
    console.log('PASS M04 REAL WEBGL: same selector, viewport, V1.3 identity and actual D0/D3 frames',m.source_commit);
  }finally{await browser.close()}
}
module.exports={identity,checkModel,selfTest};
if(require.main===module){if(process.argv.includes('--self-test'))selfTest();else main().catch(e=>{console.error(e);process.exitCode=1})}
