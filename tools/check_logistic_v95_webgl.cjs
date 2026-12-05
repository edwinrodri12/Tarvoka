'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs'), path=require('node:path');
const {pixels,receipt,manifestMatches}=require('./logistic_webgl_pixels.cjs');

function bounds(holder,rect,canvas,image,menu){
  for(const r of [holder,rect])assert(Array.isArray(r)&&r.length===4&&r.every(n=>Number.isFinite(n)&&n>=0&&n<=1)&&r[0]<r[2]&&r[1]<r[3],'Invalid projected rectangle');
  assert(canvas&&['x','y','width','height'].every(k=>Number.isFinite(canvas[k]))&&canvas.width>0&&canvas.height>0,'Invalid canvas');
  const [x,y,r,b]=holder,[u,v,w,h]=rect;
  const x0=Math.ceil(canvas.x+canvas.width*(x+(r-x)*u)-1e-7),y0=Math.ceil(canvas.y+canvas.height*(y+(b-y)*v)-1e-7);
  const x1=Math.floor(canvas.x+canvas.width*(x+(r-x)*w)+1e-7),y1=Math.floor(canvas.y+canvas.height*(y+(b-y)*h)+1e-7);
  assert(x0>=0&&y0>=0&&x1<=image.width&&y1<=image.height&&x1-x0>=3&&y1-y0>=3,'Canteen outside visible canvas');
  assert(menu&&['x','y','width','height'].every(k=>Number.isFinite(menu[k]))&&menu.width>=0&&menu.height>=0,'Missing menu bounds');
  assert(!(x0<menu.x+menu.width&&x1>menu.x&&y0<menu.y+menu.height&&y1>menu.y),'Canteen obscured by navigation');
  return [x0,y0,x1,y1];
}
function changedPixels(before,after,rect){
  assert(before.width===after.width&&before.height===after.height&&before.data.length===after.data.length&&after.data.length===after.width*after.height*4,'Different raster sizes');
  const [x0,y0,x1,y1]=rect;
  assert(x0>=0&&y0>=0&&x1<=after.width&&y1<=after.height&&x0<x1&&y0<y1,'Invalid raster area');
  let count=0,changed=0,foreground=0,colors=new Set();
  for(let y=y0;y<y1;y++)for(let x=x0;x<x1;x++){
    const i=4*(y*after.width+x),r=after.data[i],g=after.data[i+1],b=after.data[i+2];
    assert(before.data[i+3]===255&&after.data[i+3]===255,'Transparent raster');
    count++;
    if(Math.abs(r-before.data[i])+Math.abs(g-before.data[i+1])+Math.abs(b-before.data[i+2])>24)changed++;
    if(Math.abs(r-20)+Math.abs(g-35)+Math.abs(b-45)>25){foreground++;colors.add((r>>4)*256+(g>>4)*16+(b>>4));}
  }
  assert(foreground/count>0.15&&colors.size>=3,'Blank or uniform canteen area');
  assert(changed>=6&&changed/count>=0.03,'Canteen raster did not materially change');
  return {rect,changed_pixels:changed,changed_ratio:changed/count,foreground_ratio:foreground/count,color_bins:colors.size};
}
function verifyManifest(actual,expected){
  manifestMatches(actual,expected);
  assert.equal(actual.logistic_v95_revision,'V95-review');
  assert.equal(expected.logistic_v95_revision,actual.logistic_v95_revision);
  assert.equal(actual.logistic_v95_entry,'?unidad=logistico&arte=v95');
  assert.equal(expected.logistic_v95_entry,actual.logistic_v95_entry);
  assert.match(expected.logistic_v95_kit_sha256,/^[0-9a-f]{64}$/);
  assert.equal(actual.logistic_v95_kit_sha256,expected.logistic_v95_kit_sha256);
}
function verifyReceipt(actual,baseline,manifest){
  receipt(baseline,manifest);
  assert.equal(actual.revision,'V95-review');
  // Preserve every existing V94.5 framing, pack and opacity gate. Only
  // the explicit revision label differs; the new geometry has extra gates.
  receipt({...actual,revision:'V94.5'},manifest);
  assert.equal(actual.physical_canteens,true);
  assert.equal(actual.damage_stage,0);
  assert.equal(actual.faction,baseline.faction);
  assert.equal(actual.visible_meshes,baseline.visible_meshes);
  assert.equal(actual.viewport_width,baseline.viewport_width);
  assert.equal(actual.viewport_height,baseline.viewport_height);
  for(const key of ['height_ratio','width_ratio','center_x_ratio','center_y_ratio'])assert(Math.abs(actual.framing[key]-baseline.framing[key])<=0.005,'Different comparison framing '+key);
  for(let i=0;i<4;i++)assert(Math.abs(actual.holder_normalized[i]-baseline.holder_normalized[i])<=0.002,'Different viewport holder');
  assert(Array.isArray(actual.canteens)&&actual.canteens.length===2,'Missing canteens');
  assert.deepEqual(actual.canteens.map(b=>b.side).sort((a,b)=>a-b),[-1,1]);
  for(const b of actual.canteens)assert.equal(b.triangles,576);
}
function controlCenter(rect,canvas){
  assert(Array.isArray(rect)&&rect.length===4&&rect.every(n=>Number.isFinite(n)&&n>=0&&n<=1)&&rect[0]<rect[2]&&rect[1]<rect[3],'Invisible or invalid native control');
  assert(canvas&&['x','y','width','height'].every(k=>Number.isFinite(canvas[k]))&&canvas.width>0&&canvas.height>0,'Invalid control canvas');
  assert((rect[2]-rect[0])*canvas.width>=24&&(rect[3]-rect[1])*canvas.height>=24,'Native control too clipped for input');
  return {x:canvas.x+canvas.width*(rect[0]+rect[2])/2,y:canvas.y+canvas.height*(rect[1]+rect[3])/2};
}
function outsideInteractionPixels(before,after,holder,rects,canvas){
  assert(before.width===after.width&&before.height===after.height,'Different interaction raster sizes');
  const view=[Math.ceil(canvas.x+canvas.width*holder[0]-1e-7),Math.ceil(canvas.y+canvas.height*holder[1]-1e-7),Math.floor(canvas.x+canvas.width*holder[2]+1e-7),Math.floor(canvas.y+canvas.height*holder[3]+1e-7)];
  const [l,t,r,b]=view;
  assert(l>=0&&t>=0&&r<=after.width&&b<=after.height&&l<r&&t<b,'Invalid interaction viewport');
  let changed=0,outside=0;
  for(let y=t;y<b;y++)for(let x=l;x<r;x++){
    const i=4*(y*after.width+x);
    assert(before.data[i+3]===255&&after.data[i+3]===255,'Transparent interaction viewport');
    if(Math.abs(before.data[i]-after.data[i])+Math.abs(before.data[i+1]-after.data[i+1])+Math.abs(before.data[i+2]-after.data[i+2])<=24)continue;
    changed++;
    if(!rects.some(([a,c,d,e])=>x>=a-4&&x<d+4&&y>=c-4&&y<e+4))outside++;
  }
  assert.equal(outside,0,'Unexpected changed body pixels after actual click');
  return {changed_viewport_pixels:changed,changed_outside_canteens:outside,allowed_margin_pixels:4};
}
function interactionPixels(before,after,baseline,restored,manifest,canvas,menu){
  verifyReceipt(restored,baseline,manifest);
  assert(!Object.hasOwn(baseline,'canteens'),'Baseline retains stale V95 geometry');
  const canteens=restored.canteens.map(b=>({side:b.side,...changedPixels(before,after,bounds(restored.holder_normalized,b.rect,canvas,after,menu))}));
  return {canteens,isolation:outsideInteractionPixels(before,after,restored.holder_normalized,canteens.map(b=>b.rect),canvas)};
}
async function verifyRealComparisonInput(page,mobile,manifest,initial,out,name,PNG){
  const read=()=>page.evaluate(()=>window.__tarvokaLogisticEntry);
  const wait=async (revision,tab,control)=> {
    await page.waitForFunction(({revision,tab,control})=>{
      const r=window.__tarvokaLogisticEntry,c=r?.review_controls;
      return r?.revision===revision&&c?.tab===tab&&Array.isArray(c?.[control])&&c[control].length===4;
    },{revision,tab,control},{timeout:20000});
    return read();
  };
  const click=async (r,key)=>{
    const p=controlCenter(r.review_controls[key],await page.locator('#canvas').boundingBox());
    if(mobile)await page.touchscreen.tap(p.x,p.y);else await page.mouse.click(p.x,p.y);
    return p;
  };
  const first=await wait('V95-review',0,'camera');
  assert.match(first.model_instance_id,/^[0-9]+$/);
  assert.equal(first.model_instance_id,initial.model_instance_id);
  const cameraPoint=await click(first,'camera');
  const candidate=await wait('V95-review',1,'baseline');
  assert.equal(candidate.faction,initial.faction);
  const baselinePoint=await click(candidate,'baseline');
  const baseline=await wait('V94.5',1,'candidate');
  receipt(baseline,manifest);
  assert(!Object.hasOwn(baseline,'canteens'),'Baseline retains stale V95 geometry');
  assert.equal(baseline.faction,initial.faction);
  assert.equal(baseline.model_instance_id,initial.model_instance_id,'Baseline recreated body');
  const settle=()=>page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
  await settle();
  const before=PNG.sync.read(await page.screenshot({path:path.join(out,'interaction-v94-'+name+'.png')}));
  const candidatePoint=await click(baseline,'candidate');
  const restored=await wait('V95-review',1,'baseline');
  verifyReceipt(restored,baseline,manifest);
  assert.equal(restored.faction,initial.faction);
  assert.equal(restored.model_instance_id,initial.model_instance_id,'Candidate recreated body');
  await settle();
  const after=PNG.sync.read(await page.screenshot({path:path.join(out,'interaction-v95-'+name+'.png')}));
  const canvas=await page.locator('#canvas').boundingBox(),menu=await page.locator('#tarvoka-a02-compact-nav').boundingBox();
  const proof=interactionPixels(before,after,baseline,restored,manifest,canvas,menu);
  return {input:mobile?'touch':'mouse',sequence:['V95-review','V94.5','V95-review'],cameraPoint,baselinePoint,candidatePoint,baseline,restored,...proof};
}
function selfTest(){
  const make=()=>({width:32,height:32,data:Buffer.from(Array.from({length:1024},()=>[20,35,45,255]).flat())});
  const before=make(),after=make(),rect=[8,8,20,20],holder=[0,0,1,1],canvas={x:0,y:0,width:32,height:32},menu={x:0,y:0,width:4,height:4};
  for(let y=8;y<20;y++)for(let x=8;x<20;x++){let i=4*(y*32+x);after.data[i]=80+(x%4)*20;after.data[i+1]=130;after.data[i+2]=70;}
  assert.deepEqual(bounds(holder,[.25,.25,.625,.625],canvas,after,menu),rect);
  assert.equal(changedPixels(before,after,rect).changed_pixels,144);
  assert.throws(()=>changedPixels(after,after,rect));
  assert.throws(()=>changedPixels(before,before,rect));
  assert.throws(()=>bounds(holder,[.25,.25,.625,.625],canvas,after,{x:10,y:10,width:4,height:4}));
  assert.throws(()=>bounds(holder,[-.1,.25,.625,.625],canvas,after,menu));
  assert.throws(()=>bounds(holder,[.25,.25,.26,.26],canvas,after,menu));
  assert.throws(()=>bounds(holder,[.25,.25,.625,.625],canvas,after,null));
  console.log('PASS V95 raster controls: 8');
  assert.equal(outsideInteractionPixels(before,after,holder,[rect],canvas).changed_outside_canteens,0);
  const outside={...after,data:Buffer.from(after.data)};
  outside.data[4*(1*32+1)]=200;
  assert.throws(()=>outsideInteractionPixels(before,outside,holder,[rect],canvas));
  console.log('PASS V95 click isolation controls: 2');
  assert.deepEqual(controlCenter([.25,.25,.75,.75],{x:10,y:20,width:100,height:100}),{x:60,y:70});
  assert.throws(()=>controlCenter([],{x:0,y:0,width:100,height:100}));
  assert.throws(()=>controlCenter([.9,.9,1,1],{x:0,y:0,width:100,height:100}));
  assert.throws(()=>controlCenter([.2,.2,.8,1.2],{x:0,y:0,width:100,height:100}));
  assert.throws(()=>controlCenter([.2,.2,.8,.8],null));
  console.log('PASS V95 native control geometry: 5');
}
async function main(){
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
  const {PNG}=require(process.cwd()+'/node_modules/pngjs');
  const base=process.env.LOGISTIC_STUDIO_BASE||'http://127.0.0.1:8129/';
  const baselineDir=process.env.LOGISTIC_BASELINE_DIR||'build/qa/logistic-browser';
  const out=process.env.LOGISTIC_V95_EVIDENCE_DIR||'build/qa/logistic-v95-browser';
  const manifest=JSON.parse(fs.readFileSync(path.join(baselineDir,'studio-version.json'),'utf8'));
  verifyManifest(manifest,manifest);
  fs.mkdirSync(out,{recursive:true});
  fs.writeFileSync(path.join(out,'studio-version.json'),JSON.stringify(manifest,null,2));
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try{
    for(const [name,width,height,mobile] of [['desktop',1280,720,false],['landscape-mobile',844,390,true]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,isMobile:mobile,hasTouch:mobile});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      try{
        const previous=JSON.parse(fs.readFileSync(path.join(baselineDir,'logistic-'+name+'.json'),'utf8'));
        assert.equal(previous.source_commit,manifest.source_commit);
        assert.deepEqual(previous.errors,[]);
        const before=PNG.sync.read(fs.readFileSync(path.join(baselineDir,'logistic-'+name+'.png')));
        const url=new URL(base);url.searchParams.set('unidad','logistico');url.searchParams.set('arte','v95');url.searchParams.set('rev',manifest.source_commit);
        const manifestUrl=new URL('studio-version.json',base);manifestUrl.searchParams.set('rev',manifest.source_commit);
        const served=await page.request.get(manifestUrl.href,{timeout:60000});
        assert(served.ok(),'Cannot read served manifest');
        verifyManifest(await served.json(),manifest);
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaLogisticEntry?.role==='infantry_logistic'&&window.__tarvokaLogisticEntry?.rear_alignment>0.65&&window.__tarvokaLogisticEntry?.viewport_width>0,null,{timeout:180000});
        const model=await page.evaluate(()=>window.__tarvokaLogisticEntry);
        verifyReceipt(model,previous.model,manifest);
        assert(await page.locator('a[href="?unidad=logistico&arte=v95"]').count()>0,'Missing candidate link');
        await page.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
        const png=await page.screenshot({path:path.join(out,'logistic-v95-'+name+'.png')});
        const after=PNG.sync.read(png),canvas=await page.locator('#canvas').boundingBox(),menu=await page.locator('#tarvoka-a02-compact-nav').boundingBox();
        assert.equal(after.width,width);assert.equal(after.height,height);
        const pack=pixels(after,canvas,model.holder_normalized,model.pack_rect,menu);
        const canteens=model.canteens.map(b=>({side:b.side,...changedPixels(before,after,bounds(model.holder_normalized,b.rect,canvas,after,menu))}));
        const interaction=await verifyRealComparisonInput(page,mobile,manifest,model,out,name,PNG);
        assert.deepEqual(errors,[]);
        fs.writeFileSync(path.join(out,'logistic-v95-'+name+'.json'),JSON.stringify({name,source_commit:manifest.source_commit,model,pack,canteens,interaction,errors},null,2));
        console.log('PASS ACTUAL LOGISTIC V95 WEBGL',name,canteens);
      }catch(error){
        await page.screenshot({path:path.join(out,'failed-'+name+'.png')}).catch(()=>{});
        const receipt=await page.evaluate(()=>window.__tarvokaLogisticEntry||{}).catch(()=>({}));
        fs.writeFileSync(path.join(out,'failed-'+name+'.json'),JSON.stringify({error:String(error),errors,receipt,source_commit:manifest.source_commit},null,2));
        throw error;
      }finally{await page.close();}
    }
  }finally{await browser.close();}
}
if(require.main===module){if(process.argv.includes('--self-test'))selfTest();else main().catch(e=>{console.error(e);process.exitCode=1;});}
module.exports={bounds,changedPixels,verifyManifest,verifyReceipt,interactionPixels,outsideInteractionPixels};
