const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const path=require('node:path');
const base=process.env.MEDIC_STUDIO_BASE||'http://127.0.0.1:8128/';
const out=process.env.MEDIC_EVIDENCE_DIR||'build/qa/medic-browser';
const manifest=JSON.parse(fs.readFileSync(process.env.MEDIC_MANIFEST||path.join(out,'studio-version.json'),'utf8'));
fs.mkdirSync(out,{recursive:true});
// Screenshot-level gate independent of camera AABB evidence.
function verifyRenderedMedic(image,canvas,holder,menu,headFraming=null){
  if(!canvas||!Array.isArray(holder)||holder.length!==4||!holder.every(Number.isFinite))
    throw Error('Missing actual native preview rectangle');
  const [hx0,hy0,hx1,hy1]=holder;
  const x0=Math.ceil(canvas.x+canvas.width*hx0),y0=Math.ceil(canvas.y+canvas.height*hy0);
  const x1=Math.floor(canvas.x+canvas.width*hx1),y1=Math.floor(canvas.y+canvas.height*hy1);
  const w=x1-x0,h=y1-y0;
  if(w<160||h<160||x0< -1||y0< -1||x1>image.width+1||y1>image.height+1)
    throw Error('Native preview is outside visible screenshot '+JSON.stringify({holder,canvas,x0,y0,x1,y1}));
  let count=0,bg=0,total=0,minX=x1,minY=y1,maxX=x0,maxY=y0;
  for(let y=Math.max(0,y0);y<Math.min(image.height,y1);y++){
    for(let x=Math.max(0,x0);x<Math.min(image.width,x1);x++){
      if(menu&&x>=menu.x-4&&x<=menu.x+menu.width+4&&y>=menu.y-4&&y<=menu.y+menu.height+4)continue;
      const i=(y*image.width+x)*4;
      const delta=Math.abs(image.data[i]-20)+Math.abs(image.data[i+1]-35)+Math.abs(image.data[i+2]-45);
      total++;
      if(delta<=12){bg++;continue;}
      if(delta<=40)continue;
      count++;
      minX=Math.min(minX,x);minY=Math.min(minY,y);
      maxX=Math.max(maxX,x);maxY=Math.max(maxY,y);
    }
  }
  const proof={rect:[x0,y0,x1,y1],background_ratio:bg/Math.max(1,total),foreground_ratio:count/Math.max(1,total),
    margins:[(minX-x0)/w,(minY-y0)/h,(x1-1-maxX)/w,(y1-1-maxY)/h],
    height_ratio:(maxY-minY+1)/h};
  // A head close-up intentionally crops the body below the neck.
  // Only the actual head must be unclipped. Inspect the top half
  // of the native projected head/neck envelope independently of
  // the full-body pixel margins (which stay strict).
  if(headFraming){
    const f=headFraming;
    const cx=0.5+f.center_x_ratio,cy=0.5-f.center_y_ratio;
    const left=Math.max(x0,Math.ceil(x0+w*(cx-f.width_ratio*0.5)));
    const right=Math.min(x1,Math.floor(x0+w*(cx+f.width_ratio*0.5)));
    const top=Math.max(y0,Math.ceil(y0+h*(cy-f.height_ratio*0.5)));
    const bottom=Math.min(y1,Math.floor(y0+h*cy));
    let headCount=0,headTotal=0;
    for(let y=top;y<bottom;y++)for(let x=left;x<right;x++){
      if(menu&&x>=menu.x-4&&x<=menu.x+menu.width+4&&y>=menu.y-4&&y<=menu.y+menu.height+4)continue;
      const i=(y*image.width+x)*4;
      const delta=Math.abs(image.data[i]-20)+Math.abs(image.data[i+1]-35)+Math.abs(image.data[i+2]-45);
      headCount+=delta>40?1:0;headTotal++;
    }
    proof.head_roi=[left,top,right,bottom];
    proof.head_foreground_ratio=headCount/Math.max(1,headTotal);
    if(right-left<40||bottom-top<40||proof.margins[1]<0.025||proof.head_foreground_ratio<0.12||
      proof.background_ratio<0.10||proof.foreground_ratio<0.008||proof.height_ratio<0.30)
      throw Error('Medical head pixels blank or clipped '+JSON.stringify(proof));
  }else if(proof.background_ratio<0.35||proof.foreground_ratio<0.008||proof.height_ratio<0.30||
    proof.margins.some(v=>v<0.025))
    throw Error('Actual rendered medical pixels clipped, blank or wrong viewport '+JSON.stringify(proof));
  return proof;
}
(async()=>{
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try {
    const bodySizes={};
    if(manifest.medic_head_link!==1)throw Error('Missing medical head-link contract');
    for(const [name,width,height,mobile,head] of [['desktop',1280,720,false,false],['landscape-mobile',844,390,true,false],['desktop-head',1280,720,false,true],['landscape-mobile-head',844,390,true,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,isMobile:mobile,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      const url=new URL(base);
      url.searchParams.set('unidad','medico');
      if(head)url.searchParams.set('vista','casco');
      url.searchParams.set('rev',manifest.source_commit);
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(f=>window.__tarvokaMedicEntry?.role==='infantry_medic'&&window.__tarvokaMedicEntry?.framing?.viewport_width>0&&window.__tarvokaMedicEntry?.framing?.focus===f,head?'helmet':'general',{timeout:180000});
      const medic=await page.evaluate(()=>window.__tarvokaMedicEntry);
      const medicalLink=await page.locator('a[href="?unidad=medico"]').count();
      const headLink=await page.locator('a[href="?unidad=medico&vista=casco"]').count();
      if(headLink<1)throw Error('Missing real head review link');
      if(medic.role!=='infantry_medic'||medic.revision!==manifest.medic_preview_revision||!medic.review_only||medic.pieces!==10||medic.curved_helmet_parts!==2||medic.forearm_parts!==2||medic.case_hardware!==2||!medic.protected_collar||!medic.panoramic_lens||!medic.fitted_optics||medic.sculpted_armor!==3||medic.lower_armor!==6||medic.knee_caps!==2||medic.load_harness!==4||medic.case_protection!==4||medic.shoulder_plates!==4||medic.shoulder_rims!==4||medic.sleeve_clearance!==4||medic.tucked_sleeves!==2||medic.continuous_seams!==2||medic.dorsal_badge!==1||medic.pack_closure!==1||medic.waist_bevel!==2||medic.strap_identifiers!==2||medic.front_plates!==3||medic.service_stance!==true||medic.service_lowered!==false||medic.service_attention!==true||medic.service_focused!==false||medic.face_parts!==8||medic.face_triangles!==720||medic.face_optics!==4||medic.ear_rings!==2||medic.legacy_clearance!==3||medic.jaw_integrated!==true||medic.smooth_helmet!==true||!medic.native_viewport||medic.lod!==13||medic.visible_meshes<100||medic.transparent_meshes.length||!medicalLink)
        throw Error('Actual shared Studio medical preview mismatch '+JSON.stringify({name,medic,errors,medicalLink}));
      const framing=medic.framing||{};
      const ratios=[framing.width_ratio,framing.height_ratio,framing.center_x_ratio,framing.center_y_ratio];
      if(!ratios.every(Number.isFinite)||framing.focus!==(head?'helmet':'general')||framing.zoom!==1||
         framing.width_ratio>0.83||framing.height_ratio>0.79||
         Math.max(framing.width_ratio,framing.height_ratio)<0.74||
         Math.abs(framing.center_x_ratio)>0.02||Math.abs(framing.center_y_ratio)>0.02)
        throw Error('Medical frame clipped, tiny or off-center '+JSON.stringify({name,framing}));
      if(!Number.isFinite(framing.camera_size)||framing.camera_size<=0)throw Error('Invalid native camera size');
      if(head){
        const body=bodySizes[name.replace(/-head$/,'')];
        if(!body||framing.camera_size>=body*0.65)throw Error('Head link did not magnify same model '+JSON.stringify({name,body,framing}));
        if(!Number.isFinite(framing.front_alignment)||framing.front_alignment<0.995||framing.front_alignment>1.00001)throw Error('Head link is not face-on to actual geometry '+JSON.stringify({name,framing}));
      }else bodySizes[name]=framing.camera_size;
      const png=await page.screenshot({path:path.join(out,'medic-'+name+'.png')});
      const image=PNG.sync.read(png);
      if(image.width!==width||image.height!==height)throw Error('Unexpected medical screenshot dimensions');
      const canvas=await page.locator('#canvas').boundingBox();
      const menu=await page.locator('#tarvoka-a02-compact-nav').boundingBox();
      const pixel_proof=verifyRenderedMedic(image,canvas,framing.holder_normalized,menu,head?framing:null);
      fs.writeFileSync(path.join(out,'medic-'+name+'.json'),JSON.stringify({name,medic,errors,medicalLink,headLink,pixel_proof,source_commit:manifest.source_commit},null,2));
      if(errors.length)throw Error(errors.join('\n'));
      console.log('PASS ACTUAL MEDIC WEBGL',name,medic.revision,medic.visible_meshes);
      await page.close();
    }
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
