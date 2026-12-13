'use strict';
// Native M07 candidate smoke test in the existing Godot WebGL export.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');

// Hash actual visible RGB, not PNG compression, ancillary data or hidden alpha.
function opaqueRgbSha(png){
  const {width,height,data}=png;
  if(!Number.isInteger(width)||!Number.isInteger(height)||width<1||height<1||
    width>4096||height>4096||!Buffer.isBuffer(data)||data.length!==width*height*4)
    throw Error('M07 invalid decoded framebuffer');
  const rgb=Buffer.allocUnsafe(width*height*3);
  let varied=false;
  for(let i=0,j=0;i<data.length;i+=4,j+=3){
    if(data[i+3]!==255)throw Error('M07 browser framebuffer is not opaque');
    rgb[j]=data[i];rgb[j+1]=data[i+1];rgb[j+2]=data[i+2];
    if(!varied&&(data[i]!==data[0]||data[i+1]!==data[1]||data[i+2]!==data[2]))varied=true;
  }
  if(!varied)throw Error('M07 uniform browser framebuffer');
  return sha(rgb);
}

function checkPixelPair(hashes){
  if(hashes.length!==2||hashes[0]===hashes[1])
    throw Error('M07 D0 and D3 decoded pixels identical');
}

// Opt in only via an explicit, complete inspection identity. Legacy
// manifests keep their original contract; a partial candidate fails closed.
const INSPECTION_SOURCES=[
  'M07LandingShipV1','M07StudioControlsV1','CampUnifiedStudioAdapterV1',
  'M07InspectionFinishV16','M07InspectionDamageV16','M07InspectionMechanismsV16',
  'M07InspectionSurfaceV16','M07StudioFrameV16'
].map(stem=>'scripts/ui/'+stem+'.gd');
const INSPECTION_KEYS=['m07_inspection_revision','m07_inspection_status','m07_inspection_sources_sha256','m07_inspection_profile'];

function inspectionIdentity(manifest,expectedRevision,readSource){
  const present=INSPECTION_KEYS.some(key=>Object.hasOwn(manifest,key));
  if(!present&&!expectedRevision)return null;
  if(manifest.m07!=='V1.5'||manifest.m07_inspection_revision!=='V1.6'||
    manifest.m07_inspection_status!=='EN REVISION'||
    (expectedRevision&&expectedRevision!==manifest.m07_inspection_revision))
    throw Error('M07 inspection revision/status mismatch');
  const sources=manifest.m07_inspection_sources_sha256;
  if(!sources||typeof sources!=='object'||Array.isArray(sources)||
    Object.keys(sources).length!==INSPECTION_SOURCES.length)
    throw Error('M07 inspection source inventory mismatch');
  const ordered={};
  for(const source of INSPECTION_SOURCES){
    if(!Object.hasOwn(sources,source)||!(/^[a-f0-9]{64}$/.test(sources[source])))
      throw Error('M07 inspection source missing: '+source);
    if(readSource&&sha(readSource(source))!==sources[source])
      throw Error('M07 inspection source bytes differ: '+source);
    ordered[source]=sources[source];
  }
  if(ordered[INSPECTION_SOURCES[0]]!==manifest.m07_source_sha256||
    ordered[INSPECTION_SOURCES[1]]!==manifest.m07_controls_sha256)
    throw Error('M07 inspection/base source disagreement');
  const profile=manifest.m07_inspection_profile;
  if(profile!==undefined&&profile!=='1.6-weather-glass')throw Error('M07 unknown inspection profile');
  return {m07_inspection_revision:manifest.m07_inspection_revision,
    m07_inspection_status:manifest.m07_inspection_status,m07_inspection_sources_sha256:ordered,
    ...(profile?{m07_inspection_profile:profile}:{})};
}

