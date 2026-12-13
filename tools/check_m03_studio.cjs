'use strict';
// Native M03 candidate smoke test in the existing Godot WebGL export.
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');

// Hash actual visible RGB, not PNG compression, ancillary data or hidden alpha.
function opaqueRgbSha(png){
  const {width,height,data}=png;
  if(!Number.isInteger(width)||!Number.isInteger(height)||width<1||height<1||
    width>4096||height>4096||!Buffer.isBuffer(data)||data.length!==width*height*4)
    throw Error('M03 invalid decoded framebuffer');
  const rgb=Buffer.allocUnsafe(width*height*3);
  let varied=false;
  for(let i=0,j=0;i<data.length;i+=4,j+=3){
    if(data[i+3]!==255)throw Error('M03 browser framebuffer is not opaque');
    rgb[j]=data[i];rgb[j+1]=data[i+1];rgb[j+2]=data[i+2];
    if(!varied&&(data[i]!==data[0]||data[i+1]!==data[1]||data[i+2]!==data[2]))varied=true;
  }
  if(!varied)throw Error('M03 uniform browser framebuffer');
  return sha(rgb);
}

function checkPixelPair(hashes){
  if(hashes.length!==2||hashes[0]===hashes[1])
    throw Error('M03 D0 and D3 decoded pixels identical');
}

// Versioned inspection identity: never infer a new revision from a previous one.
// V1.26–1.39 exact compact counts from native and comparison evidence.
// V1.28 only changes inspection materials and UVs, not triangle inventory.
const COMPACT_INVENTORY=Object.freeze({
  '1.23':Object.freeze({replaced:76,created:12,meshes:[229,254],triangles:[5852,6218]}),
  '1.26':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.27':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.28':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.29':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.30':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.31':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.32':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5876,6242]}),
  '1.33':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.34':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.35':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.36':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.37':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.38':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]}),
  '1.39':Object.freeze({replaced:76,created:12,meshes:[233,258],triangles:[5900,6266]})
});
function checkCompactInventory(info,stage){
  const expected=COMPACT_INVENTORY[info.revision];
  if(!expected)return;
  const i=stage===0?0:stage===3?1:-1;
  if(i<0||info.static_batch_replaced!==expected.replaced||info.static_batch_created!==expected.created||
    info.visible_meshes!==expected.meshes[i]||info.triangles!==expected.triangles[i])
    throw Error('M03 compact model geometry identity differs: '+JSON.stringify(info));
}
function checkFrame(info){
  const nums=[info.width_ratio,info.height_ratio,info.center_x,info.center_y];
  if(!nums.every(Number.isFinite)||!Number.isInteger(info.viewport_width)||!Number.isInteger(info.viewport_height)||info.viewport_width<=0||info.viewport_height<=0||
    info.width_ratio<=0||info.height_ratio<=0||Math.max(info.width_ratio,info.height_ratio)<0.4||info.width_ratio>0.98||info.height_ratio>0.98||
    info.center_x-info.width_ratio/2<0||info.center_x+info.width_ratio/2>1||
    info.center_y-info.height_ratio/2<0||info.center_y+info.height_ratio/2>1)
    throw Error('M03 actual frame clipped: '+JSON.stringify(info));
  if(Object.hasOwn(COMPACT_INVENTORY,info.revision)){
    const env=[info.envelope_min_x,info.envelope_min_y,info.envelope_max_x,info.envelope_max_y];
    if(info.projection_method!=='physical_vertices_fx_envelope'||!Number.isInteger(info.projected_vertices)||
      !Number.isInteger(info.triangles)||info.triangles<=0||info.projected_vertices<info.triangles*3||info.behind_camera!==0||!env.every(Number.isFinite)||
      env[0]<0||env[1]<0||env[2]>1||env[3]>1||env[2]<=env[0]||env[3]<=env[1])
      throw Error('M03 complete animation envelope clipped: '+JSON.stringify(info));
  }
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
  const good={revision:'1.23',width_ratio:.7,height_ratio:.6,center_x:.5,center_y:.5,viewport_width:966,viewport_height:720,projection_method:'physical_vertices_fx_envelope',triangles:5852,projected_vertices:17556,behind_camera:0,envelope_min_x:.05,envelope_min_y:.08,envelope_max_x:.95,envelope_max_y:.92};
  checkFrame(good);
  assert.throws(()=>checkFrame({...good,center_y:.71}),/actual frame clipped/);
  assert.throws(()=>checkFrame({...good,envelope_max_y:1.001}),/animation envelope clipped/);
  assert.throws(()=>checkFrame({...good,behind_camera:1}),/animation envelope clipped/);
  assert.throws(()=>checkFrame({...good,projected_vertices:100}),/animation envelope clipped/);
  for(const revision of ['1.23','1.26','1.27','1.28','1.29','1.30','1.31','1.32','1.33','1.34','1.35','1.36','1.37','1.38','1.39']){
    const spec=COMPACT_INVENTORY[revision];
    for(const stage of [0,3]){
      const i=stage===0?0:1;
      const observed={...good,revision,static_batch_replaced:76,static_batch_created:12,
        visible_meshes:spec.meshes[i],triangles:spec.triangles[i],projected_vertices:spec.triangles[i]*3};
      checkCompactInventory(observed,stage);
      checkFrame(observed);
      assert.throws(()=>checkCompactInventory({...observed,visible_meshes:observed.visible_meshes+1},stage),/geometry identity differs/);
      assert.throws(()=>checkCompactInventory({...observed,triangles:observed.triangles-1},stage),/geometry identity differs/);
      assert.throws(()=>checkCompactInventory({...observed,static_batch_replaced:77},stage),/geometry identity differs/);
      assert.throws(()=>checkCompactInventory(observed,4),/geometry identity differs/);
      assert.throws(()=>checkFrame({...observed,envelope_min_x:-0.01}),/animation envelope clipped/);
      assert.throws(()=>checkFrame({...observed,viewport_width:NaN}),/actual frame clipped/);
      assert.throws(()=>checkFrame({...observed,viewport_height:undefined}),/actual frame clipped/);
      assert.throws(()=>checkFrame({...observed,viewport_height:720.5}),/actual frame clipped/);
      assert.throws(()=>checkFrame({...observed,triangles:NaN}),/animation envelope clipped/);
    }
  }
  console.log('PASS M03 browser RGB self-test');
}

