// Real browser proof of the independent seven-layer dorsal and recessed latch opt-in.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,
  verifyWingFittings,auditA08NativeControls}=require('./check_a08_shared_webgl.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
function verifyEntry(info,active){
  assert.equal(info.role,'bomber');assert.equal(info.review,'satin');
  assert.equal(info.review_active,true);assert.equal(info.same_selector,true);
  assert.equal(info.lod,13);assert.equal(info.stage,0);assert.equal(info.visible_meshes,128);
  assert.equal(info.triangles,active?6756:5756);assert.equal(info.transparent,0);
  assert.equal(info.rounded_profile,undefined);assert.equal(info.combined_sculpt,undefined);assert.equal(info.machined_airframe,undefined);assert.equal(info.integral_airframe,undefined);assert.equal(info.ventral_stack.active,6);assert.equal(info.ventral_stack.satin.active,true);
  verifyWingFittings(info);
  if(active){
    const p=info.integral_latches;
    assert.equal(p.requested,true);assert.equal(p.active,true);
    assert.equal(p.proof.triangles_added,1000);
    assert.equal(p.proof.material_delta,2);assert.equal(p.proof.mesh_delta,0);assert.equal(p.proof.texture_delta,6);assert.equal(p.proof.decoded_texture_bytes_added,524296);
    const {integral,dorsal}=p.proof.dorsal;
    const catches=p.proof.latches;
    assert.equal(catches.triangles_added,256);assert.equal(catches.mesh_delta,0);assert.equal(catches.material_delta,0);assert.equal(catches.texture_delta,0);
    const paths=[-1,1].flatMap(side=>['Front','Rear'].map(pos=>'Airframe/Wing_'+side+'/V110_AccessCatch'+pos));
    assert.deepEqual(catches.latches.map(row=>row.path),paths);
    for(const row of catches.latches){
      assert.equal(row.triangles,76);assert.equal(row.vertices,40);assert.equal(row.edges,114);assert.equal(row.closed,true);
      assert.equal(row.render_faces_exact,true);assert.equal(row.triangle_proxy_exact,true);assert.equal(row.support_samples,532);
      assert(row.signed_volume < -0.000001&&row.support_error>=0&&row.support_error<=0.001);
      assert(row.minimum_seat>=0.002&&row.minimum_floor>=0.005&&Math.abs(row.recess_depth-0.012)<0.000001);
    }
    assert.equal(integral.triangles_added,744);assert.equal(integral.decoded_texture_bytes_added,349520);
    assert.equal(dorsal.path,'Airframe/DorsalSpine');assert.equal(dorsal.opaque,true);
    assert.equal(dorsal.triangles,128);assert.equal(dorsal.uv_count,384);assert(dorsal.shared_original>0);
    assert.equal(dorsal.triangle_delta,0);assert.equal(dorsal.mesh_delta,0);assert.equal(dorsal.material_delta,1);assert.equal(dorsal.texture_delta,2);
    assert.deepEqual(dorsal.size,[64,256]);assert.equal(dorsal.decoded_texture_bytes,174776);
    const {machined,optical}=integral;
    assert.equal(machined.triangles_added,744);assert.equal(machined.decoded_texture_bytes_added,174760);
    assert.equal(optical.path,'Airframe/OpaqueCanopy');assert.equal(optical.opaque,true);
    assert.equal(optical.triangles,224);assert.equal(optical.uv_count,672);
    assert.equal(optical.triangle_delta,0);assert.equal(optical.mesh_delta,0);assert.equal(optical.material_delta,0);
    assert.equal(optical.texture_delta,2);assert.equal(optical.decoded_texture_bytes,174760);
    assert.deepEqual(optical.size,[128,128]);
    const finish=machined.finish;
    assert.equal(finish.triangle_delta,0);assert.equal(finish.mesh_delta,0);assert.equal(finish.material_delta,1);
    assert.equal(finish.texture_delta,2);assert.equal(finish.decoded_texture_bytes,174760);
    assert.deepEqual(finish.size,[128,128]);assert.equal(finish.panels.length,2);
    for(const panel of finish.panels){assert.equal(panel.opaque,true);assert.equal(panel.uv_count,3*panel.triangles);}
    const {profile:nose,seam,fin}=machined.sculpt;
    assert.equal(nose.triangles_added,416);assert.equal(nose.support_samples,168);
    assert(nose.support_error>=0&&nose.support_error<=0.00001);
    assert(nose.query_error>=0&&nose.query_error<=0.0002);
    assert(nose.minimum_seat>=0.003&&nose.minimum_raise>=0.015);
    assert.equal(seam.triangles_added,224);assert.equal(seam.preserved_vertices,1392);
    assert.equal(seam.preserved_normal_error,0);assert.equal(seam.preserved_normals_changed,0);
    assert.equal(seam.radial.samples,1728);assert(seam.radial.crossing_spread<=0.006);
    assert.equal(fin.triangles_added,104);assert.equal(fin.panels.length,2);
  }else assert.equal(info.integral_latches,undefined);
  assert.equal(info.integral_dorsal,undefined);
}
function compareViewport(a,b,holder,canvas){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);
  assert(holder.length===4&&holder.every(Number.isFinite));
  const [x0,y0,x1,y1]=[Math.ceil(canvas.x+holder[0]*canvas.width),Math.ceil(canvas.y+holder[1]*canvas.height),Math.floor(canvas.x+holder[2]*canvas.width),Math.floor(canvas.y+holder[3]*canvas.height)];
  assert(x0>=0&&y0>=0&&x1<=a.width&&y1<=a.height&&x1-x0>=100&&y1-y0>=100);
  let changed=0,max=0;
  const colorsA=new Set(),colorsB=new Set();
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=(y*a.width+x)*4;
    assert.equal(a.data[i+3],255);assert.equal(b.data[i+3],255);
    colorsA.add(a.data.readUInt32BE(i));colorsB.add(b.data.readUInt32BE(i));
    const d=Math.max(...[0,1,2].map(k=>Math.abs(a.data[i+k]-b.data[i+k])));
    if(d>0)changed++;
    max=Math.max(max,d);
  }
  assert(colorsA.size>=32&&colorsB.size>=32);
  return {rect:[x0,y0,x1,y1],changed,max,colorsBefore:colorsA.size,colorsAfter:colorsB.size};
}
function verifyNative(n){
  assert.equal(n.attack.action,'a08_attack');assert(n.attack.peak_bay_angle>0.5);
  for(const state of [n.wreck,n.repaired]){
    assert.equal(state.integral_latches_requested,true);assert.equal(state.integral_latches_active,true);
    assert.equal(state.ventral_stack_active,6);
  }
  assert.deepEqual(n.lods.map(s=>s.lod),[6,8,13]);
  for(const s of n.lods){
    assert.equal(s.integral_latches_requested,true);
    assert.equal(s.integral_latches_active,s.lod===13);
    assert.equal(s.ventral_stack_active,s.lod===13?6:0);
  }
}
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_LATCHES_INTEGRAL_EVIDENCE_DIR||'build/qa/a08-integral-latches-browser';fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  const source=process.env.EXPECTED_SOURCE,bundle=process.env.EXPECTED_BUNDLE;
  assert(/^[a-f0-9]{40}$/.test(source));assert(/^[a-f0-9]{64}$/.test(bundle));
  assert.equal(manifest.source_commit,source);assert.equal(manifest.bundle_sha256,bundle);
  assert.equal(manifest.a08_rounded_profile,'rounded-v1');assert.equal(manifest.a08_satin_review,'satin-v1');
  assert.equal(manifest.a08_rounded_profile_source_sha256,process.env.EXPECTED_A08_PROFILE);
  if(process.env.A08_PROFILE_SOURCE_FILE)assert.equal(manifest.a08_rounded_profile_source_sha256,sha(fs.readFileSync(process.env.A08_PROFILE_SOURCE_FILE)));
  assert.equal(manifest.a08_combined_sculpt,'sculpt-v1');
  for(const [stem,key,expected] of [['A08NoseSeamPrototype','a08_seam_source_sha256','EXPECTED_A08_SEAM'],['A08ConformalFinPanelsPrototype','a08_fin_source_sha256','EXPECTED_A08_FIN'],['A08CombinedAirframeSculpt','a08_sculpt_source_sha256','EXPECTED_A08_SCULPT']]){
    assert(/^[a-f0-9]{64}$/.test(manifest[key]));if(process.env[expected])assert.equal(manifest[key],process.env[expected]);if(process.env.A08_INTEGRAL_SOURCE_DIR)assert.equal(manifest[key],sha(fs.readFileSync(process.env.A08_INTEGRAL_SOURCE_DIR+'/'+stem+'.gd')));
  }
  assert.equal(manifest.a08_integral_airframe,'integral-v1');assert.equal(manifest.a08_seam_cache,'exact-v1');
  for(const [stem,key,expected] of [['A08FinPanelFinishPrototype','a08_fin_finish_source_sha256','EXPECTED_A08_FIN_FINISH'],['A08MachinedAirframeReview','a08_machined_source_sha256','EXPECTED_A08_MACHINED'],['A08CanopyOpticalFinishPrototype','a08_optical_source_sha256','EXPECTED_A08_OPTICAL'],['A08IntegralAirframeReview','a08_integral_source_sha256','EXPECTED_A08_INTEGRAL']]){
    assert(/^[a-f0-9]{64}$/.test(manifest[key]));if(process.env[expected])assert.equal(manifest[key],process.env[expected]);if(process.env.A08_INTEGRAL_SOURCE_DIR)assert.equal(manifest[key],sha(fs.readFileSync(process.env.A08_INTEGRAL_SOURCE_DIR+'/'+stem+'.gd')));
  }
  const integralKeys=['a08_seam_source_sha256','a08_fin_source_sha256','a08_sculpt_source_sha256','a08_fin_finish_source_sha256','a08_machined_source_sha256','a08_optical_source_sha256','a08_integral_source_sha256'];
  assert.equal(sha(Buffer.from(integralKeys.map(k=>manifest[k]).join(''),'ascii')),manifest.a08_integral_identity_sha256);
  if(process.env.EXPECTED_A08_INTEGRAL_IDENTITY)assert.equal(manifest.a08_integral_identity_sha256,process.env.EXPECTED_A08_INTEGRAL_IDENTITY);
  assert.equal(manifest.a08_integral_dorsal,'dorsal-integral-v1');
  for(const [stem,key,expected] of [['A08DorsalSpineFinishPrototype','a08_spine_source_sha256','EXPECTED_A08_SPINE'],['A08IntegralDorsalReview','a08_integral_dorsal_source_sha256','EXPECTED_A08_INTEGRAL_DORSAL']]){
    assert(/^[a-f0-9]{64}$/.test(manifest[key]));if(process.env[expected])assert.equal(manifest[key],process.env[expected]);if(process.env.A08_INTEGRAL_SOURCE_DIR)assert.equal(manifest[key],sha(fs.readFileSync(process.env.A08_INTEGRAL_SOURCE_DIR+'/'+stem+'.gd')));
  }
  assert.equal(manifest.a08_integral_latches,'latches-integral-v1');
  for(const [stem,key,expected] of [['A08WingLatchGeometryPrototype','a08_latch_source_sha256','EXPECTED_A08_LATCH'],['A08IntegralLatchesReview','a08_integral_latches_source_sha256','EXPECTED_A08_INTEGRAL_LATCHES']]){
    assert(/^[a-f0-9]{64}$/.test(manifest[key]));if(process.env[expected])assert.equal(manifest[key],process.env[expected]);if(process.env.A08_INTEGRAL_SOURCE_DIR)assert.equal(manifest[key],sha(fs.readFileSync(process.env.A08_INTEGRAL_SOURCE_DIR+'/'+stem+'.gd')));
  }
  const dorsalIdentity=sha(Buffer.from(manifest.a08_integral_identity_sha256+manifest.a08_spine_source_sha256+manifest.a08_integral_dorsal_source_sha256,'ascii'));
  assert.equal(dorsalIdentity,manifest.a08_integral_dorsal_identity_sha256);
  if(process.env.EXPECTED_A08_DORSAL_INTEGRAL_IDENTITY)assert.equal(dorsalIdentity,process.env.EXPECTED_A08_DORSAL_INTEGRAL_IDENTITY);
  const latchIdentity=sha(Buffer.from(dorsalIdentity+manifest.a08_latch_source_sha256+manifest.a08_integral_latches_source_sha256,'ascii'));
  assert.equal(latchIdentity,manifest.a08_integral_latches_identity_sha256);assert.equal(latchIdentity,process.env.EXPECTED_A08_LATCHES_IDENTITY);
  const served=await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json();
  assert.deepEqual(served,manifest);
  const pack=new URL('index.pck',base);pack.searchParams.set('rev',source);
  const direct=await verifyPackage(await fetch(pack,{headers:{'Cache-Control':'no-cache'}}),bundle);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const mobile=alias==='bombardero',page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      const cdp=await page.context().newCDPSession(page),transfers=await watchA08Packages(cdp,source,bundle,base),proofs=[];
      const url=new URL(base);url.searchParams.set('unidad',alias);url.searchParams.set('arte','revision-satinado');url.searchParams.set('rev',source);
      const ready=async active=>{
        await page.waitForFunction(active=>window.__tarvokaA08Entry?.review==='satin'&&window.__tarvokaA08Entry.review_active===true&&Boolean(window.__tarvokaA08Entry.integral_latches?.active)===active,active,{timeout:180000});
        const info=await page.evaluate(()=>window.__tarvokaA08Entry);verifyEntry(info,active);return info;
      };
      const capture=async label=>{
        const render=await awaitA08Render(page);
        const bytes=await page.screenshot({path:out+'/'+alias+'-'+label+'.png'});
        const png=PNG.sync.read(bytes);assert.equal(png.width,width);assert.equal(png.height,height);
        return {render,png,sha256:sha(bytes)};
      };
      const activate=el=>mobile?el.tap():el.click();
      const openMenu=async()=>{const menu=page.locator('#tarvoka-a02-compact-nav');await activate(menu.locator('summary'));return menu;};
      assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      const baseline=await ready(false);proofs.push(await requireA08Package(transfers,0));
      const original=await capture('satin');
      let menu=await openMenu();
      let profile=menu.locator('a[data-a08-integral-latches="integral-latches"]');
      assert.equal(await profile.count(),1);assert.equal(await profile.getAttribute('aria-current'),null);
      assert.equal(await menu.locator('a[data-a08-mode="revision-satinado"]').getAttribute('aria-current'),'page');
      const target=new URL(await profile.getAttribute('href'),page.url());
      assert.equal(target.searchParams.get('unidad'),alias);assert.equal(target.searchParams.get('arte'),'revision-satinado');assert.equal(target.searchParams.get('morro'),'integral-latches');
      await Promise.all([page.waitForURL(u=>u.searchParams.get('morro')==='integral-latches'),activate(profile)]);
      const selected=await ready(true);proofs.push(await requireA08Package(transfers,1));
      for(const k of ['actions','visible_meshes','transparent','model_holder','review_extra_triangles','factions','damage_states'])assert.deepEqual(selected[k],baseline[k],k);
      const candidate=await capture('integral-latches');
      const canvas=await page.locator('#canvas').boundingBox();
      const change=compareViewport(original.png,candidate.png,selected.model_holder,canvas);
      assert(change.changed>=100&&change.max>=10,'real 3D geometry did not change');
      const native=await auditA08NativeControls(page,mobile);verifyNative(native);
      menu=await openMenu();profile=menu.locator('a[data-a08-integral-latches="integral-latches"]');
      assert.equal(await profile.getAttribute('aria-current'),'page');
      const restoreLink=menu.locator('a[data-a08-mode="revision-satinado"]');
      assert.equal(await restoreLink.getAttribute('aria-current'),null);
      const restoreTarget=new URL(await restoreLink.getAttribute('href'),page.url());
      assert(!restoreTarget.searchParams.has('morro'));
      await Promise.all([page.waitForURL(u=>!u.searchParams.has('morro')),activate(restoreLink)]);
      const restored=await ready(false);proofs.push(await requireA08Package(transfers,2));
      const returned=await capture('restored');
      assert.deepEqual(restored,baseline);assert.deepEqual(returned.png.data,original.png.data,'exact full framebuffer return');
      // The profile parameter alone must never silently activate an inspection.
      const invalid=new URL(base);invalid.searchParams.set('unidad',alias);invalid.searchParams.set('morro','integral-latches');
      assert((await page.goto(invalid.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const rejected=await page.evaluate(()=>window.__tarvokaA08Entry);
      assert.equal(rejected.review,undefined);assert.equal(rejected.integral_latches,undefined);assert.equal(rejected.integral_dorsal,undefined);assert.equal(rejected.rounded_profile,undefined);assert.equal(rejected.combined_sculpt,undefined);assert.equal(rejected.machined_airframe,undefined);assert.equal(rejected.integral_airframe,undefined);
      assert.equal(rejected.triangles,3656);assert.equal(rejected.visible_meshes,83);
      proofs.push(await requireA08Package(transfers,3));await awaitA08Render(page);
      assert.equal(transfers.length,4);
      for(const p of proofs)assert.equal(p.bytes,direct.bytes);
      assert.deepEqual(errors,[]);
      reports.push({alias,width,height,baseline,selected,restored,rejected,change,native,
        runtime:[original.render,candidate.render,returned.render],frames:[original.sha256,candidate.sha256,returned.sha256],transfers:proofs});
      await cdp.detach();await page.close();
    }
    fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,served,direct,reports},null,2));
    console.log('PASS A08 INTEGRAL LATCHES REAL WEBGL: desktop and touch, eight exact PCK transfers, native LOD controls and two exact restores');
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