function checkInspectionModel(info,inspection,stage){
  if(!inspection)return;
  if(!info||info.inspection_finish!==inspection.m07_inspection_revision.slice(1)||
    info.stage!==stage||info.lod!==13||info.unexpected_alpha!==0||
    info.intentional_visible_smoke_quads!==(stage===3?4:0))
    throw Error('M07 inspection model/FX identity mismatch: '+JSON.stringify(info));
  if(inspection.m07_inspection_profile==='1.6-weather-glass'&&
    (info.material_polish!=='1.6-weather-glass'||info.polished_glass!==7||
      info.polished_scars!==2||info.polished_ladder!==6))
    throw Error('M07 polished component inventory mismatch: '+JSON.stringify(info));
  const e=info.inspection_envelope;
  if(!e||e.valid!==true||!Number.isInteger(e.points)||e.points<=0||e.points!==info.frame_points||
    ![e.left,e.top,e.right,e.bottom,e.min_depth,e.max_depth,e.near,e.far].every(Number.isFinite)||
    e.left<0||e.top<0||e.right>1||e.bottom>1||e.right<=e.left||e.bottom<=e.top||
    e.near<=0||e.far<=e.near||e.min_depth<=e.near||e.max_depth>=e.far||e.max_depth<e.min_depth)
    throw Error('M07 complete animated envelope clipped or invalid: '+JSON.stringify(e));
}

function selfTest(){
  const assert=require('node:assert/strict');
  const sample={width:2,height:1,data:Buffer.from([1,2,3,255,4,5,6,255])};
  const digest=opaqueRgbSha(sample);
  assert.equal(digest,sha(Buffer.from([1,2,3,4,5,6])));
  assert.equal(opaqueRgbSha({...sample,data:Buffer.from(sample.data)}),digest);
  const changed={...sample,data:Buffer.from(sample.data)};changed.data[4]=7;
  assert.notEqual(opaqueRgbSha(changed),digest);
  checkPixelPair([digest,opaqueRgbSha(changed)]);
  assert.throws(()=>checkPixelPair([digest,digest]),/decoded pixels identical/);
  assert.throws(()=>checkPixelPair([digest]),/decoded pixels identical/);
  assert.throws(()=>opaqueRgbSha({...sample,data:Buffer.from([1,2,3,255,1,2,3,255])}),/uniform browser framebuffer/);
  const transparent={...sample,data:Buffer.from(sample.data)};transparent.data[3]=0;
  assert.throws(()=>opaqueRgbSha(transparent),/not opaque/);
  assert.throws(()=>opaqueRgbSha({...sample,width:3}),/invalid decoded framebuffer/);
  assert.throws(()=>opaqueRgbSha({...sample,data:Buffer.alloc(7)}),/invalid decoded framebuffer/);
  assert.throws(()=>opaqueRgbSha({...sample,width:4097}),/invalid decoded framebuffer/);
  const sources=Object.fromEntries(INSPECTION_SOURCES.map(p=>[p,sha(Buffer.from(p))]));
  const manifest={m07:'V1.5',m07_source_sha256:sources[INSPECTION_SOURCES[0]],
    m07_controls_sha256:sources[INSPECTION_SOURCES[1]],m07_inspection_revision:'V1.6',
    m07_inspection_status:'EN REVISION',m07_inspection_sources_sha256:sources};
  const inspection=inspectionIdentity(manifest,'V1.6',p=>Buffer.from(p));
  assert.equal(inspectionIdentity({m07:'V1.5'}),null);
  assert.throws(()=>inspectionIdentity({m07:'V1.5'},'V1.6'),/revision\/status/);
  assert.throws(()=>inspectionIdentity({...manifest,m07_inspection_status:'PUBLICADO'}),/revision\/status/);
  assert.throws(()=>inspectionIdentity(manifest,'V1.7'),/revision\/status/);
  assert.throws(()=>inspectionIdentity(manifest,'V1.6',p=>Buffer.from(p+'wrong')),/source bytes differ/);
  assert.throws(()=>inspectionIdentity({...manifest,m07_source_sha256:'0'.repeat(64)}),/base source disagreement/);
  for(const missing of INSPECTION_SOURCES){
    const incomplete={...sources};delete incomplete[missing];
    assert.throws(()=>inspectionIdentity({...manifest,m07_inspection_sources_sha256:incomplete}),/source inventory/);
  }
  assert.throws(()=>inspectionIdentity({...manifest,m07_inspection_sources_sha256:{...sources,extra:'0'.repeat(64)}}),/source inventory/);
  const envelope={valid:true,points:100,left:.05,top:.08,right:.95,bottom:.92,
    min_depth:2,max_depth:8,near:.1,far:20};
  const healthy={inspection_finish:'1.6',stage:0,lod:13,unexpected_alpha:0,intentional_visible_smoke_quads:0,
    frame_points:100,inspection_envelope:envelope};
  const damaged={...healthy,stage:3,intentional_visible_smoke_quads:4};
  checkInspectionModel(healthy,inspection,0);checkInspectionModel(damaged,inspection,3);
  const polished=inspectionIdentity({...manifest,m07_inspection_profile:'1.6-weather-glass'},'V1.6');
  const components={material_polish:'1.6-weather-glass',polished_glass:7,polished_scars:2,polished_ladder:6};
  checkInspectionModel({...healthy,...components},polished,0);
  checkInspectionModel({...damaged,...components},polished,3);
  assert.throws(()=>inspectionIdentity({...manifest,m07_inspection_profile:'unknown'}),/unknown inspection profile/);
  for(const bad of [{material_polish:''},{polished_glass:6},{polished_scars:1},{polished_ladder:5}])
    assert.throws(()=>checkInspectionModel({...healthy,...components,...bad},polished,0),/polished component inventory/);
  for(const invalid of [{...damaged,inspection_finish:''},{...damaged,intentional_visible_smoke_quads:3},
    {...damaged,unexpected_alpha:1},{...damaged,lod:8},{...damaged,stage:0}])
    assert.throws(()=>checkInspectionModel(invalid,inspection,3),/inspection model\/FX/);
  for(const patch of [{valid:false},{points:99},{left:-.01},{top:-.01},{right:1.01},{bottom:1.01},
    {right:.04},{min_depth:.1},{max_depth:20},{max_depth:1},{near:0},{far:Infinity},{top:NaN}]){
    assert.throws(()=>checkInspectionModel({...damaged,inspection_envelope:{...envelope,...patch}},inspection,3),
      /complete animated envelope/);
  }
  assert.throws(()=>checkInspectionModel({...damaged,inspection_envelope:null},inspection,3),/complete animated envelope/);
  console.log('PASS M07 browser RGB, inspection identity and complete envelope self-test');
}

