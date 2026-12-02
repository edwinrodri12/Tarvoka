const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs'), path=require('node:path');
const base=process.env.LOGISTIC_STUDIO_BASE||'http://127.0.0.1:8129/';
const out=process.env.LOGISTIC_EVIDENCE_DIR||'build/qa/logistic-browser';
const manifest=JSON.parse(fs.readFileSync(process.env.LOGISTIC_MANIFEST||path.join(out,'studio-version.json'),'utf8'));
fs.mkdirSync(out,{recursive:true});
function assert(ok,message){if(!ok)throw Error(message);}
function pixels(image,canvas,holder,pack){
  const [x0,y0,x1,y1]=holder, [u0,v0,u1,v1]=pack;
  const x=Math.ceil(canvas.x+canvas.width*(x0+(x1-x0)*u0));
  const y=Math.ceil(canvas.y+canvas.height*(y0+(y1-y0)*v0));
  const right=Math.floor(canvas.x+canvas.width*(x0+(x1-x0)*u1));
  const bottom=Math.floor(canvas.y+canvas.height*(y0+(y1-y0)*v1));
  assert(x>=0&&y>=0&&right<=image.width&&bottom<=image.height&&right-x>=16&&bottom-y>=16,'Pack pixels outside screenshot');
  let count=0,foreground=0,colors=new Set();
  for(let row=y;row<bottom;row++)for(let col=x;col<right;col++){
    const i=4*(row*image.width+col),r=image.data[i],g=image.data[i+1],b=image.data[i+2];
    count++;
    if(Math.abs(r-20)+Math.abs(g-35)+Math.abs(b-45)>25)foreground++;
    colors.add((r>>4)*256+(g>>4)*16+(b>>4));
  }
  assert(foreground/count>0.15&&colors.size>=6,'Pack render blank or uniform');
  return {rect:[x,y,right,bottom],foreground_ratio:foreground/count,color_bins:colors.size};
}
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
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaLogisticEntry?.role==='infantry_logistic'&&window.__tarvokaLogisticEntry?.viewport_width>0&&window.__tarvokaLogisticEntry?.rear_alignment>0.65,null,{timeout:180000});
      const r=await page.evaluate(()=>window.__tarvokaLogisticEntry);
      assert(r.revision===manifest.logistic_preview_revision&&r.review_only&&r.native_viewport&&r.physical_pack&&r.pack_parts===3&&r.pack_triangles===240&&r.lod===13&&r.visible_meshes>50&&r.transparent_meshes.length===0,'Wrong real logistic model '+JSON.stringify(r));
      assert(r.pack_rect.length===4&&r.pack_rect.every(Number.isFinite)&&r.pack_rect.every(n=>n>0&&n<1),'Clipped actual pack '+JSON.stringify(r.pack_rect));
      assert(r.holder_normalized.length===4&&r.holder_normalized.every(Number.isFinite),'Missing native viewport holder');
      assert(await page.locator('a[href="?unidad=logistico"]').count()>0,'Missing direct link');
      const png=await page.screenshot({path:path.join(out,'logistic-'+name+'.png')});
      const proof=pixels(PNG.sync.read(png),await page.locator('#canvas').boundingBox(),r.holder_normalized,r.pack_rect);
      assert(errors.length===0,errors.join('\n'));
      fs.writeFileSync(path.join(out,'logistic-'+name+'.json'),JSON.stringify({name,model:r,pixel_proof:proof,errors,source_commit:manifest.source_commit},null,2));
      console.log('PASS ACTUAL LOGISTIC WEBGL',name,r.revision,r.pack_triangles);
      await page.close();
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