// Navigate the actual Godot OptionButton popup through real browser input.
// The read-only bridge reports observed focus/role; it cannot select a model.
async function selectNativeRole(page, target, expectedRole){
  const before=await page.evaluate(()=>window.__tarvokaM03Selector);
  if(!before||before.menu_open||!Number.isInteger(target)||target<0||target>=before.items||
    !Number.isFinite(before.picker_x)||!Number.isFinite(before.picker_y)||
    before.picker_x<=0||before.picker_x>=1||before.picker_y<=0||before.picker_y>=1)
    throw Error('M03 actual selector geometry or target missing: '+JSON.stringify(before));
  const box=await page.locator('canvas').first().boundingBox();
  if(!box||box.width<=0||box.height<=0)throw Error('M03 actual canvas unavailable');
  await page.mouse.click(box.x+box.width*before.picker_x,box.y+box.height*before.picker_y);
  await page.waitForFunction(()=>window.__tarvokaM03Selector?.menu_open===true,null,{timeout:15000});
  let current=await page.evaluate(()=>window.__tarvokaM03Selector);
  const focusPath=[current.focused];
  for(let n=0;current.focused!==target&&n<before.items+2;n++){
    const last=current.focused;
    await page.keyboard.press(last<0||last<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM03Selector?.menu_open===true&&
      window.__tarvokaM03Selector.focused!==last,last,{timeout:10000});
    current=await page.evaluate(()=>window.__tarvokaM03Selector);
    focusPath.push(current.focused);
  }
  if(current.focused!==target)throw Error('M03 keyboard navigation failed: '+JSON.stringify(focusPath));
  await page.keyboard.press('Enter');
  await page.waitForFunction(({target,expectedRole,beforeId})=>{
    const state=window.__tarvokaM03Selector;
    return state&&!state.menu_open&&state.selected===target&&state.role===expectedRole&&state.model_id!==beforeId;
  },{target,expectedRole,beforeId:before.model_id},{timeout:30000});
  const after=await page.evaluate(()=>window.__tarvokaM03Selector);
  if(!after.same_viewport||after.viewport_id!==before.viewport_id)
    throw Error('M03 manual selector replaced the unified viewport');
  return {before,after,focusPath,input:'canvas mouse click, arrow keys, Enter'};
}