// Navigate the actual Godot OptionButton popup through real browser input.
// The read-only bridge reports observed focus/role; it cannot select a model.
async function selectNativeRole(page, target, expectedRole){
  const before=await page.evaluate(()=>window.__tarvokaM07Selector);
  if(!before||before.menu_open||!Number.isInteger(target)||target<0||target>=before.items||
    !Number.isFinite(before.picker_x)||!Number.isFinite(before.picker_y)||
    before.picker_x<=0||before.picker_x>=1||before.picker_y<=0||before.picker_y>=1)
    throw Error('M07 actual selector geometry or target missing: '+JSON.stringify(before));
  const box=await page.locator('canvas').first().boundingBox();
  if(!box||box.width<=0||box.height<=0)throw Error('M07 actual canvas unavailable');
  await page.mouse.click(box.x+box.width*before.picker_x,box.y+box.height*before.picker_y);
  await page.waitForFunction(()=>window.__tarvokaM07Selector?.menu_open===true,null,{timeout:15000});
  let current=await page.evaluate(()=>window.__tarvokaM07Selector);
  const focusPath=[current.focused];
  for(let n=0;current.focused!==target&&n<before.items+2;n++){
    const last=current.focused;
    await page.keyboard.press(last<0||last<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM07Selector?.menu_open===true&&
      window.__tarvokaM07Selector.focused!==last,last,{timeout:10000});
    current=await page.evaluate(()=>window.__tarvokaM07Selector);
    focusPath.push(current.focused);
  }
  if(current.focused!==target)throw Error('M07 keyboard navigation failed: '+JSON.stringify(focusPath));
  await page.keyboard.press('Enter');
  await page.waitForFunction(({target,expectedRole,beforeId})=>{
    const state=window.__tarvokaM07Selector;
    return state&&!state.menu_open&&state.selected===target&&state.role===expectedRole&&state.model_id!==beforeId;
  },{target,expectedRole,beforeId:before.model_id},{timeout:30000});
  const after=await page.evaluate(()=>window.__tarvokaM07Selector);
  if(!after.same_viewport||after.viewport_id!==before.viewport_id)
    throw Error('M07 manual selector replaced the unified viewport');
  return {before,after,focusPath,input:'canvas mouse click, arrow keys, Enter'};
}

