// Trusted pointer/touch on the independent native body finish controls.
const {manifest,base,sha,snapshot,press,select,selectWithReceipt,evidence,shellToggle,rgbaDelta,bodyResourceId,dragScrollbar}=require('./check_guard_lower_face_webgl.cjs');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const out=process.env.GUARD_MODE_EVIDENCE||'build/qa/guard-combined-body-finishes-webgl';
fs.mkdirSync(out,{recursive:true});
assert.match(manifest.guard_shoulder_panel_sha256,/^[a-f0-9]{64}$/);
assert.match(manifest.guard_helmet_panel_sha256,/^[a-f0-9]{64}$/);
for(const [key,file] of [['guard_sole_surface_sha256','InfantryGuardSoleSurfaceReview.gd'],['guard_equipment_shell_sha256','InfantryGuardEquipmentShellReview.gd']]){
  assert.match(manifest[key],/^[a-f0-9]{64}$/);
  const root=process.env.GUARD_BODY_SOURCE_ROOT||'scripts/ui';
  assert.equal(sha(fs.readFileSync(path.join(root,file))),manifest[key]);
}
async function watchPackage(client){
  const records=[],pending=new Map(),url=new URL('index.pck',base).href;
  await client.send('Network.enable',{maxTotalBufferSize:256*1024*1024,maxResourceBufferSize:128*1024*1024});
  await client.send('Network.setCacheDisabled',{cacheDisabled:true});
  await client.send('Network.setBypassServiceWorker',{bypass:true});
  client.on('Network.responseReceived',e=>{
    if(new URL(e.response.url).pathname!==new URL(url).pathname)return;
    let done;records.push(new Promise(r=>done=r));pending.set(e.requestId,{done,r:e.response});
  });
  client.on('Network.loadingFailed',e=>{const p=pending.get(e.requestId);if(p){pending.delete(e.requestId);p.done({error:e.errorText});}});
  client.on('Network.loadingFinished',e=>{
    const p=pending.get(e.requestId);if(!p)return;pending.delete(e.requestId);
    (async()=>{
      assert.equal(p.r.url,url);assert.equal(p.r.status,200);
      assert.ok(!p.r.fromDiskCache&&!p.r.fromPrefetchCache&&!p.r.fromServiceWorker);
      const body=await client.send('Network.getResponseBody',{requestId:e.requestId});
      assert.equal(body.base64Encoded,true);
      const bytes=Buffer.from(body.body,'base64');
      assert.ok(bytes.length>0&&bytes.length<=128*1024*1024);
      assert.equal(sha(bytes),manifest.bundle_sha256);
      return {url,sha256:sha(bytes),bytes:bytes.length};
    })().then(value=>p.done({value}),error=>p.done({error:String(error)}));
  });
  return records;
}
async function concealControl(page,canvas,client,key){
  const moves=[];
  const usable=(c,b)=>{
    const v=c.buttons[key].visible;
    return Array.isArray(v)&&v.length===4&&v.every(Number.isFinite)&&v.every(x=>x>=-.001&&x<=1.001)&&(v[3]-v[1])*b.height>=12&&(v[2]-v[0])*b.width>=12;
  };
  const first=await snapshot(page),b=await canvas.boundingBox();
  assert.ok(first.buttons[key]&&b);
  const bar=first.scrollbar, max=bar.max-bar.page;
  const preferred=(bar.value-bar.min>=max-bar.value)?-1:1;
  for(const dir of [preferred,-preferred]){
    for(let attempt=0;attempt<12;attempt++){
      const c=await snapshot(page),box=await canvas.boundingBox();
      if(!usable(c,box))return {initial:first.buttons[key],final:c.buttons[key],moves};
      const s=c.scrollbar,remaining=dir===1?s.max-s.page-s.value:s.value-s.min;
      if(remaining<=1)break;
      const trace={dir,before:s,buttonBefore:c.buttons[key].full};
      trace.drag=await dragScrollbar(client,s,box,dir);
      await page.waitForFunction(({v,d})=>d*(window.__tarvokaGuardControls.scrollbar.value-v)>.1,{v:s.value,d:dir},{timeout:5000});
      const next=await snapshot(page);
      trace.after=next.scrollbar;trace.buttonAfter=next.buttons[key].full;
      assert.ok(dir*(trace.buttonBefore[1]-trace.buttonAfter[1])>0);
      moves.push(trace);
    }
  }
  throw Error('could not move real mobile shoulder selector outside its usable clipping region');
}

