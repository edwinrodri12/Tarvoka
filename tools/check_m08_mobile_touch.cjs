'use strict';
// Real browser touch input on an already verified archived Godot PCK.
// The native role picker is opened by touch, then navigated with real keys.
// This is not an all-touch role selection or physical Android certification.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const {identity,checkModel}=require('./check_m08_studio.cjs');
const {opaqueRgbSha}=require('./check_m07_studio.cjs');
const {chromium}=require('playwright-core');
const {PNG}=require('pngjs');
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
// The approved archived mobile layout has a 530px native left viewport.
// Exclude the HTML menu and sidebar from the measured region.
const REGION={left:0,top:45,right:530,bottom:390};
function viewportDelta(a,b){
  assert.equal(a.width,844);assert.equal(b.width,844);assert.equal(a.height,390);assert.equal(b.height,390);
  let changed=0;
  for(let y=REGION.top;y<REGION.bottom;y++)for(let x=REGION.left;x<REGION.right;x++){
    const i=(y*a.width+x)*4;
    if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>=8)changed++;
  }
  return changed;
}
async function main(){
 const web=process.argv[2],out=process.argv[3];
 if(!web||!out)throw Error('usage: node check_m08_mobile_touch.cjs WEB_DIR EVIDENCE_DIR');
 fs.mkdirSync(out,{recursive:true});
 const manifest=JSON.parse(fs.readFileSync(path.join(web,'studio-version.json')));
 assert.equal(manifest.source_commit,'c5f2e742b235210ac3ba2639ccec06016767b3f3','exact archived checkout');
 assert.equal(manifest.bundle_sha256,'fa0bcd3165898e2820356da29d4638791abc0c7663ba8dad3267d265b4fa16f1','exact archived PCK digest');
 assert.equal(manifest.m08_status,'EN REVISION');
 assert.equal(sha(fs.readFileSync(path.join(web,'index.pck'))),manifest.bundle_sha256);
 const base='http://127.0.0.1:8127/';
 assert.equal(identity(await (await fetch(base+'studio-version.json')).json()),identity(manifest));
 assert.equal(sha(Buffer.from(await (await fetch(base+'index.pck')).arrayBuffer())),manifest.bundle_sha256);
 const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 try{
  const page=await browser.newPage({viewport:{width:844,height:390},deviceScaleFactor:1,isMobile:true,hasTouch:true});
  const errors=[];
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('console',msg=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(msg.text()))errors.push(msg.text())});
  await page.addInitScript(()=>{
   window.__m08ObservedTouch=[];
   document.addEventListener('touchstart',e=>{
    const t=e.changedTouches[0];
    window.__m08ObservedTouch.push({trusted:e.isTrusted,target:e.target.tagName,x:t.clientX,y:t.clientY});
   },{capture:true,passive:true});
   window.__m08InputTrace=[];
   for(const type of ['touchstart','touchend','touchcancel','pointerdown','pointerup','pointercancel','mousedown','mouseup','click','keydown','keyup']){
    document.addEventListener(type,e=>{
     const t=e.changedTouches?.[0]||e;
     window.__m08InputTrace.push({type, trusted:e.isTrusted,target:e.target.tagName,x:t.clientX??null,y:t.clientY??null,key:e.key??null,pointerType:e.pointerType??null,at:performance.now()});
    },{capture:true,passive:true});
   }
  });
  const url=new URL(base);
  for(const [k,v] of Object.entries({unidad:'usv',rev:manifest.source_commit,dano:'0',m08_qa:'1'}))url.searchParams.set(k,v);
  await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
  await page.waitForFunction(()=>window.__tarvokaM08Entry?.stage===0&&window.__tarvokaM08Selector?.usv===true,null,{timeout:180000});
  checkModel(await page.evaluate(()=>window.__tarvokaM08Entry),0);
  assert.ok(await page.evaluate(()=>navigator.maxTouchPoints>0),'touch context unavailable');
  const get=()=>page.evaluate(()=>window.__tarvokaM08Selector);
  const initial=await get();
  async function selectByTouchAndKeys(target,expectedRole){
   const before=await get(),rect=await page.locator('canvas').first().boundingBox();
   assert.ok(rect&&rect.width>0&&rect.height>0&&!before.menu_open);
   assert.ok(Number.isInteger(target)&&target>=0&&target<before.items&&Number.isFinite(before.picker_x)&&Number.isFinite(before.picker_y)&&before.picker_x>0&&before.picker_x<1&&before.picker_y>0&&before.picker_y<1);
   const n=await page.evaluate(()=>window.__m08ObservedTouch.length);
   await page.touchscreen.tap(rect.x+rect.width*before.picker_x,rect.y+rect.height*before.picker_y);
   await page.waitForFunction(()=>window.__tarvokaM08Selector?.menu_open===true,null,{timeout:15000});
   const touch=await page.evaluate(n=>window.__m08ObservedTouch.slice(n),n);
   assert.ok(touch.some(e=>e.trusted&&e.target==='CANVAS'),'no trusted canvas touch recorded');
   let current=await get(),focus=[current.focused];
   for(let i=0;current.focused!==target&&i<before.items+2;i++){
    const last=current.focused;
    await page.keyboard.press(last<0||last<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM08Selector?.menu_open===true&&window.__tarvokaM08Selector.focused!==last,last,{timeout:10000});
    current=await get();focus.push(current.focused);
   }
   assert.equal(current.focused,target,'native keyboard focus after touch');
   await page.keyboard.press('Enter');
   await page.waitForFunction(({target,expectedRole,old})=>{const s=window.__tarvokaM08Selector;return s&&!s.menu_open&&s.selected===target&&s.role===expectedRole&&s.model_id!==old},{target,expectedRole,old:before.model_id},{timeout:30000});
   const after=await get();
   assert.equal(after.same_viewport,true);assert.equal(after.viewport_id,before.viewport_id);
   return {before:before.role,after:after.role,viewport:after.viewport_id,actor:after.model_id,touch,focus};
  }
  assert.ok(initial.usv_index!==initial.bastion_index&&initial.bastion_index>=0);
  const first=await selectByTouchAndKeys(initial.bastion_index,'apc');
  const second=await selectByTouchAndKeys(initial.usv_index,'m08_usv');
  const returned=await get();checkModel(returned.model,0);
  assert.notEqual(returned.model_id,initial.model_id);
  const menu=page.locator('#tarvoka-a02-compact-nav'),summary=menu.locator('summary');
  assert.equal(await menu.count(),1);assert.equal(await menu.getAttribute('open'),null);
  const beforeMenu=await page.evaluate(()=>window.__m08ObservedTouch.length);
  await summary.tap();
  const link=menu.locator('#tarvoka-engineer-build a[href="?unidad=m08"]');
  assert.equal(await link.count(),1);assert.equal(await link.innerText(),'M08 Dron naval V1.5');assert.ok(await link.isVisible());
  await summary.tap();
  assert.equal(await menu.getAttribute('open'),null);assert.equal(await link.isVisible(),false);
  const menuTouches=await page.evaluate(n=>window.__m08ObservedTouch.slice(n),beforeMenu);
  assert.ok(menuTouches.filter(e=>e.trusted&&e.target==='SUMMARY').length>=2,'two trusted summary touches required');
  await page.waitForTimeout(500);
  const screenshot=await page.screenshot({path:path.join(out,'m08-mobile-touch-D0.png')});
  const png=PNG.sync.read(screenshot);assert.equal(png.width,844);assert.equal(png.height,390);
  // These coordinates are from the original trusted mobile evidence for
  // this exact archived PCK, not a generic mobile layout or synthetic DOM.
  assert.equal(returned.model.viewport_width,530);
  assert.equal(returned.model.viewport_height,390);
  const canvas=await page.locator('canvas').first().boundingBox();
  assert.ok(canvas&&canvas.width===844&&canvas.height===390,'exact archived canvas layout');
  async function capture(name){
    const shot=await page.screenshot({path:path.join(out,name+'.png')});
    const decoded=PNG.sync.read(shot);
    assert.equal(decoded.width,844);assert.equal(decoded.height,390);
    return {image:decoded,png_sha256:sha(shot),rgb_sha256:opaqueRgbSha(decoded)};
  }
  async function tapControl(x,y){
    const n=await page.evaluate(()=>window.__m08ObservedTouch.length);
    await page.touchscreen.tap(canvas.x+x,canvas.y+y);
    const events=await page.evaluate(n=>window.__m08ObservedTouch.slice(n),n);
    assert.ok(events.some(e=>e.trusted&&e.target==='CANVAS'),'no trusted native control touch');
    return events;
  }
  await page.waitForTimeout(500);
  const idle=await capture('motion-idle');
  await page.waitForTimeout(350);
  const idle2=await capture('motion-idle-repeat');
  const drift=viewportDelta(idle.image,idle2.image);
  assert.ok(drift<=100,'idle viewport unstable: '+drift);
  const navigateTouch=await tapControl(612,346);
  const moving=[];
  for(let i=0;i<3;i++){
    await page.waitForTimeout(400);
    const frame=await capture('motion-move-'+i);
    moving.push({changed_pixels:viewportDelta(idle.image,frame.image),png_sha256:frame.png_sha256,rgb_sha256:frame.rgb_sha256});
  }
  const threshold=Math.max(200,4*drift+100);
  const navigatePassed=moving.filter(f=>f.changed_pixels>=threshold).length>=2;
  if(!navigatePassed){
    // Diagnostics cannot turn the failed original touch contract into PASS.
    // Fresh direct entry avoids a selector roundtrip as a confounding variable.
    const diag={scope:'archived PCK input diagnosis only',original:{moving,drift,threshold,trace:await page.evaluate(()=>window.__m08InputTrace)},variants:[]};
    const cdp=await page.context().newCDPSession(page);
    for(const mode of ['direct-touch','held-touch','mouse','keyboard']){
      try{
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(()=>window.__tarvokaM08Entry?.stage===0&&window.__tarvokaM08Selector?.usv===true,null,{timeout:180000});
        checkModel(await page.evaluate(()=>window.__tarvokaM08Entry),0);
        await page.waitForTimeout(600);
        const start=await capture('diag-'+mode+'-idle');
        const box=await page.locator('canvas').first().boundingBox();
        assert.ok(box&&box.width===844&&box.height===390);
        const x=box.x+612,y=box.y+346;
        const at=await page.evaluate(()=>window.__m08InputTrace.length);
        if(mode==='direct-touch')await page.touchscreen.tap(x,y);
        else if(mode==='held-touch'){
          await cdp.send('Input.dispatchTouchEvent',{type:'touchStart',touchPoints:[{x,y,id:0,radiusX:3,radiusY:3,force:1}]});
          try{await page.waitForTimeout(350)}finally{await cdp.send('Input.dispatchTouchEvent',{type:'touchEnd',touchPoints:[]})}
        }else if(mode==='mouse')await page.mouse.click(x,y);
        else {
          // Native UI focus via touch; keyboard activation is a distinct input.
          await page.touchscreen.tap(x,y);
          await page.waitForTimeout(250);
          await page.keyboard.press('Space');
          await page.keyboard.press('Enter');
        }
        const samples=[];
        for(let i=0;i<3;i++){
          await page.waitForTimeout(500);
          const frame=await capture('diag-'+mode+'-'+i);
          samples.push({changed_pixels:viewportDelta(start.image,frame.image),png_sha256:frame.png_sha256,rgb_sha256:frame.rgb_sha256});
        }
        const entry=await page.evaluate(()=>window.__tarvokaM08Entry);
        const trace=await page.evaluate(at=>window.__m08InputTrace.slice(at),at);
        diag.variants.push({mode,samples,trace,entry});
      }catch(err){diag.variants.push({mode,error:String(err)})}
      fs.writeFileSync(path.join(out,'diagnostic.json'),JSON.stringify(diag,null,2));
    }
    console.log('M08 motion diagnostic:',JSON.stringify(diag.variants.map(v=>({mode:v.mode,changes:v.samples?.map(f=>f.changed_pixels),error:v.error}))));
    throw Error('Original touch Navegar failed; diagnostic variants archived without relaxing gate');
  }
  const stopTouch=await tapControl(763,346);
  await page.waitForTimeout(650);
  const stopped=await capture('motion-stopped');
  const restored=viewportDelta(idle.image,stopped.image);
  assert.ok(restored<=Math.max(30,drift+20),'touch Detener failed to restore idle viewport: '+restored);
  assert.deepEqual(errors,[]);
  const motion={region:REGION,channel_delta_threshold:8,idle_drift:drift,motion_threshold:threshold,navigateTouch,stopTouch,moving,restored_pixels:restored,idle_png_sha256:idle.png_sha256,stopped_png_sha256:stopped.png_sha256};
  console.log('PASS M08 real mobile Navegar/Detener raster:',JSON.stringify({drift,moving:moving.map(f=>f.changed_pixels),restored}));
  const report={scope:'archived three-naval WebGL PCK; real touch opens selector, HTML menu and native motion controls; keyboard selects native roles; no device runtime or live deployment',source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,approved_art_sha256:manifest.m08_sources_sha256['scripts/ui/M08SurfaceDroneV1.gd'],width:844,height:390,route:[first,second],menuTouches,motion,png_sha256:sha(screenshot),rgb_sha256:opaqueRgbSha(png),errors};
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify(report,null,2));
  console.log('PASS M08 REAL MOBILE TOUCH: two native selector openings, keyboard roundtrip, two HTML menu taps, same viewport');
 }finally{await browser.close()}
}
main().catch(e=>{console.error(e);process.exitCode=1});
