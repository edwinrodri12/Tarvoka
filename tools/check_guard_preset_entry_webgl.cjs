// Confirm that the visible shared-Studio menu opens the real full-body Guard.
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const ENTRY='?unidad=g01&arte=cuerpo-completo';
const INTEGRAL_ENTRY='?unidad=g01&arte=acabado-integral';
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
// Independent inventory, not a union of masks reported by the runtime.
const OWNERS={FaccionCinturon:1,V2_CorazaPectoralHermetica:16,V2_MochilaOrganica:32,
  ReceptorFusil:8,CulataFusil:8,OpticaFusil:8,V2_GuardamanosFusil:8};
for(const side of [-1,1])for(const [stem,mask] of [
  ['Hombrera',2],['V2_Suela',4],['Rodillera',65],['BolsilloPierna',65],
  ['V2_MusloTaper',128],['V2_PantorrillaTaper',128],['V3_IdentidadRodillaMapa',256],
  ['V2_BotaMoldeada',512],['V2_PunteraProtegida',1024],['V2_MangaCerrada',2048],
  ['V2_AntebrazoCerrado',2048]])OWNERS[stem+'_'+side]=mask;
Object.freeze(OWNERS);
const PBR=2|4|8|16|32|64|128|512|2048;
function resourceId(value){
  if(typeof value!=='string'||!/^[-]?[1-9][0-9]{0,18}$/.test(value))return false;
  const id=BigInt(value);return id>=-(1n<<63n)&&id<(1n<<63n);
}
function validate(entry,controls,integral=false){
  assert.equal(entry.role,'line');assert.equal(entry.physical,true);
  assert.equal(entry.lod,8);assert.equal(entry.damage_stage,0);
  assert.equal(entry.visible_meshes,integral?67:68);assert.equal(entry.visible_triangles,integral?6432:5720);
  assert.equal(entry.transparent_surfaces,0);assert.equal(entry.face_finish.parts.length,4);
  assert.equal(entry.contacts.length,2);
  for(const c of entry.contacts){
    assert.equal(c.inside_grip,true);assert.equal(c.visible,true);
    for(const k of ['wrist_error','elbow_error'])assert.ok(Number.isFinite(c[k])&&c[k]>=0&&c[k]<1e-5,k);
  }
  const b=controls.body_preset,r=entry.body_preset_resources;
  assert.equal(controls.role,'line');assert.equal(b.available,true);assert.equal(b.active,true);
  assert.equal(b.full_mask,4095);assert.equal(b.mask,4095);assert.equal(r.mask,4095);
  assert.ok(resourceId(b.actor),'invalid actor resource identity');
  assert.equal(r.actor,b.actor);assert.equal(r.unique_textures,39);
  assert.equal(r.parts.length,29);assert.equal(new Set(r.parts.map(x=>x.name)).size,29);
  assert.equal(new Set(r.parts.map(x=>x.id)).size,29,'duplicate part identity');
  for(const p of r.parts){
    assert.ok(Object.hasOwn(OWNERS,p.name),'unexpected part '+p.name);
    assert.equal(p.owner_mask,OWNERS[p.name],'wrong layer ownership '+p.name);
    assert.equal(p.opaque,true);assert.ok([p.id,p.mesh,p.material].every(resourceId),'invalid part identity '+p.name);
    assert.ok(Number.isInteger(p.triangles)&&p.triangles>0,'invalid triangle count '+p.name);
    assert.ok(Array.isArray(p.maps)&&p.maps.length===3&&p.maps.every(id=>id===''||resourceId(id)),'invalid map identity '+p.name);
    if(p.owner_mask&PBR){
      assert.ok(p.maps.every(resourceId)&&new Set(p.maps).size===3,'missing or aliased PBR maps '+p.name);
      assert.equal(p.normal_enabled,true,'disabled normal map '+p.name);
    }
  }
  assert.equal(r.parts.reduce((mask,x)=>mask|x.owner_mask,0),4095);
  assert.equal(new Set(r.parts.flatMap(x=>x.maps).filter(Boolean)).size,39);
  assert.deepEqual(controls.last_body_preset_selection,{},'direct link must not fabricate a native click');
  assert.equal(controls.face_camera.actor,b.actor);assert.equal(controls.face_camera.active,false);
  const result={role:entry.role,actor:b.actor,mask:b.mask,parts:r.parts.length,textures:r.unique_textures,triangles:entry.visible_triangles};
  if(!integral){
    if(entry.integral_review!==undefined)assert.deepEqual(entry.integral_review,{},'body entry unexpectedly changed head');
    return result;
  }
  const h=entry.integral_review;
  assert.deepEqual(controls.integral_preset,{available:true,owned:true});
  assert.ok(Number.isFinite(entry.front_facing_dot)&&entry.front_facing_dot>=.78&&entry.front_facing_dot<=.98,'integral launch is not front three quarters');
  assert.ok(Number.isFinite(entry.view_yaw),'invalid actual yaw');
  assert.equal(h.actor,b.actor);assert.equal(h.body_mask,4095);assert.equal(h.body_textures,39);assert.equal(h.head_textures,11);
  const expected=[
    ['V2_CascoEsferoideCerrado',896],['V3_IdentidadFrenteCascoMapa',176],['CuelloProtegido',264],
    ['V2_BordeFrontalCasco',112],['V2_VisorOpacoPBR',112],['V2_OrejeraMoldeada_-1',160],['V2_OrejeraMoldeada_1',160],
    ['V2_ReflejoCristalFisico',12],['V2_Mejilla_-1',160],['V2_Mejilla_1',160],['V2_ProteccionBarbilla',192]
  ];
  assert.deepEqual(h.parts.map(p=>[p.name,p.triangles]),expected);
  for(const [index,p] of h.parts.entries()){
    assert.equal(p.visible,index!==7);
    assert.ok(resourceId(p.mesh)&&resourceId(p.material),'invalid head resources '+p.name);
  }
  assert.equal(h.lower_original_triangles,864);assert.equal(h.lower_triangles,512);
  assert.ok(Number.isFinite(h.lower_contact)&&h.lower_contact>=.002&&h.lower_contact<=.009,'invalid visor contact');
  assert.equal(h.lower_textures.length,3);
  assert.ok(h.lower_textures.every(resourceId)&&new Set(h.lower_textures).size===3,'invalid lower PBR maps');
  const bodyMaps=new Set(r.parts.flatMap(p=>p.maps).filter(Boolean));
  assert.ok(h.lower_textures.every(id=>!bodyMaps.has(id)),'lower maps alias body');
  assert.equal(entry.shell_review.active,true);
  assert.deepEqual(entry.shell_review.parts.map(p=>[p.name,p.triangles,p.mesh_id,p.material_id]),h.parts.slice(0,3).map(p=>[p.name,p.triangles,p.mesh,p.material]));
  for(const [key,index] of [['helmet_panel',0],['visor_laminate',4]]){
    const panel=entry[key];assert.equal(panel.active,true);assert.equal(panel.actor,b.actor);
    assert.equal(panel.mesh_id,h.parts[index].mesh);assert.equal(panel.material_id,h.parts[index].material);
  }
  assert.equal(entry.helmet_panel.normal_map,true);assert.equal(entry.visor_laminate.albedo_map,true);assert.equal(entry.visor_laminate.roughness_map,true);
  return {...result,head_parts:h.parts.length,head_textures:h.head_textures,lower_contact:h.lower_contact,front_facing_dot:entry.front_facing_dot,view_yaw:entry.view_yaw};
}
// Bind the bytes actually consumed by Chromium to the tested PCK. The
// manifest check alone cannot detect a stale cached or mismatched package.
function packageReceipt(response,bytes,expected,cached=false){
  const actual=new URL(response.url),target=new URL(expected.url);
  assert.equal(actual.origin,target.origin,'wrong package origin');
  assert.equal(actual.pathname,target.pathname,'wrong package path');
  assert.equal(response.status,200,'package was not delivered in full');
  assert.ok(!cached&&!response.fromDiskCache&&!response.fromPrefetchCache&&!response.fromServiceWorker,'cached package');
  assert.ok(Buffer.isBuffer(bytes)&&bytes.length===expected.bytes&&bytes.length>0,'package byte count mismatch');
  const digest=sha(bytes);
  assert.equal(digest,expected.sha256,'actual browser package digest mismatch');
  return {url:actual.href,sha256:digest,bytes:bytes.length,status:200,cached:false};
}
async function watchPackage(client,expected){
  const target=new URL(expected.url),records=[],pending=new Map(),cached=new Set();
  let phase='protection';
  assert.ok(expected.bytes>0&&expected.bytes<=128*1024*1024,'unsupported PCK size');
  await client.send('Network.enable',{maxTotalBufferSize:256*1024*1024,maxResourceBufferSize:128*1024*1024});
  await client.send('Network.setCacheDisabled',{cacheDisabled:true});
  await client.send('Network.setBypassServiceWorker',{bypass:true});
  client.on('Network.requestServedFromCache',e=>cached.add(e.requestId));
  client.on('Network.responseReceived',e=>{
    const u=new URL(e.response.url);
    if(u.pathname!==target.pathname)return;
    if(pending.has(e.requestId))throw Error('duplicate package response');
    let done;const promise=new Promise(resolve=>done=resolve);
    records.push({phase,promise});pending.set(e.requestId,{done,response:e.response});
  });
  client.on('Network.loadingFailed',e=>{
    const p=pending.get(e.requestId);if(!p)return;
    pending.delete(e.requestId);p.done({error:e.errorText||'package loading failed'});
  });
  client.on('Network.loadingFinished',e=>{
    const p=pending.get(e.requestId);if(!p)return;
    pending.delete(e.requestId);
    (async()=>{
      const body=await client.send('Network.getResponseBody',{requestId:e.requestId});
      assert.equal(body.base64Encoded,true,'package is not binary');
      return packageReceipt(p.response,Buffer.from(body.body,'base64'),expected,cached.has(e.requestId));
    })().then(value=>p.done({value}),error=>p.done({error:String(error)}));
  });
  return {
    next(name='full-body'){assert.equal(name,phase==='protection'?'full-body':phase==='full-body'?'integral':null);phase=name;},
    async prove(name){
      const found=records.filter(r=>r.phase===name);
      assert.equal(found.length,1,'expected one actual package response for '+name);
      let timer;try{
        const result=await Promise.race([found[0].promise,new Promise((_,reject)=>timer=setTimeout(()=>reject(Error('package proof timeout')),30000))]);
        assert.ok(!result.error,result.error);
        return result.value;
      }finally{clearTimeout(timer);}
    }
  };
}
async function main(){
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.GUARD_ENTRY_BASE||'http://127.0.0.1:8139/';
  assert.ok(['http://127.0.0.1:8139/','https://edwinrodri12.github.io/Tarvoka/'].includes(base));
  const manifest=JSON.parse(fs.readFileSync(process.env.GUARD_ENTRY_MANIFEST||'build/web/studio-version.json','utf8'));
  assert.match(manifest.source_commit,/^[a-f0-9]{40}$/);
  assert.equal(manifest.guard_preset_entry,ENTRY);
  const integral=manifest.guard_integral_entry!==undefined||manifest.guard_integral_sha256!==undefined;
  if(integral){assert.equal(manifest.guard_integral_entry,INTEGRAL_ENTRY);assert.match(manifest.guard_integral_sha256,/^[a-f0-9]{64}$/);}
  assert.equal(manifest.guard_preset_entry_sha256,sha(fs.readFileSync(__filename)));
  const packageFile=process.env.GUARD_ENTRY_PCK||'build/web/index.pck';
  assert.match(manifest.bundle_sha256,/^[a-f0-9]{64}$/);
  assert.equal(manifest.bundle_sha256,sha(fs.readFileSync(packageFile)));
  const expectedPackage={url:new URL('index.pck',base).href,sha256:manifest.bundle_sha256,bytes:fs.statSync(packageFile).size};
  const served=await fetch(new URL('studio-version.json?guard-entry='+manifest.source_commit,base),{cache:'no-store'});
  assert.ok(served.ok);assert.deepEqual(await served.json(),manifest);
  const out=process.env.GUARD_ENTRY_EVIDENCE||'build/qa/guard-preset-entry';fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const rows=[];
  try{
    for(const [width,height,mobile] of [[1280,720,false],[844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Shader compilation failed|Program linking failed/i.test(m.text()))errors.push(m.text());});
      const client=await page.context().newCDPSession(page);
      try{
        const network=await watchPackage(client,expectedPackage);
        await page.goto(new URL('?unidad=g01&arte=proteccion',base).href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaGuardControls?.body_preset?.available===true&&window.__tarvokaGuardControls.body_preset.mask===0,null,{timeout:180000});
        const protectionPackage=await network.prove('protection');
        const drawer=page.locator('#tarvoka-guard-navigation'),summary=drawer.locator('summary');
        await summary.waitFor({state:'visible',timeout:30000});
        if(mobile)await summary.tap();else await summary.click();
        const link=drawer.locator('a[href="'+ENTRY+'"]');
        assert.equal(await link.count(),1);await link.scrollIntoViewIfNeeded();
        const bounds=await link.boundingBox();assert.ok(bounds&&bounds.height>=44,'inaccessible menu link');
        network.next();
        await Promise.all([page.waitForURL(new URL(ENTRY,base).href,{waitUntil:'domcontentloaded',timeout:60000}),mobile?link.tap():link.click()]);
        await page.waitForFunction(()=>window.__tarvokaGuardControls?.body_preset?.mask===4095&&window.__tarvokaGuardEntry?.body_preset_resources?.mask===4095,null,{timeout:180000});
        const state=await page.evaluate(()=>({entry:window.__tarvokaGuardEntry,controls:window.__tarvokaGuardControls}));
        const proof=validate(state.entry,state.controls);
        const fullPackage=await network.prove('full-body');
        assert.equal(fullPackage.sha256,protectionPackage.sha256,'menu loaded a different package');
        await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
        const file=width+'x'+height+'_direct.png',raw=await page.locator('canvas').first().screenshot({path:path.join(out,file)}),png=PNG.sync.read(raw);
        assert.deepEqual([png.width,png.height],[width,height]);
        const colors=new Set();for(let i=0;i<png.data.length;i+=68)colors.add(png.data.readUInt32BE(i));
        assert.ok(colors.size>=32,'blank direct entry framebuffer');assert.deepEqual(errors,[]);
        const row={width,height,mobile,url:page.url(),...proof,packages:{protection:protectionPackage,full_body:fullPackage},file,sha256:sha(raw),colors:colors.size};
        if(integral){
          await summary.waitFor({state:'visible',timeout:30000});
          if(mobile)await summary.tap();else await summary.click();
          const integralLink=drawer.locator('a[href="'+INTEGRAL_ENTRY+'"]');
          assert.equal(await integralLink.count(),1);await integralLink.scrollIntoViewIfNeeded();
          const area=await integralLink.boundingBox();assert.ok(area&&area.height>=44,'inaccessible integral menu link');
          network.next('integral');
          await Promise.all([page.waitForURL(new URL(INTEGRAL_ENTRY,base).href,{waitUntil:'domcontentloaded',timeout:60000}),mobile?integralLink.tap():integralLink.click()]);
          await page.waitForFunction(()=>window.__tarvokaGuardControls?.integral_preset?.owned===true&&window.__tarvokaGuardEntry?.integral_review?.lower_triangles===512,null,{timeout:180000});
          const current=await page.evaluate(()=>({entry:window.__tarvokaGuardEntry,controls:window.__tarvokaGuardControls}));
          const integralProof=validate(current.entry,current.controls,true);
          const integralPackage=await network.prove('integral');assert.equal(integralPackage.sha256,fullPackage.sha256);
          await page.evaluate(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))));
          const image=width+'x'+height+'_integral.png',bytes=await page.locator('canvas').first().screenshot({path:path.join(out,image)}),decoded=PNG.sync.read(bytes);
          assert.deepEqual([decoded.width,decoded.height],[width,height]);
          const palette=new Set();for(let i=0;i<decoded.data.length;i+=68)palette.add(decoded.data.readUInt32BE(i));
          assert.ok(palette.size>=32&&!decoded.data.equals(png.data),'blank or unchanged integral framebuffer');
          assert.deepEqual(errors,[]);
          row.integral={url:page.url(),...integralProof,package:integralPackage,file:image,sha256:sha(bytes),colors:palette.size};
        }
        rows.push(row);
      }finally{await page.close();}
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify({source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,base,rows},null,2));
    console.log('PASS GUARD FULL BODY DIRECT MENU ENTRY');
  }finally{await browser.close();}
}
if(require.main===module)main().catch(e=>{console.error(e);process.exitCode=1;});
module.exports={validate,ENTRY,INTEGRAL_ENTRY,packageReceipt};