async function checkManualSelector(page, directInfo){
  await page.waitForFunction(()=>window.__tarvokaM07Selector?.landing===true,null,{timeout:15000});
  const original=await page.evaluate(()=>window.__tarvokaM07Selector);
  if(original.role!=='m07_landing'||original.selected!==original.landing_index||
    original.bastion_index<0||original.bastion_index===original.landing_index)
    throw Error('M07 native selector inventory invalid');
  const bastion=await selectNativeRole(page,original.bastion_index,'apc');
  if(bastion.after.landing!==false)throw Error('M07 model still attached after Bastion selection');
  const returned=await selectNativeRole(page,original.landing_index,'m07_landing');
  const info=returned.after.model;
  if(!returned.after.landing||returned.after.model_id===original.model_id||
    !info||info.revision!==directInfo.revision||info.stage!==0||
    !info.same_selector||!info.same_viewport||
    info.triangles!==directInfo.triangles||info.visible_meshes!==directInfo.visible_meshes||
    info.visible_smoke!==false||info.visible_fire!==false)
    throw Error('Manual M07 selection did not restore the actual healthy ship');
  return {info,evidence:{route:['m07_landing','apc','m07_landing'],
    viewport_id:original.viewport_id,initial_model:original.model_id,
    bastion_model:bastion.after.model_id,returned_model:returned.after.model_id,
    bastion_focus:bastion.focusPath,m07_focus:returned.focusPath,
    input:bastion.input,passed:true}};
}

