'use strict';
// Real input + read-only Godot post-draw receipt. No JS control API.
// Diagnostic only; this instrumented package must never be deployed.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto');
const {chromium}=require('playwright-core'),{PNG}=require('pngjs');
const {opaqueRgbSha}=require('./check_m07_studio.cjs');
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const layouts=[{width:1280,height:720,vw:966,touch:false,alias:'m08'},{width:844,height:390,vw:530,touch:true,alias:'usv'}];
function delta(a,b,l){
 assert.equal(a.width,l.width);assert.equal(b.width,l.width);assert.equal(a.height,l.height);assert.equal(b.height,l.height);
 let count=0;
 for(let y=45;y<l.height;y++)for(let x=0;x<l.vw;x++){
   const i=4*(y*l.width+x);
   if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>=8)count++;
 }
 return count;
}
async function main(){
 const [web,out]=process.argv.slice(2);
 assert.ok(web&&out);fs.mkdirSync(out,{recursive:true});
 const m=JSON.parse(fs.readFileSync(path.join(web,'studio-version.json')));
 const o=m.m08_motion_observer;
 assert.ok(o&&o.scope==='isolated-qa-not-deployable');
 assert.equal(m.source_commit,process.env.EXPECTED_SOURCE);
 assert.equal(m.m08_polish_candidate,'1.7');
 assert.match(process.env.EXPECTED_ART_SHA||'',/^[a-f0-9]{64}$/);
 assert.equal(m.m08_sources_sha256['scripts/ui/M08SurfaceDroneV1.gd'],process.env.EXPECTED_ART_SHA);
 assert.equal(m.m08_sources_sha256['scripts/ui/M08StudioControlsV1.gd'],'6b1f59f4b655ad4ceb3bc89664064d19d94267bb5a5bcf3f027841bdc6711961');
 assert.equal(o.instrumented_sha256,m.m08_sources_sha256['scripts/ui/CampUnifiedStudioAdapterV1.gd']);
 assert.equal(sha(fs.readFileSync(path.join(web,'index.pck'))),m.bundle_sha256);
 const base='http://127.0.0.1:8127/';
 assert.deepEqual(await (await fetch(base+'studio-version.json')).json(),m);
 assert.equal(sha(Buffer.from(await (await fetch(base+'index.pck')).arrayBuffer())),m.bundle_sha256);
 const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
 const report={scope:'instrumented shared host; real browser input; not public or hardware',source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,observer:o,views:[]};
 function save(){fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify(report,null,2))}
 try{
  for(const l of layouts){
   const view={layout:l,errors:[],actions:[]};report.views.push(view);
   const p=await browser.newPage({viewport:{width:l.width,height:l.height},deviceScaleFactor:1,isMobile:l.touch,hasTouch:l.touch});
   p.on('pageerror',e=>view.errors.push(String(e)));
   p.on('console',msg=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(msg.text()))view.errors.push(msg.text())});
   await p.addInitScript(()=>{
    window.__m08MotionInputs=[];
    for(const type of ['touchstart','touchend','mousedown','mouseup','pointerdown','pointerup','click']){
     document.addEventListener(type,e=>{
      const q=e.changedTouches?.[0]||e;
      window.__m08MotionInputs.push({type, trusted:e.isTrusted,target:e.target.tagName,x:q.clientX??null,y:q.clientY??null});
     },{capture:true,passive:true});
    }
   });
   try{
    const u=new URL(base);
    for(const [k,v] of Object.entries({unidad:l.alias,rev:m.source_commit,dano:'0',m08_qa:'1',m08_motion_qa:'1'}))u.searchParams.set(k,v);
    await p.goto(u.href,{waitUntil:'domcontentloaded',timeout:60000});
    await p.waitForFunction(()=>window.__tarvokaM08Motion?.buttons?.Navegar&&window.__tarvokaM08Motion?.buttons?.Detener,null,{timeout:180000});
    const snap=()=>p.evaluate(()=>window.__tarvokaM08Motion);
    const initial=await snap();view.initial=initial;
    assert.equal(initial.viewport_width,l.vw);assert.equal(initial.viewport_height,l.height);
    assert.equal(initial.action,'idle');assert.equal(initial.wake,false);assert.equal(initial.playing,false);
    async function capture(name){
     const pre=await snap();
     await p.waitForFunction(f=>window.__tarvokaM08Motion?.frame>f,pre.frame,{timeout:12000});
     await p.evaluate(()=>new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))));
     const before=await snap();
     const bytes=await p.screenshot({path:path.join(out,l.alias+'-'+name+'.png')});
     const after=await snap();const image=PNG.sync.read(bytes);
     return {image,meta:{before,after,png_sha256:sha(bytes),rgb_sha256:opaqueRgbSha(image)}};
    }
    const idle=await capture('idle');const idleRepeat=await capture('idle-repeat');
    view.idle={first:idle.meta,second:idleRepeat.meta,drift:delta(idle.image,idleRepeat.image,l)};
    const threshold=Math.max(200,view.idle.drift*4+100);
    async function act(label,name,expectedAction,playing,wake,minRaster){
     const prior=await snap(),coords=prior.buttons[label];
     const result={label,prior,expectedAction,playing,wake,frames:[]};view.actions.push(result);
     if(!Array.isArray(coords)||coords.length!==2||!coords.every(x=>Number.isFinite(x)&&x>0&&x<1)){
       result.error='native control not visibly available';return false;
     }
     const rect=await p.locator('canvas').first().boundingBox();
     assert.ok(rect&&rect.width===l.width&&rect.height===l.height);
     const pos={x:rect.x+rect.width*coords[0],y:rect.y+rect.height*coords[1]};
     result.point=pos;
     const n=await p.evaluate(()=>window.__m08MotionInputs.length);
     if(l.touch)await p.touchscreen.tap(pos.x,pos.y);else await p.mouse.click(pos.x,pos.y);
     result.input=await p.evaluate(n=>window.__m08MotionInputs.slice(n),n);
     const inputType=l.touch?'touchstart':'mousedown';
     result.trusted=result.input.some(e=>e.trusted&&e.type===inputType&&e.target==='CANVAS');
     try{await p.waitForFunction(({serial,label})=>{const q=window.__tarvokaM08Motion;return q?.serial===serial+1&&q.last===label},{serial:prior.serial,label},{timeout:10000});result.ack=true}
     catch(err){result.ack=false;result.ackError=String(err)}
     for(let i=0;i<3;i++){
      await p.waitForTimeout(300);
      const frame=await capture(name+'-'+i);
      result.frames.push({...frame.meta,changed_pixels:delta(idle.image,frame.image,l)});
     }
     const same=q=>q.actor===initial.actor&&q.viewport===initial.viewport&&q.stage===0;
     const correct=q=>same(q)&&q.action===expectedAction&&q.playing===playing&&q.wake===wake&&q.panel_processing===true;
     result.state=result.frames.every(f=>correct(f.before)&&correct(f.after));
     result.phaseChange=playing&&new Set(result.frames.map(f=>f.before.phase)).size>1;
     result.raster=minRaster===0?result.frames.every(f=>f.changed_pixels<=Math.max(30,view.idle.drift+20)):result.frames.filter(f=>f.changed_pixels>=minRaster).length>=2;
     result.pass=result.trusted&&result.ack&&result.state&&(!playing||result.phaseChange)&&result.raster;
     result.classification=!result.trusted?'input not observed':!result.ack?'native button signal missing':!result.state?'native state wrong':playing&&!result.phaseChange?'animation phase frozen':!result.raster?'state acknowledged but raster mismatch':'pass';
     save();return result.pass;
    }
    const move=await act('Navegar','move','move',true,true,threshold);
    const stop=await act('Detener','stop','idle',false,false,0);
    // Scanner is diagnostic and may require scrolling in landscape mobile.
    if((await snap()).buttons.Explorar){
      const scan=await act('Explorar','scan','scan',true,false,Math.max(20,view.idle.drift*4+10));
      const scanStop=await act('Detener','scan-stop','idle',false,false,0);
      view.scanPassed=scan&&scanStop;
    }else view.scanPassed=null;
    view.passed=move&&stop&&(view.scanPassed!==false)&&view.errors.length===0;
   }catch(err){view.failure=String(err);view.passed=false}
   finally{save();await p.close()}
  }
 }finally{await browser.close();save()}
 console.log('M08 observer result:',JSON.stringify(report.views.map(v=>({layout:v.layout,passed:v.passed,actions:v.actions.map(a=>({label:a.label,classification:a.classification,ack:a.ack,state:a.state,raster:a.raster,changed:a.frames.map(f=>f.changed_pixels)})),failure:v.failure,errors:v.errors}))));
 assert.ok(report.views.length===2&&report.views.every(v=>v.passed),'instrumented native motion evidence incomplete');
 console.log('PASS M08 OBSERVED NATIVE MOTION: actual signals, rendered frame receipts, RGB viewport movement and stop');
}
main().catch(e=>{console.error(e);process.exitCode=1});
