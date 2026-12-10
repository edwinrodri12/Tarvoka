// Focused real pointer audit on the actual shared native scene.
// Reuse the already certified clipping, scrollbar and gesture contracts.
const {manifest,base,sha,snapshot,press,select,selectWithReceipt,evidence,shellToggle,rgbaDelta,bodyResourceId,dragScrollbar}=require('./check_guard_lower_face_webgl.cjs');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const out=process.env.GUARD_MODE_EVIDENCE||'build/qa/guard-mask-studio-webgl';
fs.mkdirSync(out,{recursive:true});
assert.match(manifest.guard_mask_studio_modes_sha256,/^[0-9a-f]{64}$/);
assert.equal(sha(fs.readFileSync(process.env.GUARD_MODE_SOURCE||'scripts/ui/InfantryGuardMaskStudioModes.gd')),manifest.guard_mask_studio_modes_sha256);

// Use the dedicated CDP buffer from the A08 cache-failure diagnosis;
// check the completed native transfer, not an independent fetch.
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
function parts(e,mode){
  const r=e.mask_studio_mode;
  assert.equal(r?.mode,mode);assert.ok(bodyResourceId(r.actor));
  assert.deepEqual(r.parts.map(p=>p.name),['V2_Mejilla_-1','V2_Mejilla_1','V2_ProteccionBarbilla']);
  assert.deepEqual(r.parts.map(p=>p.triangles),mode==='original'?[80,80,44]:mode==='rounded'?[160,160,44]:[160,160,192]);
  assert.deepEqual(r.parts.map(p=>p.normal_map),[false,false,mode==='pbr']);
  assert.ok(r.parts.every(p=>bodyResourceId(p.mesh_id)&&bodyResourceId(p.material_id)));
  return r;
}
// Move the real mobile sidebar away from the selector before the first
// selection. Earlier controls may leave it already visible.
async function concealModeControl(page,canvas,client){
  const key='mask_studio_mode',moves=[];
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
  throw Error('could not move real mobile selector outside its usable clipping region');
}
async function run(page,client,mobile,width,height){
  const canvas=page.locator('canvas').first(),prefix=width+'x'+height;
  await page.addInitScript(()=>{window.__guardPointerLog=[];for(const kind of ['pointerdown','touchstart','touchmove','touchend','click'])document.addEventListener(kind,e=>{if(e.isTrusted)window.__guardPointerLog.push({kind,trusted:true,target:e.target.tagName})},{capture:true,passive:true})});
  const transfers=await watchPackage(client);
  await page.goto(base+'?unidad=g01&arte=proteccion',{waitUntil:'domcontentloaded',timeout:60000});
  await canvas.waitFor({state:'visible',timeout:180000});
  await page.waitForFunction(()=>window.__tarvokaGuardEntry?.face_finish?.parts?.length===4&&window.__tarvokaGuardControls?.role==='line',null,{timeout:180000});
  assert.equal(transfers.length,1,'one actual native PCK transfer');
  const transfer=await transfers[0];assert.ok(transfer.value,transfer.error);
  const c=await snapshot(page);
  if(c.tab!==1){await press(page,canvas,mobile,c.camera);await page.waitForFunction(()=>window.__tarvokaGuardControls?.tab===1);}
  await selectWithReceipt(page,canvas,client,mobile,'mask',out);
  for(const key of ['lower_body','head_compare','shell_compare'])await shellToggle(page,canvas,client,mobile,key,true,out);
  await select(page,canvas,client,mobile,'face_closeup',out);
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.face_camera?.active===true&&window.__tarvokaGuardEntry?.framing?.face_focus===true,null,{timeout:15000});
  const initial=await evidence(page,'mask',5496,67),original=parts(initial,'original');
  const camera=(await snapshot(page)).face_camera,holder=initial.framing.holder_normalized;
  const modes=['original','rounded','continuous','pbr'],budgets=[5496,5656,5804,5804],frames=[],resources=new Map();
  let baseline,previous;
  const capture=async(index,mode,entry,receipt,scrolls)=>{
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=prefix+'_'+index+'_'+mode+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    const state=parts(entry,mode);
    if(resources.has(mode))assert.deepEqual(state,resources.get(mode));else resources.set(mode,state);
    assert.deepEqual((await snapshot(page)).face_camera,camera);
    for(const key of ['lower_body_review','head_review','shell_review'])assert.deepEqual(entry[key],initial[key]);
    assert.deepEqual(entry.framing.holder_normalized,holder);
    if(!baseline)baseline=png;
    const changed=rgbaDelta(baseline,png,holder);
    if(mode==='original')assert.equal(changed,0);else assert.ok(changed>=16);
    if(previous)assert.ok(rgbaDelta(previous,png,holder)>=16,'adjacent modes must differ');
    previous=png;
    frames.push({file,sha256:sha(raw),mode,parts:state.parts,triangles:entry.visible_triangles,receipt,scrolls,changed,camera});
  };
  const scroll_setup=mobile?await concealModeControl(page,canvas,client):null;
  await capture(0,'original',initial,null,0);
  for(let i=1;i<=8;i++){
    const mode=modes[i%4],before=(await snapshot(page)).last_mask_mode_selection?.serial||0;
    const scrolls=await select(page,canvas,client,mobile,'mask_studio_mode',out);
    if(mobile&&i===1)assert.ok(scrolls>0,'first mask selection must reveal the off-screen control');
    await page.waitForFunction(n=>(window.__tarvokaGuardControls?.last_mask_mode_selection?.serial||0)>n,before,{timeout:15000});
    const receipt=(await snapshot(page)).last_mask_mode_selection;
    assert.deepEqual([receipt.serial,receipt.previous,receipt.current],[before+1,(i-1)%4,i%4]);
    assert.ok(receipt.accepted&&receipt.same_actor&&receipt.same_camera&&receipt.same_viewport);
    await page.waitForFunction(mode=>window.__tarvokaGuardEntry?.mask_studio_mode?.mode===mode,mode,{timeout:15000});
    const entry=await evidence(page,'mask',budgets[i%4],67);
    await capture(i,mode,entry,receipt,scrolls);
  }
  assert.deepEqual(parts(await evidence(page,'mask',5496,67),'original'),original);
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.trusted&&e.target==='CANVAS'&&e.kind===(mobile?'touchstart':'pointerdown')).length>=13);
  if(mobile)assert.ok(input.some(e=>e.trusted&&e.target==='CANVAS'&&e.kind==='touchmove'));
  return {width,height,mobile,package:transfer.value,holder,camera,frames,input,scroll_setup};
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  try{
    for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed/i.test(m.text()))errors.push(m.text());});
      try{
        const client=await page.context().newCDPSession(page);
        rows.push(await run(page,client,mobile,width,height));
        assert.equal(errors.length,0,errors.join('\n'));
      }catch(e){
        fs.writeFileSync(path.join(out,width+'x'+height+'_failure.json'),JSON.stringify({error:String(e),errors,last:await snapshot(page).catch(()=>null)},null,2));
        await page.locator('canvas').first().screenshot({path:path.join(out,width+'x'+height+'_failure.png'),timeout:5000}).catch(()=>{});
        throw e;
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,guard_mask_studio_modes_sha256:manifest.guard_mask_studio_modes_sha256,studio_base:base,rows},null,2));
    console.log('PASS GUARD FOUR NATIVE MASK STUDIO MODES REAL WEBGL POINTER');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
