// Trusted pointer/touch on the native leg PBR selector.
const {manifest,base,sha,snapshot,press,select,selectWithReceipt,evidence,shellToggle,rgbaDelta,bodyResourceId,dragScrollbar}=require('./check_guard_lower_face_webgl.cjs');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const out=process.env.GUARD_MODE_EVIDENCE||'build/qa/guard-integrated-lower-webgl';
fs.mkdirSync(out,{recursive:true});
assert.match(manifest.guard_shoulder_panel_sha256,/^[a-f0-9]{64}$/);
assert.match(manifest.guard_helmet_panel_sha256,/^[a-f0-9]{64}$/);
for(const [key,file] of [['guard_leg_panel_sha256','InfantryGuardLegPanelReview.gd'],['guard_lower_body_sha256','InfantryGuardLowerBodyReview.gd'],['guard_uniform_textile_sha256','InfantryGuardUniformTextileReview.gd'],['guard_knee_badge_sha256','InfantryGuardKneeBadgeReview.gd'],['guard_studio_sha256','BastionStudioAdapter.gd']]){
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
  throw Error('could not move real mobile leg selector outside its usable clipping region');
}

async function toggle(page,canvas,client,mobile,key,active){
  const receiptKey='last_'+key+'_selection',n=(await snapshot(page))[receiptKey]?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,key,out);
  await page.waitForFunction(({receiptKey,n})=>(window.__tarvokaGuardControls?.[receiptKey]?.serial||0)>n,{receiptKey,n},{timeout:15000});
  const receipt=(await snapshot(page))[receiptKey];
  assert.deepEqual(receipt,{serial:n+1,requested:active,accepted:true,active,same_actor:true,same_camera:true,same_viewport:true});
  await page.waitForFunction(({key,active})=>(['leg_panel','uniform_textile','knee_badge'].includes(key)?window.__tarvokaGuardControls?.leg_panel?.active:window.__tarvokaGuardEntry?.[key]?.active)===active,{key,active},{timeout:15000});
  return {receipt,scrolls};
}
const layerKeys=['helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile','shoulder_panel'];
const keys=['leg_panel','uniform_textile','knee_badge'];
const names=[['Rodillera_-1','Rodillera_1','BolsilloPierna_-1','BolsilloPierna_1'],['V2_MusloTaper_-1','V2_MusloTaper_1','V2_PantorrillaTaper_-1','V2_PantorrillaTaper_1'],['V3_IdentidadRodillaMapa_-1','V3_IdentidadRodillaMapa_1']];
function details(snap,mask,actor){
  const result={};
  for(const [i,key] of keys.entries()){
    const d=snap[key],on=!!(mask&(1<<i));
    assert.equal(d.actor,actor);assert.equal(d.active,on);
    assert.deepEqual(d.parts.map(p=>p.name),names[i]);
    for(const p of d.parts){
      assert.ok(bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
      assert.equal(p.triangles,i===1?72:44);
      for(const k of ['normal_map','albedo_map','roughness_map'])assert.equal(p[k],i===2?false:on);
      assert.ok(p.position.every(Number.isFinite));
      if(i>0)assert.ok(bodyResourceId(p.id)&&p.size.every(x=>Number.isFinite(x)&&x>0)&&p.color.length===4);
    }
    result[key]=d;
  }
  return result;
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
  const initial=await evidence(page,'mask',5496,67),camera=(await snapshot(page)).face_camera,holder=initial.framing.holder_normalized;
  const stableKeys=['shell_review','head_review',...layerKeys,'mask_studio_mode','mask_surface_review','armor_finish','pack_finish','equipment_shell'];
  const independent=e=>Object.fromEntries(stableKeys.map(k=>[k,e[k]]));
  const unchanged=independent(initial);
  const states=[0,1,3,2,6,7,5,4,0,4,5,7,6,2,3,1,0],resources={},rasters={},frames=[];
  let previous=null;
  const scroll_setup=mobile?await concealControl(page,canvas,client,'leg_panel'):null;
  for(let i=0;i<states.length;i++){
    const state=states[i];let receipt=null,scrolls=0,key=null;
    if(i){const bit=state^states[i-1];key=keys[Math.log2(bit)];({receipt,scrolls}=await toggle(page,canvas,client,mobile,key,!!(state&bit)));if(mobile&&i===1)assert.ok(scrolls>0);}
    const snap=await snapshot(page);
    const d=details(snap,state,camera.actor);
    const e=await evidence(page,'mask',5496,67);
    assert.deepEqual(independent(e),unchanged);assert.deepEqual(snap.face_camera,camera);assert.deepEqual(e.framing.holder_normalized,holder);
    for(const [j,k] of keys.entries()){
      const slot=k+':'+!!(state&(1<<j));
      const parts=d[k].parts;
      if(resources[slot])assert.deepEqual(parts,resources[slot]);else resources[slot]=parts;
      const orig=resources[k+':false'];
      for(const [n,p] of parts.entries()){
        const q=orig[n];assert.equal(p.name,q.name);
        if(state&(1<<j)){assert.notEqual(p.mesh_id,q.mesh_id);if(j===2){assert.equal(p.material_id,q.material_id);assert.deepEqual(p.color,q.color);assert.deepEqual(p.size.slice(0,2),q.size.slice(0,2));assert.ok(Math.abs(p.size[2]/q.size[2]-.55)<1e-5);}else assert.notEqual(p.material_id,q.material_id);}
      }
    }
    // The leg hardware is live, not canonical: its knee plate resources must
    // follow the separately toggled badge mesh exactly.
    for(let j=0;j<2;j++){const q=d.knee_badge.parts[j],p=d.leg_panel.hardware[j+1];assert.equal(p.id,q.id);assert.equal(p.mesh_id,q.mesh_id);assert.equal(p.material_id,q.material_id);}
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+i+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    const changed=previous?rgbaDelta(previous,png,holder):0;if(i)assert.ok(changed>=16,'no real lower layer raster change');
    if(rasters[state])assert.equal(rgbaDelta(rasters[state],png,holder),0,'state failed exact restore '+state);else rasters[state]=png;
    previous=png;frames.push({file,sha256:sha(raw),state,key,receipt,scrolls,changed,camera,detail:d,independent:independent(e),triangles:e.visible_triangles,meshes:e.visible_meshes,transparent:e.transparent_surfaces});
  }
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=26);
  if(mobile)assert.ok(input.some(e=>e.trusted&&e.target==='CANVAS'&&e.kind==='touchmove'));
  return {width,height,mobile,package:transfer.value,camera,holder,frames,input,scroll_setup};
}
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
  throw Error('could not move real mobile leg selector outside its usable clipping region');
}