async function checkManualSelector(page, directInfo){
  await page.waitForFunction(()=>window.__tarvokaM03Selector?.corvette===true,null,{timeout:15000});
  const original=await page.evaluate(()=>window.__tarvokaM03Selector);
  if(original.role!=='m03_corvette'||original.selected!==original.corvette_index||
    original.bastion_index<0||original.bastion_index===original.corvette_index)
    throw Error('M03 native selector inventory invalid');
  const bastion=await selectNativeRole(page,original.bastion_index,'apc');
  if(bastion.after.corvette!==false)throw Error('M03 model still attached after Bastion selection');
  const returned=await selectNativeRole(page,original.corvette_index,'m03_corvette');
  const info=returned.after.model;
  if(!returned.after.corvette||returned.after.model_id===original.model_id||
    !info||info.revision!==directInfo.revision||info.stage!==0||
    !info.same_selector||!info.same_viewport||
    info.triangles!==directInfo.triangles||info.visible_meshes!==directInfo.visible_meshes||
    info.visible_smoke!==false||info.visible_fire!==false)
    throw Error('Manual M03 selection did not restore the actual healthy ship');
  return {info,evidence:{route:['m03_corvette','apc','m03_corvette'],
    viewport_id:original.viewport_id,initial_model:original.model_id,
    bastion_model:bastion.after.model_id,returned_model:returned.after.model_id,
    bastion_focus:bastion.focusPath,m03_focus:returned.focusPath,
    input:bastion.input,passed:true}};
}

