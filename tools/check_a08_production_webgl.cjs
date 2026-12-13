// Actual official A08: exact served source, default route, same approved
// hero pixels, real mouse/touch actions and tactical LOD isolation.
const assert=require('node:assert/strict'),fs=require('node:fs');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,auditA08NativeControls}=require('./check_a08_shared_webgl.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
const out=process.env.A08_PRODUCTION_EVIDENCE_DIR||'build/qa/a08-browser/production';
const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
const expectedClearance={scale_z:0.995,paths:['Airframe/Bay/Door_-1/DoorShell','Airframe/Bay/Door_1/DoorShell']};
function verify(info,official){
  assert.equal(info.role,'bomber');assert.equal(info.same_selector,true);assert.equal(info.lod,13);assert.equal(info.stage,0);
  assert.equal(info.triangles,6756);assert.equal(info.visible_meshes,128);assert.equal(info.transparent,0);
  assert.equal(info.factions,8);assert.equal(info.damage_states,5);
  if(official){
    assert.equal(info.review,undefined);assert.equal(info.integral_coated,undefined);
    assert.equal(info.production.version,'1.11.0');assert.equal(info.production.tier,'hero');assert.equal(info.production.coating_active,true);
    assert.deepEqual(info.production.proof.bay_end_clearance,expectedClearance);
    return info.production.proof;
  }
  assert.equal(info.production,undefined);assert.equal(info.integral_coated.active,true);
  assert.deepEqual(info.integral_coated.proof.bay_end_clearance,expectedClearance);return info.integral_coated.proof;
}
function viewportPixels(png,holder,canvas){
  const [x0,y0,x1,y1]=[Math.ceil(canvas.x+holder[0]*canvas.width),Math.ceil(canvas.y+holder[1]*canvas.height),Math.floor(canvas.x+holder[2]*canvas.width),Math.floor(canvas.y+holder[3]*canvas.height)];
  assert(x0>=0&&y0>=0&&x1<=png.width&&y1<=png.height&&x1-x0>=100&&y1-y0>=100);
  const rows=[];for(let y=y0;y<y1;y++)rows.push(png.data.subarray((y*png.width+x0)*4,(y*png.width+x1)*4));
  return Buffer.concat(rows);
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const source=process.env.EXPECTED_SOURCE,bundle=process.env.EXPECTED_BUNDLE;
  assert.equal(manifest.source_commit,source);assert.equal(manifest.bundle_sha256,bundle);
  assert.equal(manifest.a08_release,process.env.EXPECTED_A08_RELEASE);assert.equal(manifest.a08_release,'1.11.0');
  assert.equal(manifest.a08_integral_coated_identity_sha256,process.env.EXPECTED_A08_COATED_IDENTITY);
  const keys=['a08_integral_coated_identity_sha256','a08_production_source_sha256','a08_factory_source_sha256','a08_adapter_source_sha256'];
  for(const k of keys)assert.match(manifest[k],/^[a-f0-9]{64}$/);
  assert.equal(sha(Buffer.from(keys.map(k=>manifest[k]).join(''),'ascii')),manifest.a08_production_identity_sha256);
  assert.equal(manifest.a08_production_identity_sha256,process.env.EXPECTED_A08_PRODUCTION_IDENTITY);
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
      const cdp=await page.context().newCDPSession(page),transfers=await watchA08Packages(cdp,source,bundle,base),receipts=[];
      async function open(url,official){
        assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await page.waitForFunction(official=>official?window.__tarvokaA08Entry?.production?.version==='1.11.0':window.__tarvokaA08Entry?.integral_coated?.active===true,official,{timeout:180000});
        const info=await page.evaluate(()=>window.__tarvokaA08Entry);verify(info,official);
        receipts.push(await requireA08Package(transfers,receipts.length));await awaitA08Render(page);return info;
      }
      async function capture(tag,info){
        const bytes=await page.screenshot({path:out+'/'+alias+'-'+tag+'.png'}),png=PNG.sync.read(bytes),canvas=await page.locator('#canvas').boundingBox();
        assert.equal(png.width,width);assert.equal(png.height,height);
        return {sha256:sha(bytes),pixels:viewportPixels(png,info.model_holder,canvas)};
      }
      const normal=new URL(base);normal.searchParams.set('unidad',alias);normal.searchParams.set('rev',source);
      const standard=await open(normal,true),initial=await capture('official',standard);
      const native=await auditA08NativeControls(page,touch,{production:true});
      for(const state of [native.wreck,native.repaired,...native.lods]){
        assert.equal(state.production_version,'1.11.0');assert.equal(state.production_active,true);
      }
      assert.deepEqual(native.lods.map(s=>s.lod),[6,8,13]);
      const top=new URL(normal);top.searchParams.set('vista','superior');
      const official=await open(top,true),a=await capture('official-top',official);
      const historical=new URL(top);historical.searchParams.set('arte','revision-satinado');historical.searchParams.set('morro','integral-coated');
      const previous=await open(historical,false),b=await capture('approved-top',previous);
      assert.deepEqual(verify(official,true),verify(previous,false));assert.deepEqual(official.model_holder,previous.model_holder);
      assert.deepEqual(a.pixels,b.pixels,'official model differs from approved coated hero in actual native viewport');
      const restored=await open(normal,true),c=await capture('official-restored',restored);
      assert.deepEqual(restored,standard);assert.deepEqual(c.pixels,initial.pixels,'normal official entry exact restore');
      const menu=page.locator('#tarvoka-a02-compact-nav');await (touch?menu.locator('summary').tap():menu.locator('summary').click());
      assert.equal(await menu.locator('a[data-a08-mode=""]').getAttribute('aria-current'),'page');
      assert.match(await menu.locator('a[data-a08-mode=""]').innerText(),/Modelo final V1\.11\.0/);
      assert.equal(await menu.locator('a[data-a08-mode="base"]').count(),1);
      assert.equal(transfers.length,4);for(const r of receipts)assert.equal(r.bytes,direct.bytes);
      assert.deepEqual(errors,[]);
      reports.push({alias,width,height,standard,official,previous,restored,native,transfers:receipts,frames:[initial.sha256,a.sha256,b.sha256,c.sha256],exact_top_pixels:sha(a.pixels),exact_normal_pixels:sha(initial.pixels)});
      await cdp.detach();await page.close();
    }
  }finally{await browser.close();}
  fs.writeFileSync(out+'/receipt.json',JSON.stringify({manifest,direct,reports},null,2));
  console.log('PASS A08 PRODUCTION REAL WEBGL: official default, exact approved pixels, native mouse/touch and eight exact transfers');
})().catch(e=>{console.error(e);process.exitCode=1;});
