// Actual trusted pointer/touch on the existing native ear control.
const {manifest,base,sha,snapshot,press,select,selectWithReceipt,evidence,shellToggle,rgbaDelta,bodyResourceId,dragScrollbar}=require('./check_guard_lower_face_webgl.cjs');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const out=process.env.GUARD_MODE_EVIDENCE||'build/qa/guard-ear-panel-webgl';
fs.mkdirSync(out,{recursive:true});
assert.match(manifest.guard_ear_panel_sha256,/^[a-f0-9]{64}$/);
assert.match(manifest.guard_helmet_panel_sha256,/^[a-f0-9]{64}$/);
assert.equal(sha(fs.readFileSync(process.env.GUARD_MODE_SOURCE||'scripts/ui/InfantryGuardEarPanelReview.gd')),manifest.guard_ear_panel_sha256);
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
async function concealEarControl(page,canvas,client){
  const key='ear_panel',moves=[];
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
  throw Error('could not move real mobile ear selector outside its usable clipping region');
}

function ears(e,active){
  const r=e.ear_panel;
  assert.equal(r?.active,active);assert.ok(bodyResourceId(r.actor));
  assert.deepEqual(r.parts.map(p=>p.name),['V2_OrejeraMoldeada_-1','V2_OrejeraMoldeada_1']);
  for(const [i,p] of r.parts.entries()){
    assert.equal(p.triangles,160);assert.equal(p.normal_map,active);
    assert.ok(bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id));
    assert.equal(p.mesh_id,e.head_review.parts[i+2].mesh_id);
    assert.equal(p.material_id,e.head_review.parts[i+2].material_id);
  }
  return r;
}
async function helmetToggle(page,canvas,client,mobile,active){
  const n=(await snapshot(page)).last_helmet_panel_selection?.serial||0;
  await select(page,canvas,client,mobile,'helmet_panel',out);
  await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_helmet_panel_selection?.serial||0)>n,n,{timeout:15000});
  const q=(await snapshot(page)).last_helmet_panel_selection;
  assert.deepEqual(q,{serial:n+1,requested:active,accepted:true,active,same_actor:true,same_camera:true,same_viewport:true});
  await page.waitForFunction(active=>window.__tarvokaGuardEntry?.helmet_panel?.active===active,active,{timeout:15000});
  return q;
}
async function run(page,client,mobile,width,height){
  const canvas=page.locator('canvas').first(),prefix=width+'x'+height;
  await page.addInitScript(()=>{window.__guardPointerLog=[];for(const kind of ['pointerdown','touchstart','touchmove','touchend','click'])document.addEventListener(kind,e=>{if(e.isTrusted)window.__guardPointerLog.push({kind,trusted:true,target:e.target.tagName})},{capture:true,passive:true})});
  const transfers=await watchPackage(client);
  await page.goto(base+'?unidad=g01&arte=proteccion',{waitUntil:'domcontentloaded',timeout:60000});
  await canvas.waitFor({state:'visible',timeout:180000});
  await page.waitForFunction(()=>window.__tarvokaGuardEntry?.face_finish?.parts?.length===4&&window.__tarvokaGuardControls?.role==='line',null,{timeout:180000});
  assert.equal(transfers.length,1);
  const transfer=await transfers[0];assert.ok(transfer.value,transfer.error);
  const c=await snapshot(page);
  if(c.tab!==1){await press(page,canvas,mobile,c.camera);await page.waitForFunction(()=>window.__tarvokaGuardControls?.tab===1);}
  await selectWithReceipt(page,canvas,client,mobile,'mask',out);
  for(const key of ['lower_body','head_compare','shell_compare'])await shellToggle(page,canvas,client,mobile,key,true,out);
  await select(page,canvas,client,mobile,'face_closeup',out);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true,null,{timeout:15000});
  await select(page,canvas,client,mobile,'profile',out);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.yaw===90,null,{timeout:15000});
  await helmetToggle(page,canvas,client,mobile,true);
  const camera=(await snapshot(page)).face_camera,initial=await evidence(page,'mask',5496,67);
  assert.equal(initial.helmet_panel.active,true);
  const original=ears(initial,false),holder=initial.framing.holder_normalized;
  assert.equal(original.actor,camera.actor);
  const frames=[],mode_receipts=[],helmet_receipts=[];
  let baseline,candidate,activeResources;
  const capture=async(i,active,entry,receipt,scrolls)=>{
    const state=ears(entry,active);
    assert.equal(state.actor,original.actor);
    for(const key of ['lower_body_review','shell_review','helmet_panel','mask_studio_mode','mask_surface_review'])assert.deepEqual(entry[key],initial[key]);
    assert.deepEqual(entry.head_review.parts.filter((_,i)=>i!==2&&i!==3),initial.head_review.parts.filter((_,i)=>i!==2&&i!==3));
    assert.deepEqual((await snapshot(page)).face_camera,camera);
    assert.deepEqual(entry.framing.holder_normalized,holder);
    if(active){
      for(const [i,p] of state.parts.entries()){assert.notEqual(p.mesh_id,original.parts[i].mesh_id);assert.notEqual(p.material_id,original.parts[i].material_id);}
      if(activeResources)assert.deepEqual(state,activeResources);else activeResources=state;
    }else assert.deepEqual(state,original);
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+i+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    if(!baseline)baseline=png;
    const changed=rgbaDelta(baseline,png,holder);
    if(active){assert.ok(changed>=16);if(candidate)assert.equal(rgbaDelta(candidate,png,holder),0);else candidate=png;}
    else assert.equal(changed,0);
    frames.push({file,sha256:sha(raw),active,ears:state,triangles:entry.visible_triangles,receipt,scrolls,changed,camera,other_parts:entry.head_review.parts.filter((_,i)=>i!==2&&i!==3),helmet:entry.helmet_panel});
  };
  const scroll_setup=mobile?await concealEarControl(page,canvas,client):null;
  await capture(0,false,initial,null,0);
  for(let i=1;i<=4;i++){
    const active=i%2===1, before=(await snapshot(page)).last_ear_panel_selection?.serial||0;
    const scrolls=await select(page,canvas,client,mobile,'ear_panel',out);
    if(mobile&&i===1)assert.ok(scrolls>0,'actual off-screen ear selector was not revealed');
    await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_ear_panel_selection?.serial||0)>n,before,{timeout:15000});
    const receipt=(await snapshot(page)).last_ear_panel_selection;
    assert.deepEqual(receipt,{serial:before+1,requested:active,accepted:true,active,same_actor:true,same_camera:true,same_viewport:true});
    await page.waitForFunction(active=>window.__tarvokaGuardEntry?.ear_panel?.active===active,active,{timeout:15000});
    const e=await evidence(page,'mask',5496,67);
    await capture(i,active,e,receipt,scrolls);
    if(i===1){
      const prior=(await snapshot(page)).last_head_selection;
      await select(page,canvas,client,mobile,'head_compare',out);
      await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
      assert.deepEqual((await snapshot(page)).last_head_selection,prior);
      assert.deepEqual(ears(await evidence(page,'mask',5496,67),true),activeResources);
      for(const on of [false,true]){
        const receipt=await helmetToggle(page,canvas,client,mobile,on);
        const e=await evidence(page,'mask',5496,67);
        assert.deepEqual(ears(e,true),activeResources);
        assert.equal(e.helmet_panel.active,on);
        if(on)assert.deepEqual(e.helmet_panel,initial.helmet_panel);
        assert.deepEqual((await snapshot(page)).face_camera,camera);
        helmet_receipts.push({receipt,ears:e.ear_panel,helmet:e.helmet_panel});
      }
      for(let j=1;j<=4;j++){
        const n=(await snapshot(page)).last_mask_mode_selection?.serial||0;
        await select(page,canvas,client,mobile,'mask_studio_mode',out);
        await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_mask_mode_selection?.serial||0)>n,n,{timeout:15000});
        const q=(await snapshot(page)).last_mask_mode_selection;
        assert.deepEqual([q.serial,q.previous,q.current],[n+1,j-1,j%4]);
        assert.ok(q.accepted&&q.same_actor&&q.same_camera&&q.same_viewport);
        const mode=['original','rounded','continuous','pbr'][j%4];
        await page.waitForFunction(mode=>window.__tarvokaGuardEntry?.mask_studio_mode?.mode===mode,mode,{timeout:15000});
        const x=await evidence(page,'mask',[5496,5656,5804,5804][j%4],67);
        assert.deepEqual(ears(x,true),activeResources);
        assert.deepEqual((await snapshot(page)).face_camera,camera);
        assert.deepEqual(x.helmet_panel,initial.helmet_panel);
        mode_receipts.push({receipt:q,mode,ears:x.ear_panel,helmet:x.helmet_panel,triangles:x.visible_triangles});
      }
      const x=await evidence(page,'mask',5496,67);
      assert.deepEqual(x.mask_studio_mode,initial.mask_studio_mode);
      await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
      const png=PNG.sync.read(await canvas.screenshot());
      assert.equal(rgbaDelta(candidate,png,holder),0,'mask cycle changed active ear raster');
    }
  }
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=15);
  if(mobile)assert.ok(input.some(e=>e.trusted&&e.target==='CANVAS'&&e.kind==='touchmove'));
  return {width,height,mobile,package:transfer.value,camera,holder,frames,mode_receipts,helmet_receipts,input,scroll_setup};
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
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,guard_ear_panel_sha256:manifest.guard_ear_panel_sha256,guard_helmet_panel_sha256:manifest.guard_helmet_panel_sha256,studio_base:base,rows},null,2));
    console.log('PASS GUARD EAR PANEL REAL WEBGL POINTER');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