// Read-only receipt from actual Godot buttons plus actual compositor pixels.
// This desktop gate complements the native two-flank/two-size raster test.
async function checkActualActions(page,info,out,PNG){
  const need=(ok,msg)=>{if(!ok)throw Error('M03 action: '+msg);};
  const original=await page.evaluate(()=>window.__tarvokaM03Selector);
  await page.waitForFunction(id=>window.__tarvokaM03Actions?.model_id===id,original.model_id,{timeout:15000});
  const labels=['NAVEGAR','DETENER','ATACAR','IMPACTO','EXPLOSIÓN','HUNDIMIENTO','REPARAR','REINICIAR'];
  const start=await page.evaluate(()=>window.__tarvokaM03Actions);
  need(start.viewport_id===original.viewport_id&&start.stage===0&&start.ship_visible,'wrong host/model');
  need(labels.every(k=>start.buttons[k]?.visible&&start.buttons[k].height>=44),'real desktop buttons not available');
  // Exclude quick panel and upper web navigation from comparisons.
  const rect={x:0,y:48,width:info.viewport_width,height:720-48};
  need(Number.isInteger(rect.width)&&rect.width>=500&&rect.width<=1000&&info.viewport_height===720,'unknown desktop crop');
  const folder=path.join(out,'actions');
  fs.mkdirSync(folder,{recursive:true});
  function crop(data){
    const src=PNG.sync.read(data);
    need(src.width===1280&&src.height===720,'capture dimensions differ');
    const dst=new PNG({width:rect.width,height:rect.height});
    PNG.bitblt(src,dst,rect.x,rect.y,rect.width,rect.height,0,0);
    return dst;
  }
  function changed(a,b){
    let n=0;
    for(let i=0;i<a.data.length;i+=4)
      if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>3)n++;
    return n;
  }
  const baseline=crop(await page.screenshot());
  const baselineRgb=opaqueRgbSha(baseline);
  const result={schema:1,method:'actual Godot canvas clicks and compositor PNGs',rect,model_id:start.model_id,viewport_id:start.viewport_id,frames:{},events:[]};
  function store(name,image){
    const data=PNG.sync.write(image),file='actions/'+name+'.png';
    fs.writeFileSync(path.join(out,file),data);
    result.frames[name]={file,png_sha256:sha(data),rgb_sha256:opaqueRgbSha(image),changed_pixels:changed(baseline,image)};
  }
  store('healthy',baseline);
  async function click(label){
    const before=await page.evaluate(()=>window.__tarvokaM03Actions);
    const button=before.buttons[label];
    need(button?.visible&&button.x>0&&button.x<1&&button.y>0&&button.y<1,'button unavailable '+label);
    const box=await page.locator('canvas').first().boundingBox();
    need(box&&box.width>0&&box.height>0,'missing actual canvas');
    await page.mouse.click(box.x+button.x*box.width,box.y+button.y*box.height);
    await page.waitForFunction(({serial,label})=>window.__tarvokaM03Actions?.serial===serial+1&&window.__tarvokaM03Actions.button===label,{serial:before.serial,label},{timeout:10000});
    const after=await page.evaluate(()=>window.__tarvokaM03Actions);
    need(after.model_id===start.model_id&&after.viewport_id===start.viewport_id,'button replaced model/viewport');
    result.events.push({button:label,serial:after.serial});
    return after.serial;
  }
  async function witness(label,key,file,min,ms){
    const session=await page.context().newCDPSession(page),packets=[];
    let active=false;
    const receive=event=>{
      session.send('Page.screencastFrameAck',{sessionId:event.sessionId}).catch(()=>{});
      if(active&&packets.length<80)packets.push(Buffer.from(event.data,'base64'));
    };
    session.on('Page.screencastFrame',receive);
    try{
      await session.send('Page.startScreencast',{format:'png',maxWidth:1280,maxHeight:720,everyNthFrame:1});
      await page.waitForTimeout(350);
      active=true;
      const serial=await click(label);
      await page.waitForFunction(({serial,key})=>window.__tarvokaM03Actions?.serial===serial&&window.__tarvokaM03Actions.seen[key]===true,{serial,key},{timeout:12000});
      await page.waitForTimeout(ms);
      active=false;
      const observed=await page.evaluate(()=>window.__tarvokaM03Actions);
      need(observed.seen[key]===true,'native effect receipt absent '+label);
      result.events.at(-1).seen=key;
      let best=null,bestCount=-1;
      for(const packet of packets){
        const image=crop(packet),n=changed(baseline,image);
        if(key==='sinking'&&n>=min){best=image;bestCount=n;break;}
        if(n>bestCount){best=image;bestCount=n;}
      }
      need(best&&bestCount>=min,'no actual pixel witness '+label+' ('+bestCount+')');
      store(file,best);
    }finally{
      active=false;
      await session.send('Page.stopScreencast').catch(()=>{});
      session.off('Page.screencastFrame',receive);
      await session.detach();
    }
  }
  async function restore(label,file){
    await click(label);
    await page.waitForFunction(()=>window.__tarvokaM03Actions?.stage===0&&window.__tarvokaM03Actions.action==='idle'&&!window.__tarvokaM03Actions.playing&&!window.__tarvokaM03Actions.hit_visible&&window.__tarvokaM03Actions.ship_visible,null,{timeout:12000});
    await page.waitForTimeout(650);
    const image=crop(await page.screenshot());
    need(opaqueRgbSha(image)===baselineRgb,'healthy pixels not restored '+label);
    store(file,image);
  }
  await witness('NAVEGAR','wake','navigate',100,450);
  await restore('DETENER','stopped');
  await witness('ATACAR','flash','attack',30,1000);
  await restore('DETENER','attack-restored');
  await witness('IMPACTO','bullet','bullet',20,800);
  await restore('DETENER','bullet-restored');
  await witness('EXPLOSIÓN','wave','explosive',50,1000);
  need(result.frames.bullet.rgb_sha256!==result.frames.explosive.rgb_sha256,'impact modes identical');
  await restore('DETENER','explosive-restored');
  await witness('HUNDIMIENTO','sinking','sinking',100,250);
  await page.waitForFunction(()=>window.__tarvokaM03Actions?.seen.sunk===true&&!window.__tarvokaM03Actions.ship_visible,null,{timeout:15000});
  await page.waitForTimeout(400);
  const sunk=crop(await page.screenshot());
  store('sunk',sunk);
  need(result.frames.sunk.changed_pixels>10000&&result.frames.sinking.rgb_sha256!==result.frames.sunk.rgb_sha256,'no distinct sinking endpoint');
  await restore('REPARAR','repaired');
  await restore('REINICIAR','reset');
  console.log('PASS M03 actual WebGL action pixels: eight buttons, separate effects, sinking and exact restoration');
  return result;
}

