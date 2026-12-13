// Actual native WebGL: compare the eight-layer coating with the exact
// seven-layer predecessor, not satin (which differs in geometry).
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,verifyWingFittings,auditA08NativeControls}=require('./check_a08_shared_webgl.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
function verify(info,coated){
  assert.equal(info.role,'bomber');assert.equal(info.review,'satin');assert.equal(info.review_active,true);
  assert.equal(info.lod,13);assert.equal(info.stage,0);assert.equal(info.triangles,6756);
  assert.equal(info.visible_meshes,128);assert.equal(info.transparent,0);verifyWingFittings(info);
  for(const k of ['rounded_profile','combined_sculpt','machined_airframe','integral_airframe','integral_dorsal'])assert.equal(info[k],undefined);
  const key=coated?'integral_coated':'integral_latches',other=coated?'integral_latches':'integral_coated';
  assert.equal(info[other],undefined);const p=info[key];assert.equal(p.requested,true);assert.equal(p.active,true);
  const proof=p.proof;assert.equal(proof.triangles_added,1000);assert.equal(proof.material_delta,2);assert.equal(proof.texture_delta,6);
  assert.equal(proof.mesh_delta,0);assert.equal(proof.decoded_texture_bytes_added,524296);
  if(coated){
    assert.equal(proof.additional_shared_cache_bytes,699048);
    const c=proof.coating;
    for(const k of ['triangles_added','mesh_delta','material_delta','active_texture_delta','active_decoded_bytes_delta'])assert.equal(c[k],0);
    assert.equal(c.additional_shared_cache_bytes,699048);assert.equal(c.normal_unchanged,true);assert.equal(c.faction_repaint_preserved,true);
    assert.equal(c.paths.length,4);assert.deepEqual(c.size,[256,256]);
  }
  return proof;
}
function diff(a,b,holder,canvas){
  assert.equal(a.width,b.width);assert.equal(a.height,b.height);
  const [x0,y0,x1,y1]=[Math.ceil(canvas.x+holder[0]*canvas.width),Math.ceil(canvas.y+holder[1]*canvas.height),Math.floor(canvas.x+holder[2]*canvas.width),Math.floor(canvas.y+holder[3]*canvas.height)];
  assert(x0>=0&&y0>=0&&x1<=a.width&&y1<=a.height&&x1-x0>=100&&y1-y0>=100);
  let changed=0,max=0;
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=(y*a.width+x)*4;assert.equal(a.data[i+3],255);assert.equal(b.data[i+3],255);
    const d=Math.max(...[0,1,2].map(k=>Math.abs(a.data[i+k]-b.data[i+k])));
    if(d)changed++;max=Math.max(max,d);
  }
  assert(changed>=100&&max>=3,'New wing coating did not visibly alter the actual rendered model');
  return {rect:[x0,y0,x1,y1],changed,max};
}
(async()=>{
  const base='http://127.0.0.1:8129/',out='build/qa/a08-integral-coated-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync('build/web/studio-version.json','utf8'));
  const source=process.env.EXPECTED_SOURCE,bundle=process.env.EXPECTED_BUNDLE;
  assert.equal(manifest.source_commit,source);assert.equal(manifest.bundle_sha256,bundle);
  assert.equal(manifest.a08_integral_coated,'coated-integral-v1');
  assert.equal(manifest.a08_integral_latches_identity_sha256,process.env.EXPECTED_A08_LATCHES_IDENTITY);
  for(const [stem,key,env] of [['A08WingPanelCoatingPrototype','a08_wing_coating_source_sha256','EXPECTED_A08_WING_COATING'],['A08CoatedAirframeReview','a08_coated_airframe_source_sha256','EXPECTED_A08_COATED_AIRFRAME']]){
    assert.equal(manifest[key],process.env[env]);assert.equal(manifest[key],sha(fs.readFileSync('scripts/ui/'+stem+'.gd')));
  }
  const identity=sha(Buffer.from(manifest.a08_integral_latches_identity_sha256+manifest.a08_wing_coating_source_sha256+manifest.a08_coated_airframe_source_sha256,'ascii'));
  assert.equal(identity,manifest.a08_integral_coated_identity_sha256);assert.equal(identity,process.env.EXPECTED_A08_COATED_IDENTITY);
  assert.deepEqual(await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json(),manifest);
  const direct=await verifyPackage(await fetch(new URL('index.pck?rev='+source,base),{headers:{'Cache-Control':'no-cache'}}),bundle);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height,touch] of [['a08',1280,720,false],['bombardero',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch}),errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      const cdp=await page.context().newCDPSession(page),transfers=await watchA08Packages(cdp,source,bundle,base),proofs=[];
      const ready=async coated=>{
        const key=coated?'integral_coated':'integral_latches';
        await page.waitForFunction(key=>window.__tarvokaA08Entry?.[key]?.active===true,key,{timeout:180000});
        const info=await page.evaluate(()=>window.__tarvokaA08Entry);verify(info,coated);return info;
      };
      const capture=async tag=>{
        const render=await awaitA08Render(page),bytes=await page.screenshot({path:out+'/'+alias+'-'+tag+'.png'}),png=PNG.sync.read(bytes);
        assert.equal(png.width,width);assert.equal(png.height,height);return {render,png,sha256:sha(bytes)};
      };
      const activate=el=>touch?el.tap():el.click();
      const open=async()=>{const menu=page.locator('#tarvoka-a02-compact-nav');await activate(menu.locator('summary'));return menu;};
      const url=new URL(base);url.searchParams.set('unidad',alias);url.searchParams.set('arte','revision-satinado');url.searchParams.set('morro','integral-latches');url.searchParams.set('rev',source);
      assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      const baseline=await ready(false);proofs.push(await requireA08Package(transfers,0));const original=await capture('latches');
      let menu=await open(),link=menu.locator('a[data-a08-integral-coated="integral-coated"]');
      assert.equal(await link.count(),1);assert.equal(await link.getAttribute('aria-current'),null);
      assert.equal(await menu.locator('a[data-a08-integral-latches="integral-latches"]').getAttribute('aria-current'),'page');
      const target=new URL(await link.getAttribute('href'),page.url());assert.equal(target.searchParams.get('unidad'),alias);assert.equal(target.searchParams.get('morro'),'integral-coated');
      await Promise.all([page.waitForURL(u=>u.searchParams.get('morro')==='integral-coated'),activate(link)]);
      const selected=await ready(true);proofs.push(await requireA08Package(transfers,1));
      assert.deepEqual(selected.integral_coated.proof.assembly,baseline.integral_latches.proof);
      for(const k of ['triangles','visible_meshes','transparent','model_holder','review_extra_triangles','factions','damage_states','actions'])assert.deepEqual(selected[k],baseline[k],k);
      const candidate=await capture('coated'),canvas=await page.locator('#canvas').boundingBox();
      const change=diff(original.png,candidate.png,selected.model_holder,canvas);
      const native=await auditA08NativeControls(page,touch);
      for(const s of [native.wreck,native.repaired])assert.equal(s.integral_coated_active,true);
      assert.deepEqual(native.lods.map(s=>s.lod),[6,8,13]);for(const s of native.lods)assert.equal(s.integral_coated_active,s.lod===13);
      menu=await open();assert.equal(await menu.locator('a[data-a08-integral-coated="integral-coated"]').getAttribute('aria-current'),'page');
      link=menu.locator('a[data-a08-integral-latches="integral-latches"]');
      await Promise.all([page.waitForURL(u=>u.searchParams.get('morro')==='integral-latches'),activate(link)]);
      const restored=await ready(false);proofs.push(await requireA08Package(transfers,2));const returned=await capture('restored');
      assert.deepEqual(restored,baseline);assert.deepEqual(returned.png.data,original.png.data,'exact full framebuffer return');
      const invalid=new URL(base);invalid.searchParams.set('unidad',alias);invalid.searchParams.set('morro','integral-coated');
      assert((await page.goto(invalid.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const rejected=await page.evaluate(()=>window.__tarvokaA08Entry);assert.equal(rejected.integral_coated,undefined);assert.equal(rejected.integral_latches,undefined);assert.equal(rejected.review,undefined);assert.equal(rejected.triangles,3656);
      proofs.push(await requireA08Package(transfers,3));await awaitA08Render(page);assert.equal(transfers.length,4);
      for(const p of proofs)assert.equal(p.bytes,direct.bytes);assert.deepEqual(errors,[]);
      reports.push({alias,width,height,baseline,selected,restored,rejected,change,native,frames:[original.sha256,candidate.sha256,returned.sha256],transfers:proofs});
      await cdp.detach();await page.close();
    }
  }finally{await browser.close();}
  fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,direct,reports},null,2));
  console.log('PASS A08 INTEGRAL COATED REAL WEBGL: same geometry, visible coating, desktop/touch, eight exact transfers, two exact restores');
})().catch(e=>{console.error(e);process.exitCode=1;});
