const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const crypto=require('node:crypto');
const base=process.env.SNIPER_STUDIO_BASE||'http://127.0.0.1:8129/';
const publicRun=Boolean(process.env.SNIPER_STUDIO_BASE);
const out=process.env.SNIPER_EVIDENCE_DIR||'build/qa/sniper-browser';
const manifestPath=process.env.SNIPER_MANIFEST||out+'/studio-version.json';
const manifest=JSON.parse(fs.readFileSync(manifestPath,'utf8'));
fs.mkdirSync(out,{recursive:true});
function digest(file){return crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex');}
(async()=>{
  const hex40=/^[a-f0-9]{40}$/,hex64=/^[a-f0-9]{64}$/;
  if(manifest.sniper_preview_revision!=='V97-review'||
    !hex40.test(manifest.source_commit)||!hex40.test(manifest.sniper_art_source_commit)||
    !hex64.test(manifest.bundle_sha256)||!hex64.test(manifest.sniper_preview_sculpt_sha256)||
    !hex64.test(manifest.sniper_preview_kit_sha256))
    throw Error('Missing exact sniper source identity');
  if(publicRun){
    const expected={source_commit:process.env.EXPECTED_SOURCE,bundle_sha256:process.env.EXPECTED_BUNDLE,
      sniper_preview_revision:process.env.EXPECTED_SNIPER_REVISION,sniper_art_source_commit:process.env.EXPECTED_SNIPER_PIN,
      sniper_preview_sculpt_sha256:process.env.EXPECTED_SNIPER_SCULPT,sniper_preview_kit_sha256:process.env.EXPECTED_SNIPER_KIT};
    const url=new URL('studio-version.json',base);
    url.searchParams.set('rev',manifest.source_commit);
    url.searchParams.set('qa','sniper-public');
    const response=await fetch(url,{cache:'no-store',headers:{'Cache-Control':'no-cache'}});
    if(!response.ok)throw Error('Public sniper manifest HTTP '+response.status);
    const served=await response.json();
    for(const key of Object.keys(expected)){
      if(!expected[key]||manifest[key]!==expected[key]||served[key]!==expected[key])
        throw Error('Public sniper identity mismatch: '+key);
    }
    fs.writeFileSync(out+'/studio-version.json',JSON.stringify(served,null,2));
  }else if(manifest.sniper_preview_sculpt_sha256!==digest('scripts/ui/SniperStudioSculptReview.gd')||
    manifest.sniper_preview_kit_sha256!==digest('scripts/ui/SniperStudioKitReview.gd'))
    throw Error('Missing or mismatched exact sniper source manifest');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try {
    for(const [name,alias,width,height,mobile] of [['desktop','francotirador',1280,720,false],['landscape-mobile','sniper',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,isMobile:mobile,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      let info=null;
      try{
      const url=new URL(base);
      url.searchParams.set('unidad',alias);
      url.searchParams.set('rev',manifest.source_commit);
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaSniperEntry?.role==='infantry_sniper',null,{timeout:180000});
      info=await page.evaluate(()=>window.__tarvokaSniperEntry);
      if(info.revision!==manifest.sniper_preview_revision||!info.review_only||info.lod!==13||
        info.crown_vertices!==2112||!info.optics||!info.native_viewport||info.visible_meshes<100||
        !Array.isArray(info.transparent_meshes)||info.transparent_meshes.length)
        throw Error('Wrong actual sniper model '+JSON.stringify(info));
      const canvas=await page.locator('#canvas').boundingBox();
      const holder=info.holder_normalized;
      if(!canvas||!Array.isArray(holder)||holder.length!==4||!holder.every(Number.isFinite))
        throw Error('Missing native viewport holder');
      const [a,b,c,d]=holder;
      const x0=Math.ceil(canvas.x+canvas.width*a),y0=Math.ceil(canvas.y+canvas.height*b);
      const x1=Math.floor(canvas.x+canvas.width*c),y1=Math.floor(canvas.y+canvas.height*d);
      const menuLocator=page.locator('#tarvoka-a02-compact-nav');
      const linkCount=await page.locator('a[href="?unidad=francotirador"]').count();
      if(await menuLocator.count()!==1||linkCount!==1)throw Error('Missing compact sniper navigation or direct link');
      const menu=await menuLocator.boundingBox({timeout:5000});
      if(!menu)throw Error('Compact sniper menu has no visible bounds');
      await page.waitForTimeout(500);
      const screenshot=await page.screenshot({path:out+'/'+name+'.png'});
      const image=PNG.sync.read(screenshot);
      if(image.width!==width||image.height!==height||x0<0||y0<0||x1>width||y1>height||x1-x0<120||y1-y0<120)
        throw Error('Invalid or clipped viewport rectangle');
      const framing=info.framing;
      if(!framing||framing.focus!=='general'||!['width_ratio','height_ratio','center_x_ratio','center_y_ratio'].every(k=>Number.isFinite(framing[k]))||Math.abs(framing.center_x_ratio)+framing.width_ratio/2>0.43||Math.abs(framing.center_y_ratio)+framing.height_ratio/2>0.41)
        throw Error('Sniper actual mesh projection clipped or off center '+JSON.stringify(framing));
      let pixels=0,background=0,foreground=0,edgePixels=0,edgeForeground=0;
      const edgeMargin=Math.max(2,Math.floor((y1-y0)*0.02));
      for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
        if(menu&&x>=menu.x-4&&x<=menu.x+menu.width+4&&y>=menu.y-4&&y<=menu.y+menu.height+4)continue;
        const i=(y*image.width+x)*4;
        const delta=Math.abs(image.data[i]-20)+Math.abs(image.data[i+1]-35)+Math.abs(image.data[i+2]-45);
        pixels++;if(delta<=12)background++;if(delta>40)foreground++;
        if(y<y0+edgeMargin||y>=y1-edgeMargin){edgePixels++;if(delta>40)edgeForeground++;}
      }
      const proof={rect:[x0,y0,x1,y1],background_ratio:background/Math.max(1,pixels),foreground_ratio:foreground/Math.max(1,pixels),edge_foreground_ratio:edgeForeground/Math.max(1,edgePixels)};
      fs.writeFileSync(out+'/'+name+'.json',JSON.stringify({info,proof,errors,linkCount,public:publicRun,source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256},null,2));
      if(errors.length||proof.background_ratio<0.10||proof.foreground_ratio<0.005||proof.edge_foreground_ratio>0.001)
        throw Error('Blank or failed sniper WebGL canvas '+JSON.stringify({proof,errors}));
      console.log('PASS ACTUAL SNIPER WEBGL',name,info.crown_vertices,info.visible_meshes);
      }catch(e){
        // Preserve useful evidence even when navigation or model validation fails.
        try{await page.screenshot({path:out+'/failure-'+name+'.png',timeout:15000});}catch(captureError){errors.push('Screenshot: '+String(captureError));}
        fs.writeFileSync(out+'/failure-'+name+'.json',JSON.stringify({name,alias,info,errors,error:String(e),source_commit:manifest.source_commit,public:publicRun},null,2));
        throw e;
      }finally{await page.close();}
    }
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