async function main(){
  selfTest();
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.M03_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.M03_EVIDENCE_DIR||'build/qa/m03-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.M03_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^[a-f0-9]{40}$/.test(manifest.source_commit)||!(/^[a-f0-9]{64}$/.test(manifest.bundle_sha256)))
    throw Error('M03 missing shared source/bundle identity');
  if(process.env.EXPECTED_SOURCE&&process.env.EXPECTED_SOURCE!==manifest.source_commit)
    throw Error('M03 source identity differs');
  if(process.env.EXPECTED_BUNDLE&&process.env.EXPECTED_BUNDLE!==manifest.bundle_sha256)
    throw Error('M03 bundle identity differs');
  const localArtSha=sha(fs.readFileSync(process.env.M03_ART_SOURCE||'scripts/ui/M03CorvetteV1.gd'));
  const localControlsSha=sha(fs.readFileSync(process.env.M03_CONTROLS_SOURCE||'scripts/ui/M03StudioControlsV1.gd'));
  const localFrameSha=sha(fs.readFileSync(process.env.M03_FRAME_SOURCE||'scripts/ui/M03StudioFrameV1.gd'));
  const identity=['source_commit','bundle_sha256','m03','m03_entry','m03_status','m03_source_sha256','m03_controls_sha256','m03_frame_sha256'];
  if(!/^V[0-9]+\.[0-9]+$/.test(manifest.m03)||manifest.m03_entry!=='?unidad=m03'||manifest.m03_status!=='EN REVISION'||
    localArtSha!==manifest.m03_source_sha256||localControlsSha!==manifest.m03_controls_sha256||localFrameSha!==manifest.m03_frame_sha256)
    throw Error('M03 manifest revision/source mismatch');
  for(const [env,key] of [['EXPECTED_M03','m03'],['EXPECTED_M03_SOURCE','m03_source_sha256'],['EXPECTED_M03_CONTROLS','m03_controls_sha256'],['EXPECTED_M03_FRAME','m03_frame_sha256']])
    if(process.env[env]&&process.env[env]!==manifest[key])throw Error('M03 expected identity mismatch: '+key);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height,alias] of [[1280,720,'m03'],[844,390,'corvette']]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(m.text()))errors.push(m.text());});
      const manifestURL=new URL('studio-version.json',base);
      manifestURL.searchParams.set('rev',manifest.source_commit);
      const served=await page.request.get(manifestURL.href,{headers:{'Cache-Control':'no-cache'},timeout:45000});
      if(!served.ok())throw Error('M03 served manifest HTTP '+served.status());
      const actual=await served.json();
      for(const key of identity)
        if(actual[key]!==manifest[key])throw Error('M03 served identity differs: '+key);
      const hashes=[],pixelHashes=[];
      for(const stage of [0,3]){
        const url=new URL(base);
        url.searchParams.set('unidad',alias);
        url.searchParams.set('rev',manifest.source_commit);
        url.searchParams.set('dano',String(stage));
        const actionGate=['V1.29','V1.30','V1.31','V1.32','V1.33','V1.34','V1.35','V1.36','V1.37','V1.38','V1.39'].includes(manifest.m03)&&width===1280&&stage===0;
        if(actionGate)url.searchParams.set('m03_actions','1');
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(stage=>window.__tarvokaM03Entry?.stage===stage,stage,{timeout:180000});
        let info=await page.evaluate(()=>window.__tarvokaM03Entry);
        let manual_selection=null;
        if(stage===0){
          const roundtrip=await checkManualSelector(page,info);
          info=roundtrip.info;
          manual_selection=roundtrip.evidence;
        }
        if(info.role!=='m03_corvette'||'V'+info.revision!==manifest.m03||info.lod!==13||
          info.stage!==stage||!info.same_selector||!info.same_viewport||
          info.factions!==9||info.damage_states!==5||info.lod_states!==3||
          !info.controls_visible||!info.controls_in_quick_panel||
          !info.generic_animation_hidden||!info.generic_faction_hidden||!info.water_visible||
          info.visible_smoke!==(stage===3)||info.visible_fire!==(stage===3)||
          info.unexpected_alpha!==0||!Number.isInteger(info.triangles)||info.triangles<=0||
          !Number.isInteger(info.visible_meshes)||info.visible_meshes<=0)
          throw Error('Incorrect real M03 model/controls: '+JSON.stringify(info));
        // Exact physical/FX inventory of the native inspection candidate.
        // Previous published V1.4 is still supported by its historic proof.
        const inventory={'V1.14':[11,2],'V1.15':[15,2],'V1.16':[15,3],'V1.17':[18,3],'V1.18':[18,3],'V1.19':[18,3],'V1.20':[18,3],'V1.21':[18,3],'V1.22':[18,3],'V1.23':[18,3],'V1.26':[18,3],'V1.27':[18,3],'V1.28':[18,3],'V1.29':[18,3],'V1.30':[18,3],'V1.31':[18,3],'V1.32':[18,3],'V1.33':[18,3],'V1.34':[18,3],'V1.35':[18,3],'V1.36':[18,3],'V1.37':[18,3],'V1.38':[18,3],'V1.39':[18,3]}[manifest.m03];
        if(manifest.m03!=='V1.4'&&!inventory)throw Error('M03 missing exact material inventory: '+manifest.m03);
        if(inventory &&
          (info.expected_fx_alpha!==inventory[0]||info.visible_fx_alpha!==(stage===3?11:0)||
           info.hull_surfaces!==inventory[1]||info.hull_normal_maps!==inventory[1]))
          throw Error('M03 material/FX identity differs: '+JSON.stringify(info));
        checkCompactInventory(info,stage);
        const panel=info.compact_panel||{};
        if(panel.state_row!==true||panel.quick_actions!==2||panel.min_touch_height<44||
          !Number.isFinite(panel.min_visible_ratio)||panel.min_visible_ratio<0.97||
          !Number.isFinite(info.frame_points)||info.frame_points<=0)
          throw Error('M03 quick controls or camera envelope invalid: '+JSON.stringify(info));
        checkFrame(info);
        if(new URL(page.url()).href!==url.href)throw Error('M03 navigation differs');
        if(!(await page.content()).includes(manifest.source_commit.slice(0,12)))throw Error('M03 served HTML source differs');
        const menu=page.locator('#tarvoka-a02-compact-nav');
        const summary=menu.locator('summary');
        if(await menu.count()!==1||!(await summary.isVisible())||await menu.getAttribute('open')!==null)
          throw Error('M03 compact menu missing');
        await summary.click();
        const entryLink=menu.locator('#tarvoka-engineer-build a[href="?unidad=m03"]');
        if(!(await entryLink.isVisible())||(await entryLink.innerText())!=='M03 Corbeta '+manifest.m03)
          throw Error('M03 versioned navigation link missing');
        await summary.click();
        if(await menu.getAttribute('open')!==null||await entryLink.isVisible())
          throw Error('M03 compact menu did not close');
        await page.waitForTimeout(1000);
        const shot=await page.screenshot({path:path.join(out,'m03-'+width+'-D'+stage+'.png')});
        const png=PNG.sync.read(shot);
        if(png.width!==width||png.height!==height)throw Error('M03 capture dimensions differ');
        if(errors.length)throw Error(errors.join('\n'));
        const rgbSha=opaqueRgbSha(png);
        hashes.push(sha(shot));
        pixelHashes.push(rgbSha);
        const action_replay=actionGate?await checkActualActions(page,info,out,PNG):null;
        if(errors.length)throw Error(errors.join('\n'));
        reports.push({width,height,stage,info,manual_selection,action_replay,errors:[...errors],url:page.url(),source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,art_sha256:localArtSha,controls_sha256:localControlsSha,frame_sha256:localFrameSha,png_sha256:sha(shot),rgb_sha256:rgbSha});
      }
      if(hashes[0]===hashes[1])throw Error('M03 D0 and D3 screenshots identical');
      checkPixelPair(pixelHashes);
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2));
    console.log('PASS M03 REAL WEBGL',manifest.source_commit,localArtSha);
  }finally{await browser.close();}
}

module.exports={opaqueRgbSha,checkPixelPair,checkFrame,checkCompactInventory,selfTest};
if(require.main===module){
  if(process.argv.includes('--self-test'))selfTest();
  else main().catch(e=>{console.error(e);process.exitCode=1;});
}