async function toggle(page,canvas,client,mobile,key,active){
  const receiptKey='last_'+key+'_selection',n=(await snapshot(page))[receiptKey]?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,key,out);
  await page.waitForFunction(({receiptKey,n})=>(window.__tarvokaGuardControls?.[receiptKey]?.serial||0)>n,{receiptKey,n},{timeout:15000});
  const receipt=(await snapshot(page))[receiptKey];
  assert.deepEqual(receipt,{serial:n+1,requested:active,accepted:true,active,same_actor:true,same_camera:true,same_viewport:true});
  await page.waitForFunction(({key,active})=>window.__tarvokaGuardEntry?.[key]?.active===active,{key,active},{timeout:15000});
  return {receipt,scrolls};
}
const layerKeys=['helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile','shoulder_panel'];
const independentKeys=['lower_body_review','shell_review','head_review',...layerKeys,'mask_studio_mode','mask_surface_review','armor_finish','pack_finish'];
const states=[[false,false],[true,false],[true,true],[false,true],[false,false],[false,true],[true,true],[true,false],[false,false]];
const toggles=['sole_surface','equipment_shell','sole_surface','equipment_shell','equipment_shell','sole_surface','equipment_shell','sole_surface'];
function detail(e,key,on){
  const p=e[key],sole=key==='sole_surface';
  assert.equal(p.active,on);assert.ok(bodyResourceId(p.actor));
  assert.deepEqual(p.parts.map(q=>q.name),sole?['V2_Suela_-1','V2_Suela_1']:['ReceptorFusil','CulataFusil','OpticaFusil','V2_GuardamanosFusil']);
  for(const [i,q] of p.parts.entries()){
    assert.equal(q.triangles,sole?64:(on&&i<3?44:12));
    assert.ok(bodyResourceId(q.mesh_id)&&bodyResourceId(q.material_id));
    for(const k of ['normal_map','albedo_map','roughness_map'])assert.equal(q[k],on);
    if(!sole)assert.equal(q.contact,i===3);
  }
  if(sole)assert.deepEqual(p.hardware.map(q=>q.visible),[true,true,false,true,true,true,false,true]);
  else assert.equal(p.triangle_delta,on?96:0);
  assert.equal(p.hardware.length,sole?8:7);
  assert.ok(p.hardware.every(q=>bodyResourceId(q.id)&&bodyResourceId(q.mesh_id)&&bodyResourceId(q.material_id)));
  assert.equal(new Set(p.hardware.map(q=>q.id)).size,p.hardware.length);
  return p;
}
async function run(page,client,mobile,width,height){
  const canvas=page.locator('canvas').first(),prefix=width+'x'+height;
  await page.addInitScript(()=>{window.__guardPointerLog=[];for(const kind of ['pointerdown','touchstart','touchmove','touchend','click'])document.addEventListener(kind,e=>{if(e.isTrusted)window.__guardPointerLog.push({kind,trusted:true,target:e.target.tagName})},{capture:true,passive:true})});
  const transfers=await watchPackage(client);
  await page.goto(base+'?unidad=g01&arte=proteccion',{waitUntil:'domcontentloaded',timeout:60000});
  await canvas.waitFor({state:'visible',timeout:180000});
  await page.waitForFunction(()=>window.__tarvokaGuardEntry?.face_finish?.parts?.length===4&&window.__tarvokaGuardControls?.role==='line',null,{timeout:180000});
  assert.equal(transfers.length,1);const transfer=await transfers[0];assert.ok(transfer.value,transfer.error);
  const c=await snapshot(page);
  if(c.tab!==1){await press(page,canvas,mobile,c.camera);await page.waitForFunction(()=>window.__tarvokaGuardControls?.tab===1);}
  await selectWithReceipt(page,canvas,client,mobile,'mask',out);
  for(const key of ['lower_body','head_compare','shell_compare'])await shellToggle(page,canvas,client,mobile,key,true,out);
  for(const key of layerKeys)await toggle(page,canvas,client,mobile,key,true);
  await select(page,canvas,client,mobile,'front',out);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.yaw===180&&window.__tarvokaGuardControls?.face_camera?.active===false,null,{timeout:15000});
  const initial=await evidence(page,'mask',5496,67),camera=(await snapshot(page)).face_camera;
  const holder=initial.framing.holder_normalized;
  const independent=e=>Object.fromEntries(independentKeys.map(k=>[k,e[k]]));
  const unchanged=independent(initial);
  for(const k of layerKeys)assert.equal(unchanged[k].active,true);
  const keys=['sole_surface','equipment_shell'],resources={},rasters={},frames=[];
  const scroll_setup=mobile?await concealControl(page,canvas,client,'sole_surface'):null;
  let previous=null;
  for(let i=0;i<states.length;i++){
    const state=states[i],key=i?toggles[i-1]:null;
    let receipt=null,scrolls=0;
    if(key){({receipt,scrolls}=await toggle(page,canvas,client,mobile,key,state[keys.indexOf(key)]));if(mobile&&i===1)assert.ok(scrolls>0);}
    const e=await evidence(page,'mask',5496+(state[1]?96:0),67);
    assert.deepEqual(independent(e),unchanged);
    assert.deepEqual((await snapshot(page)).face_camera,camera);
    assert.deepEqual(e.framing.holder_normalized,holder);
    const details={};
    for(const [k,n] of keys.entries()){
      const p=detail(e,n,state[k]);assert.equal(p.actor,camera.actor);
      const resourceKey=n+':'+state[k];
      if(resources[resourceKey])assert.deepEqual(p,resources[resourceKey]);else resources[resourceKey]=p;
      const original=resources[n+':false'];
      assert.deepEqual(p.hardware,original.hardware);
      if(state[k])for(const [index,q] of p.parts.entries()){
        assert.notEqual(q.material_id,original.parts[index].material_id);
        if(n==='equipment_shell'&&q.contact)assert.equal(q.mesh_id,original.parts[index].mesh_id);
        else assert.notEqual(q.mesh_id,original.parts[index].mesh_id);
      }
      details[n]=p;
    }
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+i+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    const id=state.map(Number).join('');
    const changed=previous?rgbaDelta(previous,png,holder):0;
    if(i)assert.ok(changed>=16,'no visible raster change for '+key);
    if(rasters[id])assert.equal(rgbaDelta(rasters[id],png,holder),0,'state raster not restored '+id);else rasters[id]=png;
    previous=png;
    frames.push({file,sha256:sha(raw),state,key,receipt,scrolls,changed,camera,details,independent:independent(e),triangles:e.visible_triangles,meshes:e.visible_meshes,transparent:e.transparent_surfaces});
  }
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=18);
  if(mobile)assert.ok(input.some(e=>e.trusted&&e.target==='CANVAS'&&e.kind==='touchmove'));
  return {width,height,mobile,package:transfer.value,camera,holder,frames,input,scroll_setup};
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  try{
    for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];page.on('pageerror',e=>errors.push(String(e)));page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed/i.test(m.text()))errors.push(m.text());});
      try{
        rows.push(await run(page,await page.context().newCDPSession(page),mobile,width,height));
        assert.equal(errors.length,0,errors.join('\n'));
      }catch(e){
        fs.writeFileSync(path.join(out,width+'x'+height+'_failure.json'),JSON.stringify({error:String(e),errors,last:await snapshot(page).catch(()=>null)},null,2));
        throw e;
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,guard_sole_surface_sha256:manifest.guard_sole_surface_sha256,guard_equipment_shell_sha256:manifest.guard_equipment_shell_sha256,guard_studio_sha256:manifest.guard_studio_sha256,guard_shoulder_panel_sha256:manifest.guard_shoulder_panel_sha256,guard_pack_textile_sha256:manifest.guard_pack_textile_sha256,guard_chest_panel_sha256:manifest.guard_chest_panel_sha256,guard_visor_laminate_sha256:manifest.guard_visor_laminate_sha256,guard_ear_panel_sha256:manifest.guard_ear_panel_sha256,guard_helmet_panel_sha256:manifest.guard_helmet_panel_sha256,studio_base:base,rows},null,2));
    console.log('PASS GUARD COMBINED BODY FINISHES REAL WEBGL POINTER');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