async function main(){
  selfTest();
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.M07_STUDIO_BASE||'http://127.0.0.1:8127/';
  const out=process.env.M07_EVIDENCE_DIR||'build/qa/m07-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.M07_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^[a-f0-9]{40}$/.test(manifest.source_commit)||!(/^[a-f0-9]{64}$/.test(manifest.bundle_sha256)))
    throw Error('M07 missing shared source/bundle identity');
  if(process.env.EXPECTED_SOURCE&&process.env.EXPECTED_SOURCE!==manifest.source_commit)
    throw Error('M07 source identity differs');
  if(process.env.EXPECTED_BUNDLE&&process.env.EXPECTED_BUNDLE!==manifest.bundle_sha256)
    throw Error('M07 bundle identity differs');
  const localArtSha=sha(fs.readFileSync(process.env.M07_ART_SOURCE||'scripts/ui/M07LandingShipV1.gd'));
  const localControlsSha=sha(fs.readFileSync(process.env.M07_CONTROLS_SOURCE||'scripts/ui/M07StudioControlsV1.gd'));
  const identity=['source_commit','bundle_sha256','m07','m07_entry','m07_status','m07_source_sha256','m07_controls_sha256'];
  if(!/^V[0-9]+\.[0-9]+$/.test(manifest.m07)||manifest.m07_entry!=='?unidad=m07'||manifest.m07_status!=='EN REVISION'||
    localArtSha!==manifest.m07_source_sha256||localControlsSha!==manifest.m07_controls_sha256)
    throw Error('M07 manifest revision/source mismatch');
  for(const [env,key] of [['EXPECTED_M07','m07'],['EXPECTED_M07_SOURCE','m07_source_sha256'],['EXPECTED_M07_CONTROLS','m07_controls_sha256']])
    if(process.env[env]&&process.env[env]!==manifest[key])throw Error('M07 expected identity mismatch: '+key);
  const inspection=inspectionIdentity(manifest,process.env.EXPECTED_M07_INSPECTION,
    p=>fs.readFileSync(path.join(process.env.M07_INSPECTION_SOURCE_ROOT||process.cwd(),p)));
  if(process.env.EXPECTED_M07_PROFILE&&inspection?.m07_inspection_profile!==process.env.EXPECTED_M07_PROFILE)
    throw Error('M07 expected inspection profile mismatch');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height,alias] of [[1280,720,'m07'],[844,390,'landing_ship']]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(m.text()))errors.push(m.text());});
      const manifestURL=new URL('studio-version.json',base);
      manifestURL.searchParams.set('rev',manifest.source_commit);
      const served=await page.request.get(manifestURL.href,{headers:{'Cache-Control':'no-cache'},timeout:45000});
      if(!served.ok())throw Error('M07 served manifest HTTP '+served.status());
      const actual=await served.json();
      for(const key of identity)
        if(actual[key]!==manifest[key])throw Error('M07 served identity differs: '+key);
      const servedInspection=inspectionIdentity(actual,process.env.EXPECTED_M07_INSPECTION);
      if(JSON.stringify(servedInspection)!==JSON.stringify(inspection))
        throw Error('M07 served inspection identity differs');
      const hashes=[],pixelHashes=[];
      for(const stage of [0,3]){
        const url=new URL(base);
        url.searchParams.set('unidad',alias);
        url.searchParams.set('rev',manifest.source_commit);
        url.searchParams.set('dano',String(stage));
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(stage=>window.__tarvokaM07Entry?.stage===stage,stage,{timeout:180000});
        let info=await page.evaluate(()=>window.__tarvokaM07Entry);
        const direct_info=info;
        checkInspectionModel(direct_info,inspection,stage);
        let manual_selection=null;
        if(stage===0){
          const roundtrip=await checkManualSelector(page,info);
          info=roundtrip.info;
          manual_selection=roundtrip.evidence;
        }
        checkInspectionModel(info,inspection,stage);
        if(info.role!=='m07_landing'||'V'+info.revision!==manifest.m07||info.lod!==13||
          info.stage!==stage||!info.same_selector||!info.same_viewport||
          info.factions!==9||info.damage_states!==5||info.lod_states!==3||
          !info.controls_visible||!info.controls_in_quick_panel||
          !info.generic_animation_hidden||!info.generic_faction_hidden||!info.water_visible||
          info.visible_smoke!==(stage===3)||info.visible_fire!==(stage===3)||
          info.unexpected_alpha!==0||!Number.isFinite(info.triangles)||info.triangles<=0||
          info.visible_meshes<=0)
          throw Error('Incorrect real M07 model/controls: '+JSON.stringify(info));
        const panel=info.compact_panel||{};
        if(panel.state_row!==true||panel.quick_actions!==2||panel.min_touch_height<44||
          !Number.isFinite(panel.min_visible_ratio)||panel.min_visible_ratio<0.97||
          !Number.isFinite(info.frame_points)||info.frame_points<=0)
          throw Error('M07 quick controls or camera envelope invalid: '+JSON.stringify(info));
        const nums=[info.width_ratio,info.height_ratio,info.center_x,info.center_y];
        if(!nums.every(Number.isFinite)||info.viewport_width<=0||info.viewport_height<=0||
          info.width_ratio<=0||info.height_ratio<=0||Math.max(info.width_ratio,info.height_ratio)<0.4||info.width_ratio>0.98||info.height_ratio>0.98||
          info.center_x-info.width_ratio/2<0||info.center_x+info.width_ratio/2>1||
          info.center_y-info.height_ratio/2<0||info.center_y+info.height_ratio/2>1)
          throw Error('M07 actual frame clipped: '+JSON.stringify(info));
        if(new URL(page.url()).href!==url.href)throw Error('M07 navigation differs');
        if(!(await page.content()).includes(manifest.source_commit.slice(0,12)))throw Error('M07 served HTML source differs');
        const menu=page.locator('#tarvoka-a02-compact-nav');
        const summary=menu.locator('summary');
        if(await menu.count()!==1||!(await summary.isVisible())||await menu.getAttribute('open')!==null)
          throw Error('M07 compact menu missing');
        await summary.click();
        const entryLink=menu.locator('#tarvoka-engineer-build a[href="?unidad=m07"]');
        if(!(await entryLink.isVisible())||(await entryLink.innerText())!=='M07 Desembarco '+(inspection?inspection.m07_inspection_revision:manifest.m07))
          throw Error('M07 versioned navigation link missing');
        await summary.click();
        if(await menu.getAttribute('open')!==null||await entryLink.isVisible())
          throw Error('M07 compact menu did not close');
        await page.waitForTimeout(1000);
        const shot=await page.screenshot({path:path.join(out,'m07-'+width+'-D'+stage+'.png')});
        const png=PNG.sync.read(shot);
        if(png.width!==width||png.height!==height)throw Error('M07 capture dimensions differ');
        if(errors.length)throw Error(errors.join('\n'));
        const rgbSha=opaqueRgbSha(png);
        hashes.push(sha(shot));
        pixelHashes.push(rgbSha);
        reports.push({width,height,stage,info,...(inspection?{inspection,direct_info}:{}),manual_selection,errors:[...errors],url:page.url(),source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,art_sha256:localArtSha,controls_sha256:localControlsSha,png_sha256:sha(shot),rgb_sha256:rgbSha});
      }
      if(hashes[0]===hashes[1])throw Error('M07 D0 and D3 screenshots identical');
      checkPixelPair(pixelHashes);
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2));
    console.log('PASS M07 REAL WEBGL',manifest.source_commit,localArtSha);
  }finally{await browser.close();}
}

module.exports={opaqueRgbSha,checkPixelPair,inspectionIdentity,checkInspectionModel,selfTest};
if(require.main===module){
  if(process.argv.includes('--self-test'))selfTest();
  else main().catch(e=>{console.error(e);process.exitCode=1;});
}
