// Reuse the actual certified focal PCK, not an alternative model or mock UI.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {createHash}=require('node:crypto');
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const {observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package,verifyPackage,verifyWingFittings,auditA08NativeControls}=require('./check_a08_shared_webgl.cjs');
const sha=b=>createHash('sha256').update(b).digest('hex');
const source='249916b36e2b7f79bd3a986f1a4d0a0cf1c42ed0';
const bundle='3025c2616a36843778f9bc935d27905fdbf9709bcb76e3f4e2335ef61f8dd50d';
const base='http://127.0.0.1:8129/';
const out='build/qa/a08-exact-focal-viewports';
const layouts=[['tablet',1024,768,false],['compact-landscape',800,360,true],['portrait',390,844,true]];
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync('build/web/studio-version.json','utf8'));
  assert.equal(manifest.source_commit,source);assert.equal(manifest.bundle_sha256,bundle);
  assert.equal(manifest.a08_integral_latches,'latches-integral-v1');
  assert.equal(manifest.a08_integral_latches_identity_sha256,'b027af4b8850f2d3e80c062543115cf68634ac192ad9043b3301b6159222c799');
  const served=await (await fetch(new URL('studio-version.json',base),{headers:{'Cache-Control':'no-cache'}})).json();
  assert.deepEqual(served,manifest);
  const direct=await verifyPackage(await fetch(new URL('index.pck?rev='+source,base),{headers:{'Cache-Control':'no-cache'}}),bundle);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [layout,width,height,touch] of layouts){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch});
      const errors=[];const record={layout,width,height,touch,errors};
      try{
        page.on('pageerror',e=>errors.push(String(e)));
        page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
        await page.addInitScript(observeA08Canvas);
        const cdp=await page.context().newCDPSession(page),transfers=await watchA08Packages(cdp,source,bundle,base);
        const url=new URL(base);url.searchParams.set('unidad','a08');url.searchParams.set('arte','revision-satinado');url.searchParams.set('morro','integral-latches');url.searchParams.set('rev',source);
        assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
        await page.waitForFunction(()=>window.__tarvokaA08Entry?.integral_latches?.active===true,null,{timeout:180000});
        const entry=await page.evaluate(()=>window.__tarvokaA08Entry);
        assert.equal(entry.triangles,6756);assert.equal(entry.visible_meshes,128);assert.equal(entry.transparent,0);
        assert.equal(entry.integral_latches.proof.latches.latches.length,4);verifyWingFittings(entry);
        record.entry=entry;record.transfer=await requireA08Package(transfers,0);assert.equal(record.transfer.bytes,direct.bytes);
        record.render=await awaitA08Render(page);
        const canvas=await page.locator('#canvas').boundingBox();assert(canvas);
        const holder=entry.model_holder;assert(holder.length===4&&holder.every(Number.isFinite));
        const modelWidth=(holder[2]-holder[0])*canvas.width,modelHeight=(holder[3]-holder[1])*canvas.height;
        record.holderPixels=[modelWidth,modelHeight];record.canvas=canvas;
        const before=await page.screenshot({path:out+'/'+layout+'-initial.png'});
        const image=PNG.sync.read(before);assert.equal(image.width,width);assert.equal(image.height,height);record.initial=sha(before);
        const menu=page.locator('#tarvoka-a02-compact-nav'),summary=menu.locator('summary');
        const activate=el=>touch?el.tap():el.click();
        await activate(summary);
        const selected=menu.locator('a[aria-current="page"]');
        assert.equal(await selected.count(),1);assert.equal(await selected.getAttribute('data-a08-integral-latches'),'integral-latches');
        const bounds=await menu.boundingBox();assert(bounds&&bounds.x>=0&&bounds.y>=0&&bounds.x+bounds.width<=width+1&&bounds.y+bounds.height<=height+1);
        record.menu=bounds;record.menuFrame=sha(await page.screenshot({path:out+'/'+layout+'-menu.png'}));
        await activate(summary);
        assert(modelWidth>=100&&modelHeight>=100,'Native model viewport is too small');
        record.native=await auditA08NativeControls(page,touch);
        for(const state of [record.native.wreck,record.native.repaired])assert.equal(state.integral_latches_active,true);
        assert.deepEqual(record.native.lods.map(s=>s.lod),[6,8,13]);
        for(const s of record.native.lods)assert.equal(s.integral_latches_active,s.lod===13);
        assert.equal(transfers.length,1);assert.deepEqual(errors,[]);
        record.final=sha(await page.screenshot({path:out+'/'+layout+'-final.png'}));
        record.passed=true;await cdp.detach();
      }catch(e){record.passed=false;record.error=String(e);console.error(layout,String(e));try{await page.screenshot({path:out+'/'+layout+'-failure.png'});}catch{}}
      finally{reports.push(record);await page.close();}
    }
  }finally{await browser.close();}
  fs.writeFileSync(out+'/receipt.json',JSON.stringify({source,bundle,direct,reports},null,2));
  assert(reports.every(r=>r.passed),'One or more extra viewport layouts failed; inspect individual evidence');
  console.log('PASS A08 EXACT FOCAL VIEWPORTS: tablet, compact landscape, portrait');
})().catch(e=>{console.error(e);process.exitCode=1;});