async function toggle(page,canvas,client,mobile,key,active){
  const receiptKey='last_'+key+'_selection',n=(await snapshot(page))[receiptKey]?.serial||0;
  const scrolls=await select(page,canvas,client,mobile,key,out);
  await page.waitForFunction(({receiptKey,n})=>(window.__tarvokaGuardControls?.[receiptKey]?.serial||0)>n,{receiptKey,n},{timeout:15000});
  const receipt=(await snapshot(page))[receiptKey];
  assert.deepEqual(receipt,{serial:n+1,requested:active,accepted:true,active,same_actor:true,same_camera:true,same_viewport:true});
  await page.waitForFunction(({key,active})=>(key==='leg_panel'?window.__tarvokaGuardControls?.leg_panel?.active:window.__tarvokaGuardEntry?.[key]?.active)===active,{key,active},{timeout:15000});
  return {receipt,scrolls};
}
const layerKeys=['helmet_panel','ear_panel','visor_laminate','chest_panel','pack_textile','shoulder_panel'];
const names=['Rodillera_-1','Rodillera_1','BolsilloPierna_-1','BolsilloPierna_1'];
function detail(d,active,actor){
  assert.equal(d.active,active);assert.equal(d.actor,actor);
  assert.deepEqual(d.parts.map(p=>p.name),names);
  for(const [i,p] of d.parts.entries()){
    assert.ok(bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
    assert.equal(p.triangles,44);
    for(const k of ['normal_map','albedo_map','roughness_map'])assert.equal(p[k],active);
    assert.ok(p.position.length===3&&p.position.every(Number.isFinite));
    if(active&&i>=2){assert.ok(p.shift>=.005&&p.shift<=.035&&p.clearance>=.01999&&p.overlap>=.015);}
    else assert.deepEqual([p.shift,p.clearance,p.overlap],[0,0,0]);
  }
  assert.equal(d.hardware.length,3);
  assert.ok(d.hardware.every(p=>p.visible&&bodyResourceId(p.id)&&bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id)));
  return d;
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
  const stableKeys=['shell_review','head_review',...layerKeys,'mask_studio_mode','mask_surface_review','armor_finish','pack_finish','sole_surface','equipment_shell'];
  const independent=e=>Object.fromEntries(stableKeys.map(k=>[k,e[k]]));
  const layout=e=>{
    const f=e.framing;
    assert.deepEqual(f.holder_normalized,holder);
    assert.equal(f.camera_size,camera.size);
    assert.equal(f.face_focus,false);
    for(const k of ['width_ratio','height_ratio','center_x_ratio','center_y_ratio'])assert.ok(Number.isFinite(f[k]));
    assert.ok(f.width_ratio>0&&f.width_ratio<=1&&f.height_ratio>0&&f.height_ratio<=1);
    assert.ok(Math.abs(f.center_x_ratio)+f.width_ratio/2<=.55&&Math.abs(f.center_y_ratio)+f.height_ratio/2<=.55);
    for(const q of e.contacts)for(const k of ['palm_error','wrist_error','elbow_error'])assert.ok(Number.isFinite(q[k])&&q[k]>=0&&q[k]<1e-5);
    return f;
  };
  const unchanged=independent(initial),baseBody=initial.lower_body_review;
  assert.ok(baseBody.active&&baseBody.parts.length===5);
  for(const k of layerKeys)assert.equal(unchanged[k].active,true);
  const resources={},rasters={},frames=[];
  const scroll_setup=mobile?await concealControl(page,canvas,client,'leg_panel'):null;
  let previous=null;
  for(let i=0;i<5;i++){
    const active=i%2===1;
    let receipt=null,scrolls=0;
    if(i){({receipt,scrolls}=await toggle(page,canvas,client,mobile,'leg_panel',active));if(mobile&&i===1)assert.ok(scrolls>0);}
    await page.waitForFunction(()=>{
      const d=window.__tarvokaGuardControls?.leg_panel,body=window.__tarvokaGuardEntry?.lower_body_review;
      return d?.parts?.length===4&&body?.parts?.length===5&&d.parts.every(p=>body.parts.some(q=>q.name===p.name&&q.mesh_id===p.mesh_id&&q.material_id===p.material_id));
    },null,{timeout:15000});
    const e=await evidence(page,'mask',5496,67),snap=await snapshot(page);
    assert.deepEqual(independent(e),unchanged);assert.deepEqual(snap.face_camera,camera);const framing=layout(e);
    const d=detail(snap.leg_panel,active,camera.actor),id=String(active);
    if(resources[id])assert.deepEqual(d,resources[id]);else resources[id]=d;
    const orig=resources.false;
    assert.deepEqual(d.hardware,orig.hardware);
    for(const [j,p] of d.parts.entries()){
      const q=orig.parts[j],a=e.lower_body_review.parts.find(x=>x.name===p.name);
      assert.ok(a);assert.equal(a.mesh_id,p.mesh_id);assert.equal(a.material_id,p.material_id);
      if(active){
        assert.notEqual(p.mesh_id,q.mesh_id);assert.notEqual(p.material_id,q.material_id);
        assert.deepEqual(p.position.slice(1),q.position.slice(1));
        assert.ok(Math.abs(p.position[0]-q.position[0]-(j>=2?(j===2?-p.shift:p.shift):0))<1e-5);
      }
    }
    const belt=e.lower_body_review.parts.find(x=>x.name==='FaccionCinturon');
    assert.deepEqual(belt,baseBody.parts.find(x=>x.name==='FaccionCinturon'));
    if(!active)assert.deepEqual(e.lower_body_review,baseBody);
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+i+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    const changed=previous?rgbaDelta(previous,png,holder):0;
    if(i)assert.ok(changed>=16,'missing rendered leg change');
    if(rasters[id])assert.equal(rgbaDelta(rasters[id],png,holder),0,'not exact restored '+id);else rasters[id]=png;
    previous=png;
    frames.push({file,sha256:sha(raw),active,receipt,scrolls,changed,camera,detail:d,independent:independent(e),lower_body:e.lower_body_review,framing,contacts:e.contacts,triangles:e.visible_triangles,meshes:e.visible_meshes,transparent:e.transparent_surfaces});
  }
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=14);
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
      try{rows.push(await run(page,await page.context().newCDPSession(page),mobile,width,height));assert.equal(errors.length,0,errors.join(' '));}
      catch(e){fs.writeFileSync(path.join(out,width+'x'+height+'_failure.json'),JSON.stringify({error:String(e),errors,last:await snapshot(page).catch(()=>null)},null,2));throw e;}
      finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({...manifest,studio_base:base,rows},null,2));
    console.log('PASS GUARD INTEGRATED LOWER WEBGL POINTER');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
