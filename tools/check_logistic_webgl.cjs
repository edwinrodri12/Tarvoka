const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs'), path=require('node:path');
const base=process.env.LOGISTIC_STUDIO_BASE||'http://127.0.0.1:8129/';
const out=process.env.LOGISTIC_EVIDENCE_DIR||'build/qa/logistic-browser';
const manifest=JSON.parse(fs.readFileSync(process.env.LOGISTIC_MANIFEST||path.join(out,'studio-version.json'),'utf8'));
fs.mkdirSync(out,{recursive:true});
function assert(ok,message){if(!ok)throw Error(message);}
const {pixels,receipt,manifestMatches}=require('./logistic_webgl_pixels.cjs');
(async()=>{
  assert(manifest.logistic_preview_revision==='V94.5'&&manifest.logistic_entry==='?unidad=logistico','Missing logistic manifest contract');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try{
    for(const [name,width,height,mobile] of [['desktop',1280,720,false],['landscape-mobile',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,isMobile:mobile,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      const url=new URL(base);url.searchParams.set('unidad','logistico');url.searchParams.set('rev',manifest.source_commit);
      const manifestUrl=new URL('studio-version.json',base);
      manifestUrl.searchParams.set('rev',manifest.source_commit);
      const served=await page.request.get(manifestUrl.href,{timeout:60000});
      assert(served.ok(),'Cannot read served manifest');
      manifestMatches(await served.json(),manifest);
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaLogisticEntry?.role==='infantry_logistic'&&window.__tarvokaLogisticEntry?.viewport_width>0&&window.__tarvokaLogisticEntry?.rear_alignment>0.65,null,{timeout:180000});
      const r=await page.evaluate(()=>window.__tarvokaLogisticEntry);
      receipt(r,manifest);
      assert(await page.locator('a[href="?unidad=logistico"]').count()>0,'Missing direct link');
      await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
      const png=await page.screenshot({path:path.join(out,'logistic-'+name+'.png')});
      const proof=pixels(PNG.sync.read(png),await page.locator('#canvas').boundingBox(),r.holder_normalized,r.pack_rect,await page.locator('#tarvoka-a02-compact-nav').boundingBox());
      assert(errors.length===0,errors.join('\n'));
      fs.writeFileSync(path.join(out,'logistic-'+name+'.json'),JSON.stringify({name,model:r,pixel_proof:proof,errors,source_commit:manifest.source_commit},null,2));
      console.log('PASS ACTUAL LOGISTIC WEBGL',name,r.revision,r.pack_triangles);
      await page.close();
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
