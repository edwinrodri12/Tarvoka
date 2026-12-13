// Real browser pointer input; read-only game evidence; no direct state mutation.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {manifest,base,sha,snapshot,press,select,evidence,rgbaDelta}=require('./check_guard_lower_face_webgl.cjs');
const out='build/qa/guard-body-preset-webgl';
fs.mkdirSync(out,{recursive:true});
assert.equal(base,'http://127.0.0.1:8139/');
for(const [key,file] of Object.entries({
  guard_preset_sha256:'scripts/ui/InfantryGuardBodyPreset.gd',
  guard_arm_sha256:'scripts/ui/InfantryGuardArmTextileReview.gd',
  guard_studio_sha256:'scripts/ui/BastionStudioAdapter.gd',
  guard_pointer_replay_sha256:'tools/check_guard_lower_face_webgl.cjs',
  guard_preset_replay_sha256:__filename
}))assert.equal(manifest[key],sha(fs.readFileSync(file)),key+' provenance');
const FULL=4095,ARM=2048,PBR=2|4|8|16|32|64|128|512|2048;
// Godot serializes ObjectID as signed int64; RefCounted resources have
// the high bit set. Compare strings, not lossy JavaScript Number values.
function resourceId(value){
  if(typeof value!=='string'||!(/^-?[1-9][0-9]{0,18}$/).test(value)||value.trim()!==value)return false;
  const n=BigInt(value);
  return n>=-(1n<<63n)&&n<(1n<<63n);
}
for(const value of ['1','623592350645','-9223371395763788952','-9223372036854775808','9223372036854775807'])assert.ok(resourceId(value),value);
for(const value of ['','0','-0','01','+1','1.0',' 1','1\n','9223372036854775808','-9223372036854775809',1])assert.ok(!resourceId(value),String(value));
async function run(page,width,height,mobile){
  const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed/i.test(m.text()))errors.push(m.text())});
  await page.addInitScript(()=>{window.__guardPointerLog=[];for(const kind of ['pointerdown','touchstart','touchmove','touchend','click'])document.addEventListener(kind,e=>{if(e.isTrusted)window.__guardPointerLog.push({kind,trusted:true,target:e.target.tagName})},{capture:true,passive:true})});
  await page.goto(base+'?unidad=g01&arte=proteccion',{waitUntil:'domcontentloaded',timeout:60000});
  const canvas=page.locator('canvas').first();
  await canvas.waitFor({state:'visible',timeout:180000});
  await page.waitForFunction(()=>window.__tarvokaGuardControls?.body_preset?.available===true&&window.__tarvokaGuardEntry?.face_finish?.parts?.length===4,null,{timeout:180000});
  const client=await page.context().newCDPSession(page);
  const first=await snapshot(page);
  if(first.tab!==1){await press(page,canvas,mobile,first.camera);await page.waitForFunction(()=>window.__tarvokaGuardControls?.tab===1);}
  const original=await evidence(page,'protection',5508);
  const start=await snapshot(page), holder=original.framing.holder_normalized;
  const owner=start.body_preset.actor,camera=start.face_camera;
  assert.ok(resourceId(owner),'invalid actor identity');assert.equal(start.body_preset.mask,0);
  assert.equal(start.body_preset.active,false);assert.equal(start.body_preset.full_mask,FULL);
  assert.ok(camera?.available&&!camera.active);
  const armOriginal=start.arm_textile.parts;
  assert.equal(armOriginal.length,4);
  const originalParts=original.body_preset_resources.parts;
  assert.equal(originalParts.length,29);
  assert.equal(original.body_preset_resources.unique_textures,0);
  const frames=[];let baseline,warm,armOnly,warmResources,armResources;
  const steps=[
    ['original',null,0,false],['full','body_preset',FULL,true],
    ['restored','body_preset',0,false],['arm','arm_textile',ARM,false],
    ['mixed_full','body_preset',FULL,true],['mixed_restored','body_preset',ARM,false],
    ['final','arm_textile',0,false]
  ];
  for(const [name,key,mask,presetActive] of steps){
    let receipt=null,scrolls=0;
    if(key){
      const field=key==='body_preset'?'last_body_preset_selection':'last_arm_textile_selection';
      const prior=await snapshot(page),serial=prior[field]?.serial||0;
      scrolls=await select(page,canvas,client,mobile,key,out);
      await page.waitForFunction(({field,serial})=>(window.__tarvokaGuardControls?.[field]?.serial||0)>serial,{field,serial},{timeout:30000});
      receipt=(await snapshot(page))[field];
      assert.equal(receipt.serial,serial+1);assert.equal(receipt.actor,owner);
      assert.equal(receipt.accepted,true);
      for(const k of ['same_actor','same_camera','same_viewport'])assert.equal(receipt[k],true);
      assert.equal(receipt.requested,key==='body_preset'?presetActive:mask===ARM);
      if(key==='body_preset'){
        assert.equal(receipt.before_mask,prior.body_preset.mask);assert.equal(receipt.after_mask,mask);
        assert.equal(receipt.active,presetActive);
      }else assert.equal(receipt.active,mask===ARM);
    }
    await page.waitForFunction(({mask,presetActive})=>window.__tarvokaGuardControls?.body_preset?.mask===mask&&window.__tarvokaGuardControls?.body_preset?.active===presetActive,{mask,presetActive},{timeout:30000});
    const e=await evidence(page,'protection',5508+(mask===FULL?212:0));
    const resources=await page.waitForFunction(({mask,owner})=>{const r=window.__tarvokaGuardEntry?.body_preset_resources;return r?.mask===mask&&r.actor===owner?r:false;},{mask,owner},{timeout:30000}).then(h=>h.jsonValue());
    assert.equal(resources.parts.length,29);
    assert.equal(resources.unique_textures,mask===FULL?39:mask===ARM?6:0);
    for(let i=0;i<29;i++){
      const part=resources.parts[i],prior=originalParts[i];
      for(const k of ['name','owner_mask','id','color'])assert.deepEqual(part[k],prior[k]);
      assert.equal(part.opaque,true);
      for(const k of ['id','mesh','material'])assert.ok(resourceId(part[k]),name+' '+part.name+' '+k+': '+part[k]);
      assert.equal(part.maps.length,3);
      assert.ok(part.maps.every(id=>id===''||resourceId(id)),name+' '+part.name+' invalid map identity');
      if(!(part.owner_mask&mask))assert.deepEqual(part,prior);
      else if(part.owner_mask&mask&PBR){assert.notEqual(part.material,prior.material);assert.ok(part.maps.every(resourceId),name+' '+part.name+' missing PBR maps: '+JSON.stringify(part.maps));assert.equal(part.normal_enabled,true);}
      else {assert.notEqual(part.mesh,prior.mesh);assert.equal(part.material,prior.material);assert.deepEqual(part.maps,prior.maps);}
    }
    if(name==='full')warmResources=resources;
    if(name==='mixed_full')assert.deepEqual(resources,warmResources);
    if(name==='arm')armResources=resources;
    if(name==='mixed_restored')assert.deepEqual(resources,armResources);
    const current=await snapshot(page);
    assert.equal(current.body_preset.actor,owner);assert.deepEqual(current.face_camera,camera);
    assert.deepEqual(e.framing.holder_normalized,holder);
    const parts=current.arm_textile.parts;
    assert.equal(parts.length,4);assert.equal(current.arm_textile.active,(mask&ARM)!==0);
    for(let i=0;i<4;i++){
      assert.equal(parts[i].id,armOriginal[i].id);assert.equal(parts[i].triangles,armOriginal[i].triangles);
      assert.deepEqual(parts[i].size,armOriginal[i].size);assert.deepEqual(parts[i].color,armOriginal[i].color);
      if(mask&ARM)assert.ok(parts[i].normal_map&&parts[i].albedo_map&&parts[i].roughness_map&&parts[i].mesh_id!==armOriginal[i].mesh_id&&parts[i].material_id!==armOriginal[i].material_id);
      else assert.deepEqual(parts[i],armOriginal[i]);
    }
    await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
    const file=width+'x'+height+'_'+name+'.png',raw=await canvas.screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
    assert.deepEqual([png.width,png.height],[width,height]);
    if(!baseline)baseline=png;
    const changed=rgbaDelta(baseline,png,holder);
    if(mask===0)assert.equal(changed,0);
    else assert.ok(changed>=16,'missing rendered finish '+name);
    if(name==='full')warm=png;
    if(name==='mixed_full')assert.equal(rgbaDelta(warm,png,holder),0,'warm full raster changed');
    if(name==='arm')armOnly=png;
    if(name==='mixed_restored')assert.equal(rgbaDelta(armOnly,png,holder),0,'prior arm-only raster not restored');
    frames.push({name,file,sha256:sha(raw),mask,preset_active:presetActive,receipt,scrolls,changed,triangles:e.visible_triangles,parts,resources});
  }
  const input=await page.evaluate(()=>window.__guardPointerLog);
  assert.ok(input.filter(e=>e.kind===(mobile?'touchstart':'pointerdown')&&e.trusted&&e.target==='CANVAS').length>=6);
  if(mobile)assert.ok(input.some(e=>e.kind==='touchmove'&&e.trusted&&e.target==='CANVAS'));
  assert.deepEqual(errors,[]);
  return {width,height,mobile,owner,holder,frames,input,errors};
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  try{
    for(const [w,h,m] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width:w,height:h},deviceScaleFactor:1,hasTouch:m});
      try{rows.push(await run(page,w,h,m));}
      catch(error){
        fs.writeFileSync(path.join(out,w+'x'+h+'_failure.json'),JSON.stringify({error:String(error),controls:await snapshot(page).catch(()=>null),resources:await page.evaluate(()=>window.__tarvokaGuardEntry?.body_preset_resources??null).catch(()=>null)},null,2));
        throw error;
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,rows},null,2));
    console.log('PASS GUARD BODY PRESET REAL WEBGL POINTER');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1});
