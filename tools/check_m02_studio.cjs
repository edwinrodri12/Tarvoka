// Real shared Godot WebGL viewer, never a browser-side model or action API.
const assert=require('node:assert/strict');
const AudioProbe=require('./studio_sfx_web_probe.cjs');
const WorkletProbe=require('./studio_sfx_web_worklet.cjs');
const fs=require('node:fs');
const path=require('node:path');
const {createHash}=require('node:crypto');
// Browser dependencies are lazy-loaded so the pure raster self-test runs on plain Node.
let chromium,PNG,observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package;
const base=process.env.M02_STUDIO_BASE||'http://127.0.0.1:8142/';
const out=process.env.M02_EVIDENCE_DIR||'build/qa/m02-browser';
const audioOnly=process.argv.includes('--audio-only');
const hash=b=>createHash('sha256').update(b).digest('hex');
const valid=r=>Array.isArray(r)&&r.length===4&&r.every(Number.isFinite)&&r[2]>r[0]&&r[3]>r[1];
const center=(r,b)=>({x:b.x+(r[0]+r[2])*b.width/2,y:b.y+(r[1]+r[3])*b.height/2});
const inside=r=>valid(r)&&r.every(v=>v>=-0.001&&v<=1.001);
const clipped=r=>valid(r)?[Math.max(0,r[0]),Math.max(0,r[1]),Math.min(1,r[2]),Math.min(1,r[3])]:[];
async function state(page){return page.evaluate(()=>window.__tarvokaM02Entry);}
// Record the native publisher's existing snapshots synchronously, including
// transient poses emitted before Playwright receives the gesture acknowledgement.
// No game action, additional pose, audio operation or altered timing.
function observeNativeHistory(){
  let value,overflow=false;const rows=[];
  Object.defineProperty(window,'__tarvokaM02Entry',{
    configurable:true,enumerable:true,get:()=>value,
    set:s=>{
      value=s;
      if(!s||!Number.isSafeInteger(s.last?.serial))return;
      if(rows.length>=4096){overflow=true;return;}
      rows.push({ms:Date.now(),serial:s.last.serial,action:s.last.action,
        actor:s.actor,stage:s.stage,lod:s.lod,playing:s.playing,
        wake:s.wake,attack:s.attack,impact:s.impact,foam:s.foam});
    }
  });
  window.__tarvokaM02History=()=>({rows:rows.slice(),overflow});
}
function phaseMatches(row,action){
  return row.playing===true&&(action==='move'?row.wake===true:
    action==='attack'?row.attack===true:action==='impact'?row.foam===true&&row.impact===true:false);
}
function nativeActionHistory(history,tap,completed,action,actor){
  assert(history&&!history.overflow&&Array.isArray(history.rows),'native history unavailable or overflow');
  const rows=history.rows.filter(r=>r.serial===tap.after.serial&&r.action===tap.key&&r.ms>=tap.dispatch_ms&&r.ms<=completed);
  assert(rows.length>0&&rows.every((r,i)=>Number.isSafeInteger(r.ms)&&(!i||r.ms>=rows[i-1].ms)&&r.actor===actor&&r.stage===tap.stage&&r.lod===tap.lod&&['playing','wake','attack','impact','foam'].every(k=>typeof r[k]==='boolean')),'invalid native action history');
  const first=rows.findIndex(r=>phaseMatches(r,action));
  assert(first>=0,'native transient phase never published for '+action);
  assert(rows.slice(first+1).some(r=>r.playing===false),'native action did not complete after observed phase');
  return rows;
}
async function wait(page,predicate){try{await page.waitForFunction(predicate,null,{timeout:15000});return state(page);}catch(error){await saveFailure(page,'wait',String(predicate));throw error;}}
// The fixed HTML version badge and catalog links can cover a visible
// Godot control. Do not hide the overlay or synthesize a native action:
// only send a real click/touch to a point whose DOM hit is the canvas.
function candidatePoints(r,b){
  const p=[];
  for(const v of [0.5,0.25,0.75,0.12,0.88]){
    for(const u of [0.5,0.25,0.75]){
      p.push({x:b.x+(r[0]+(r[2]-r[0])*u)*b.width,y:b.y+(r[1]+(r[3]-r[1])*v)*b.height});
    }
  }
  return p;
}
function scrollDirection(full,visible,scroll,blocked){
  const mid=(scroll[1]+scroll[3])/2;
  // For an obstructed but geometrically visible button, move it towards
  // the center of the actual scrolling panel, not further into the badge.
  const r=blocked&&valid(visible)?visible:full;
  return (r[1]+r[3])/2>=mid?1:-1;
}
// The native scrollbar is eight pixels wide in the archived compact
// viewer. Observe its actual rendered neutral thumb, not an invented
// scroll offset or JavaScript scroll/action API. Drag the visible thumb
// instead of starting a swipe on an interactive tab/dropdown.
function renderedThumb(png,b,scroll){
  assert(inside(scroll)&&b&&png&&png.data.length===png.width*png.height*4,'invalid scrollbar raster');
  const x=Math.floor(b.x+b.width*scroll[2])-4;
  const top=Math.max(0,Math.ceil(b.y+b.height*scroll[1])),bottom=Math.min(png.height,Math.floor(b.y+b.height*scroll[3]));
  assert(x-1>=0&&x+1<png.width&&bottom-top>=40,'invalid scrollbar bounds');
  const runs=[];let run=null;
  for(let y=top;y<bottom;y++){
    const bright=[x-1,x,x+1].every(xx=>{
      const i=(y*png.width+xx)*4,v=[png.data[i],png.data[i+1],png.data[i+2]];
      return Math.min(...v)>=75&&Math.max(...v)-Math.min(...v)<=18;
    });
    if(bright){if(!run)run=[y,y+1];else run[1]=y+1;}
    else if(run){runs.push(run);run=null;}
  }
  if(run)runs.push(run);
  runs.sort((a,b)=>(b[1]-b[0])-(a[1]-a[0]));
  assert(runs.length&&runs[0][1]-runs[0][0]>=20&&runs[0][1]-runs[0][0]<=bottom-top-10,'visible scrollbar thumb missing or non-scrollable');
  assert(runs.length===1||runs[1][1]-runs[1][0]<20,'ambiguous scrollbar thumb');
  return {x,top,bottom,lo:runs[0][0],hi:runs[0][1]};
}
function thumbDrag(thumb,dir){
  assert([-1,1].includes(dir));
  const start=(thumb.lo+thumb.hi-1)/2;
  const room=dir>0?thumb.bottom-thumb.hi-2:thumb.lo-thumb.top-2;
  const distance=Math.min((thumb.bottom-thumb.top)*.18,room);
  assert(distance>=8,'scrollbar thumb has insufficient travel in requested direction');
  return {x:thumb.x,start,end:start+dir*distance};
}
async function hitTest(page,points){
  return page.evaluate(points=>points.map(p=>{
    const el=document.elementFromPoint(p.x,p.y);
    return {x:p.x,y:p.y,canvas:el===document.querySelector('#canvas'),
      hit:el?el.tagName+'#'+el.id:null};
  }),points);
}
let activeAlias='unknown';
const tapTrace=[];
async function saveFailure(page,kind,detail){
  const prefix=path.join(out,activeAlias+'-'+kind+'-failure');
  try{
    fs.writeFileSync(prefix+'.json',JSON.stringify({detail,state:await state(page),tapTrace},null,2));
    await page.screenshot({path:prefix+'.png'});
  }catch(error){console.error('Could not preserve failure evidence: '+error);}
}
function sameRect(a,b){return valid(a)&&valid(b)&&a.every((v,i)=>Math.abs(v-b[i])<0.001);}
function tappable(r,b){
  if(!r||!inside(r.visible)||!valid(r.full)||!b)return false;
  const mid=center(r.full,b),v=r.visible;
  return (v[3]-v[1])*b.height>=20&&(v[2]-v[0])*b.width>=20&&
    mid.x>=b.x+v[0]*b.width+6&&mid.x<=b.x+v[2]*b.width-6&&
    mid.y>=b.y+v[1]*b.height+6&&mid.y<=b.y+v[3]*b.height-6;
}
function classifyClick(before,after,key){
  assert(Number.isSafeInteger(before)&&after&&Number.isSafeInteger(after.serial),'invalid native action receipt');
  if(after.serial===before)return 'missed';
  assert.equal(after.serial,before+1,'unexpected number of native actions');
  assert.equal(after.action,key,'wrong native action');
  return 'confirmed';
}
async function tapNative(page,cdp,key,touch,beforeDispatch=()=>{}){
  for(let i=0;i<35;i++){
    const s=await state(page),r=s?.buttons?.[key],b=await page.locator('#canvas').boundingBox();
    assert(r&&valid(r.full)&&b&&Number.isSafeInteger(s.last?.serial),'missing real control '+key);
    let blocked=false;
    if(tappable(r,b)){
      await page.waitForTimeout(220);
      const stable=await state(page),r2=stable?.buttons?.[key],b2=await page.locator('#canvas').boundingBox();
      if(!r2||!tappable(r2,b2)||!sameRect(r.full,r2.full)||!sameRect(r.visible,r2.visible)||stable.last.serial!==s.last.serial)continue;
      const hits=await hitTest(page,[center(r2.full,b2),...candidatePoints(r2.visible,b2)]);
      const p=hits.find(h=>h.canvas);
      const row={alias:activeAlias,key,touch,attempt:i,visible:r2.visible,full:r2.full,hits,selected:p??null};
      tapTrace.push(row);
      if(p){
        const before=stable.last.serial;
        row.dispatch_ms=Date.now();
        beforeDispatch(row.dispatch_ms);
        if(touch) await page.touchscreen.tap(p.x,p.y); else await page.mouse.click(p.x,p.y);
        try{await page.waitForFunction(n=>window.__tarvokaM02Entry?.last?.serial>n,before,{timeout:1800});}
        catch(e){if(e.name!=='TimeoutError')throw e;}
        const after=await state(page);
        const result=classifyClick(before,after?.last,key);
        Object.assign(row,{result,before,after:after.last,stage:after.stage,lod:after.lod,ack_ms:Date.now()});
        if(result==='confirmed')return row;
        continue;
      }
      blocked=true;
    }
    const scroll=clipped(s.scroll);
    assert(inside(scroll),'missing native scroll area');
    const dir=scrollDirection(r.full,r.visible,scroll,blocked);
    const p=center(scroll,b);
    if(touch){
      const bytes=await page.screenshot();
      const thumb=renderedThumb(PNG.sync.read(bytes),b,scroll),drag=thumbDrag(thumb,dir);
      const hits=await hitTest(page,[{x:drag.x,y:drag.start},{x:drag.x,y:drag.end}]);
      assert(hits.every(h=>h.canvas),'native scrollbar drag obstructed by HTML overlay');
      const filename=activeAlias+'-scroll-'+tapTrace.length+'.png';
      fs.writeFileSync(path.join(out,filename),bytes);
      const row={alias:activeAlias,key,touch:true,attempt:i,result:'scroll-pending',dir,thumb,drag,hits,scroll,canvas:b,filename,frame:hash(bytes),before:r.full,before_serial:s.last.serial};
      tapTrace.push(row);
      const event=(type,y)=>cdp.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x:drag.x,y,radiusX:3,radiusY:3,force:1,id:0}]});
      await event('touchStart',drag.start);
      try{
        for(let j=1;j<=16;j++){
          await event('touchMove',drag.start+(drag.end-drag.start)*j/16);
          await page.waitForTimeout(20);
        }
      }finally{await event('touchEnd',drag.end);}
      await page.waitForFunction(({key,y,dir})=>{
        const q=window.__tarvokaM02Entry?.buttons?.[key]?.full;
        return q&&dir*(y-q[1])>.002;
      },{key,y:r.full[1],dir},{timeout:5000});
      const after=await state(page);
      assert.equal(after.last.serial,s.last.serial,'scroll accidentally activated a native action');
      assert(dir*(r.full[1]-after.buttons[key].full[1])>.002,'native scrollbar did not move target control');
      Object.assign(row,{result:'scroll',after:after.buttons[key].full,after_serial:after.last.serial});
    }else{
      const hit=await hitTest(page,[p]);
      assert(hit[0].canvas,'native scroll center obstructed by '+hit[0].hit);
      await page.mouse.move(p.x,p.y);await page.mouse.wheel(0,dir*90);
    }
    await page.waitForTimeout(touch?650:400);
  }
  await saveFailure(page,'tap',key);
  throw Error('native control never acknowledged: '+key);
}
function rasterChange(a,b){
  assert(a&&b&&a.width===b.width&&a.height===b.height,'native viewport dimensions changed between captures');
  assert(Number.isSafeInteger(a.width)&&Number.isSafeInteger(a.height)&&a.width>0&&a.height>0,'invalid viewport dimensions');
  assert(Array.isArray(a.crop)&&Array.isArray(b.crop)&&a.crop.length===4&&b.crop.length===4&&a.crop.every(Number.isSafeInteger)&&b.crop.every(Number.isSafeInteger),'invalid viewport crop');
  assert(a.crop[0]>=0&&a.crop[1]>=0&&a.crop[2]-a.crop[0]===a.width&&a.crop[3]-a.crop[1]===a.height,'invalid crop size');
  assert.deepEqual(a.crop,b.crop,'native viewport moved between captures; raster comparison invalid');
  assert.equal(a.bytes.length,a.width*a.height*4);
  assert.equal(b.bytes.length,b.width*b.height*4);
  let changed=0,warmChanged=0;
  for(let i=0;i<a.bytes.length;i+=4){
    const r=b.bytes[i],g=b.bytes[i+1],blue=b.bytes[i+2];
    if(Math.max(Math.abs(a.bytes[i]-r),Math.abs(a.bytes[i+1]-g),Math.abs(a.bytes[i+2]-blue))>=12){
      changed++;
      if(r>130&&r>g+20&&g>blue+10)warmChanged++;
    }
  }
  return {changed_pixels:changed,warm_changed_pixels:warmChanged};
}
const rasterEvidence=new Map();
function decodeFrame(bytes,s,b){
  assert(valid(s.holder)&&b);
  const png=PNG.sync.read(bytes),x0=Math.max(0,Math.ceil(b.x+b.width*s.holder[0])),x1=Math.min(png.width,Math.floor(b.x+b.width*s.holder[2])),y0=Math.max(0,Math.ceil(b.y+b.height*s.holder[1])),y1=Math.min(png.height,Math.floor(b.y+b.height*s.holder[3]));
  assert(x1-x0>=80&&y1-y0>=80);
  const pixels=[],colors=new Set();let warm=0;
  for(let y=y0;y<y1;y++){
    pixels.push(png.data.subarray((y*png.width+x0)*4,(y*png.width+x1)*4));
    for(let x=x0;x<x1;x++){
      const i=(y*png.width+x)*4,[r,g,b]=png.data.subarray(i,i+3);
      if(r>130&&r>g+20&&g>b+10)warm++;
      if(y%4===0&&x%4===0)colors.add(png.data.readUInt32BE(i));
    }
  }
  assert(colors.size>=12,'native viewport is blank or flat');
  const crop=Buffer.concat(pixels);
  return {raster:{width:x1-x0,height:y1-y0,crop:[x0,y0,x1,y1],bytes:crop},receipt:{frame:hash(bytes),viewport:hash(crop),colors:colors.size,warm,crop:[x0,y0,x1,y1]}};
}
async function capture(page,name){
  const s=await state(page),b=await page.locator('#canvas').boundingBox(),bytes=await page.screenshot({path:path.join(out,name+'.png')});
  const frame=decodeFrame(bytes,s,b);rasterEvidence.set(name,frame.raster);return frame.receipt;
}
function selectActionFrame(candidates,baseline,dispatch,completed){
  assert(Number.isFinite(dispatch)&&Number.isFinite(completed)&&completed>=dispatch,'invalid gesture interval');
  const eligible=candidates.filter(f=>Number.isFinite(f.ms)&&f.ms>=dispatch&&f.ms<=completed);
  assert(eligible.length>0,'no compositor frames inside confirmed native action');
  let best=null;
  for(const f of eligible){const proof=rasterChange(baseline,f.raster);if(!best||proof.changed_pixels>best.proof.changed_pixels)best={...f,proof};}
  assert(best.proof.changed_pixels>=35,'no real rendered action frame reached 35 changed pixels');
  return {...best,candidate_count:eligible.length};
}
// Observe browser compositor frames before a real gesture; never pause or
// change game animation speed. The native acknowledgement binds the time
// window and only a frame actually emitted inside that window can qualify.
async function captureAction(page,cdp,alias,action,key,touch){
  const baseline=rasterEvidence.get(alias+'-idle');assert(baseline,'missing idle raster');
  const s=await state(page),b=await page.locator('#canvas').boundingBox();
  const candidates=[];const faults=[];let overflow=false,dispatch=null;
  const receive=event=>{
    cdp.send('Page.screencastFrameAck',{sessionId:event.sessionId}).catch(e=>faults.push(String(e)));
    const ms=event.metadata?.timestamp*1000;
    // Scrolling and retries may emit frames before the actual gesture. Never
    // spend the action budget on those frames or accept a stale compositor frame.
    if(dispatch===null||!Number.isFinite(ms)||ms<dispatch)return;
    if(candidates.length>=120){overflow=true;return;}
    candidates.push({ms,bytes:Buffer.from(event.data,'base64')});
  };
  cdp.on('Page.screencastFrame',receive);
  let tap,completed;
  try{
    await cdp.send('Page.startScreencast',{format:'png',everyNthFrame:1});
    tap=await tapNative(page,cdp,key,touch,ms=>{
      dispatch=ms;candidates.length=0;overflow=false;
    });
    // The pulse may already have ended before tapNative returns. Wait
    // for the exact acknowledged serial to finish, not a future live pulse.
    await page.waitForFunction(({serial,key})=>{
      const s=window.__tarvokaM02Entry;
      return s?.last?.serial===serial&&s.last.action===key&&s.playing===false;
    },{serial:tap.after.serial,key},{timeout:15000});
    completed=Date.now();
  }finally{
    await cdp.send('Page.stopScreencast');cdp.off('Page.screencastFrame',receive);
  }
  assert.deepEqual(faults,[],'compositor frame capture failed');assert.equal(overflow,false,'compositor capture budget exceeded');
  const eligible=candidates.filter(f=>Number.isFinite(f.ms)&&f.ms>=tap.dispatch_ms&&f.ms<=completed);
  const decoded=eligible.map(f=>({...f,...decodeFrame(f.bytes,s,b)}));
  const name=alias+'-'+action;
  fs.writeFileSync(path.join(out,name+'-compositor.json'),JSON.stringify({dispatch_ms:tap.dispatch_ms,ack_ms:tap.ack_ms,completed_ms:completed,serial:tap.after.serial,frames:decoded.map(f=>({ms:f.ms,frame:f.receipt.frame,...rasterChange(baseline,f.raster)}))},null,2));
  const history=await page.evaluate(()=>window.__tarvokaM02History?.());
  const historyPath=path.join(out,name+'-native-history.json');
  fs.writeFileSync(historyPath,JSON.stringify({dispatch_ms:tap.dispatch_ms,completed_ms:completed,serial:tap.after.serial,history},null,2));
  const nativeRows=nativeActionHistory(history,tap,completed,action,s.actor);
  const selected=selectActionFrame(decoded,baseline,tap.dispatch_ms,completed);
  fs.writeFileSync(path.join(out,name+'.png'),selected.bytes);rasterEvidence.set(name,selected.raster);
  return {...selected.receipt,native_history_sha256:hash(fs.readFileSync(historyPath)),native_phase_samples:nativeRows.filter(r=>phaseMatches(r,action)).length,compositor:{ms:selected.ms,dispatch_ms:tap.dispatch_ms,ack_ms:tap.ack_ms,completed_ms:completed,serial:tap.after.serial,candidate_count:selected.candidate_count}};
}
function rasterSelfTest(){
  const frame=(width=10,height=10,x=0,y=0)=>({width,height,crop:[x,y,x+width,y+height],bytes:Buffer.alloc(width*height*4)});
  const a=frame(),b=frame();
  let passed=0;
  const check=(label,fn)=>{fn();passed++;console.log('PASS '+label);};
  const tap={dispatch_ms:100,ack_ms:500,after:{serial:3},key:'m02_impact',stage:0,lod:13};
  const phase={ms:130,serial:3,action:'m02_impact',actor:'boat',stage:0,lod:13,playing:true,wake:false,attack:false,impact:true,foam:true};
  const rest={...phase,ms:200,playing:false,impact:false,foam:false};
  const history={overflow:false,rows:[phase,rest]};
  check('retained native impact before delayed gesture acknowledgement',()=>assert.equal(nativeActionHistory(history,tap,600,'impact','boat').length,2));
  check('native phase cannot be borrowed from earlier serial',()=>assert.throws(()=>nativeActionHistory({...history,rows:[{...phase,serial:2},rest]},tap,600,'impact','boat'),/never published/));
  check('native phase requires both impact and foam',()=>assert.throws(()=>nativeActionHistory({...history,rows:[{...phase,foam:false},rest]},tap,600,'impact','boat'),/never published/));
  check('native phase must be followed by actual completion',()=>assert.throws(()=>nativeActionHistory({...history,rows:[phase]},tap,600,'impact','boat'),/did not complete/));
  check('native phase from wrong actor rejected',()=>assert.throws(()=>nativeActionHistory({...history,rows:[{...phase,actor:'other'},rest]},tap,600,'impact','boat'),/invalid native/));
  check('overflowed native history rejected',()=>assert.throws(()=>nativeActionHistory({...history,overflow:true},tap,600,'impact','boat'),/overflow/));
  const screen={width:100,height:100,data:Buffer.alloc(40000)};
  for(let y=0;y<100;y++)for(let x=0;x<100;x++){
    const i=(y*100+x)*4,v=x>=92&&y>=8&&y<42?116:23;
    screen.data[i]=v;screen.data[i+1]=v;screen.data[i+2]=v;screen.data[i+3]=255;
  }
  const canvas={x:0,y:0,width:100,height:100},scroll=[.6,0,1,1];
  check('real neutral scrollbar thumb bounds',()=>assert.deepEqual(renderedThumb(screen,canvas,scroll),{x:96,top:0,bottom:100,lo:8,hi:42}));
  check('thumb drag travels downward without leaving track',()=>assert.deepEqual(thumbDrag(renderedThumb(screen,canvas,scroll),1),{x:96,start:24.5,end:42.5}));
  check('thumb drag rejects insufficient travel',()=>assert.throws(()=>thumbDrag(renderedThumb(screen,canvas,scroll),-1),/insufficient travel/));
  check('missing thumb cannot invent scroll coordinate',()=>assert.throws(()=>renderedThumb({...screen,data:Buffer.alloc(40000)},canvas,scroll),/missing/));
  check('identical RGB',()=>assert.deepEqual(rasterChange(a,b),{changed_pixels:0,warm_changed_pixels:0}));
  b.bytes[0]=11;
  check('delta 11 ignored',()=>assert.equal(rasterChange(a,b).changed_pixels,0));
  b.bytes[0]=12;
  check('delta 12 counted',()=>assert.equal(rasterChange(a,b).changed_pixels,1));
  for(let i=0;i<35;i++){b.bytes[i*4]=200;b.bytes[i*4+1]=100;b.bytes[i*4+2]=60;}
  check('35 real warm pixels',()=>assert.deepEqual(rasterChange(a,b),{changed_pixels:35,warm_changed_pixels:35}));
  b.bytes[35*4+3]=255;
  check('alpha-only difference ignored',()=>assert.equal(rasterChange(a,b).changed_pixels,35));
  check('dimension mismatch',()=>assert.throws(()=>rasterChange(a,frame(20,5)),/dimensions changed/));
  check('shifted crop',()=>assert.throws(()=>rasterChange(a,frame(10,10,1,0)),/viewport moved/));
  check('missing crop',()=>assert.throws(()=>rasterChange(a,{...b,crop:null}),/invalid viewport crop/));
  check('fractional crop',()=>assert.throws(()=>rasterChange(a,{...b,crop:[0.5,0,10.5,10]}),/invalid viewport crop/));
  check('wrong crop size',()=>assert.throws(()=>rasterChange({...a,crop:[0,0,9,10]},b),/invalid crop size/));
  check('truncated RGBA',()=>assert.throws(()=>rasterChange(a,{...b,bytes:Buffer.alloc(399)})));
  check('empty viewport',()=>assert.throws(()=>rasterChange(frame(0,10),frame(0,10)),/invalid viewport dimensions/));
  check('click candidates stay within actual visible bounds',()=>{
    const r=[.8,.91,.99,1],b={x:0,y:0,width:1280,height:720};
    const pts=candidatePoints(r,b);
    assert.equal(pts.length,15);
    assert(pts.every(p=>p.x>1024&&p.x<1267.2&&p.y>655.2&&p.y<720));
    assert(pts.some(p=>p.y<678),'unobstructed region above footer is considered');
  });
  check('blocked footer control scrolls upward into panel',()=>assert.equal(scrollDirection([.8,.91,.99,1],[.8,.91,.99,1],[.75,0,1,1],true),1));
  check('blocked upper control scrolls down into panel',()=>assert.equal(scrollDirection([.8,0,.99,.12],[.8,0,.99,.12],[.75,0,1,1],true),-1));
  check('full native button center',()=>assert(tappable({full:[.1,.2,.3,.3],visible:[.1,.2,.3,.3]},{x:0,y:0,width:1000,height:600})));
  check('clipped sliver rejected',()=>assert(!tappable({full:[.1,.2,.3,.3],visible:[.1,.28,.3,.3]},{x:0,y:0,width:1000,height:600})));
  check('moving rect rejected',()=>assert(!sameRect([.1,.2,.3,.3],[.1,.21,.3,.31])));
  check('missed click retriable',()=>assert.equal(classifyClick(3,{serial:3,action:'old'},'damage_2'),'missed'));
  check('actual native receipt',()=>assert.equal(classifyClick(3,{serial:4,action:'damage_2'},'damage_2'),'confirmed'));
  check('wrong action rejected',()=>assert.throws(()=>classifyClick(3,{serial:4,action:'damage_1'},'damage_2'),/wrong native action/));
  check('duplicate action rejected',()=>assert.throws(()=>classifyClick(3,{serial:5,action:'damage_2'},'damage_2'),/unexpected number/));
  check('compositor selects actual changed frame within native action',()=>{
    const base=frame(),changed=frame();for(let i=0;i<35;i++)changed.bytes[i*4]=200;
    assert.equal(selectActionFrame([{ms:99,raster:changed},{ms:110,raster:base},{ms:120,raster:changed}],base,100,130).ms,120);
  });
  check('compositor rejects changed frames outside native gesture',()=>{
    const base=frame(),changed=frame();changed.bytes.fill(255);
    assert.throws(()=>selectActionFrame([{ms:99,raster:changed},{ms:110,raster:base},{ms:131,raster:changed}],base,100,130),/35 changed/);
  });
  check('compositor rejects empty native action capture',()=>assert.throws(()=>selectActionFrame([],frame(),100,130),/no compositor frames/));
  console.log('PASS M02 raster and control self-test: '+passed+' cases');
}
if(process.argv.includes('--self-test')) rasterSelfTest();
else (async()=>{
  ({chromium}=require(process.cwd()+'/node_modules/playwright-core'));
  ({PNG}=require(process.cwd()+'/node_modules/pngjs'));
  ({observeA08Canvas,awaitA08Render,watchA08Packages,requireA08Package}=require('./check_a08_shared_webgl.cjs'));
  fs.mkdirSync(out,{recursive:true});
  const manifestUrl=new URL('studio-version.json',base);
  manifestUrl.searchParams.set('rev',process.env.EXPECTED_SOURCE||'');
  const response=await fetch(manifestUrl,{headers:{'Cache-Control':'no-cache'}});
  assert(response.ok,'manifest HTTP '+response.status);
  const manifest=await response.json();
  if(process.env.M02_MANIFEST){
    const expected=JSON.parse(fs.readFileSync(process.env.M02_MANIFEST,'utf8'));
    for(const key of ['source_commit','bundle_sha256','m02_revision','m02_source_sha256'])
      assert.equal(manifest[key],expected[key],'served manifest '+key);
  }
  assert.match(manifest.m02_revision,/^\d+\.\d+\.\d+$/);
  assert.equal(manifest.m02_entry,'?unidad=m02','public catalog entry must point into the same viewer');
  assert.match(manifest.m02_source_sha256,/^[a-f0-9]{64}$/);
  assert.equal(manifest.source_commit,process.env.EXPECTED_SOURCE);
  assert.equal(manifest.bundle_sha256,process.env.EXPECTED_BUNDLE);
  assert.equal(manifest.m02_revision,process.env.EXPECTED_M02_REVISION);
  assert.equal(manifest.m02_source_sha256,process.env.EXPECTED_M02_SOURCE);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height,touch] of [['m02',1280,720,false],['lancha_misilera',844,390,true]]){
      activeAlias=alias;
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1,hasTouch:touch});
      const errors=[];
      try{
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.addInitScript(observeA08Canvas);
      await page.addInitScript(observeNativeHistory);
      await page.addInitScript(WorkletProbe.installStudioWorkletProbe,WorkletProbe.meterSource());
      const cdp=await page.context().newCDPSession(page);
      const transfers=await watchA08Packages(cdp,manifest.source_commit,manifest.bundle_sha256,base);
      const url=new URL(base);url.searchParams.set('unidad',alias);
      assert((await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000}))?.ok());
      const link=page.locator('#tarvoka-engineer-build a[href="?unidad=m02"]');
      assert.equal(await link.count(),1,'M02 must have one entry in the shared homepage links');
      const target=await link.evaluate(el=>el.href);
      assert.equal(target,new URL(manifest.m02_entry,base).href,'M02 link cannot route to a standalone viewer');
      await page.waitForFunction(()=>window.__tarvokaM02Entry?.native_viewport===true,null,{timeout:180000});
      const render=await awaitA08Render(page);
      const entry=await state(page);
      assert.equal(entry.role,'missile_boat');assert.equal(entry.revision,manifest.m02_revision);
      assert.equal(entry.lod,13);assert.equal(entry.stage,0);assert.equal(entry.same_selector,true);
      const transfer=await requireA08Package(transfers,0);
      const frames={idle:await capture(page,alias+'-idle')};
      const audio={},audio_hashes={};
      async function audioBegin(){await page.evaluate(()=>window.__tarvokaAudioProbe.begin());}
      async function audioEnd(label,audible,requireActive=label==='move-completed'){
        const deadline=Date.now()+12000;
        let report;
        do{
          report=await page.evaluate(()=>window.__tarvokaAudioProbe.report());
          if(report.errors.length||report.overflow||report.samples.length>=8&&report.samples.at(-1).ms-report.samples[0].ms>=100)break;
          if(Date.now()>=deadline)break;
          await page.waitForTimeout(250);
        }while(true);
        const raw=JSON.stringify(report,null,2);
        fs.writeFileSync(path.join(out,alias+'-audio-'+label+'.json'),raw);
        audio_hashes[label]=hash(raw);
        if(label!=='idle')assert.equal(report.mode,'worklet','game action requires actual audio-thread observation');
        audio[label]=audible?AudioProbe.requireSignal(report):AudioProbe.requireQuiet(report,{requireActive});
      }
      await audioBegin();await page.waitForTimeout(450);await audioEnd('idle',false);
      // Keep both independent diagnostics even if one fails. A failed action
      // still fails the gate; partial audio evidence cannot certify the action.
      async function measureAction(label,key){
        await audioBegin();
        const failures=[];
        try{frames[label]=await captureAction(page,cdp,alias,label,key,touch);}
        catch(error){failures.push('visual: '+String(error));}
        try{await page.waitForTimeout(250);await audioEnd(label,true);}
        catch(error){failures.push('audio: '+String(error));}
        if(failures.length){
          fs.writeFileSync(path.join(out,alias+'-'+label+'-gate-failure.json'),JSON.stringify({label,key,failures,tapTrace},null,2));
          throw Error(label+' evidence gate failed: '+failures.join(' | '));
        }
      }
      await measureAction('move','m02_move');
      await page.waitForTimeout(400);await audioBegin();await page.waitForTimeout(450);await audioEnd('move-completed',false);
      await measureAction('attack','m02_attack');
      await measureAction('impact','m02_impact');
      if(audioOnly){
        // Certify the same native rendered actions and exact bundle before
        // unrelated long-running art checks. Never substitute this receipt
        // for the full damage/LOD/wreck contract.
        const pixelProof={};
        for(const action of ['move','attack','impact']){
          const proof=rasterChange(rasterEvidence.get(alias+'-idle'),rasterEvidence.get(alias+'-'+action));
          assert(proof.changed_pixels>=35,action+' lacks actual rendered viewport change');
          pixelProof[action]=proof;
        }
        assert.deepEqual(errors,[]);
        reports.push({alias,width,height,touch,entry,render,transfer,frames,pixelProof,audio,audio_hashes,catalog_link:target});
        rasterEvidence.clear();
        await cdp.detach();await page.close();
        continue;
      }
      await tapNative(page,cdp,'m02_lod6',touch);
      const low=await wait(page,()=>window.__tarvokaM02Entry?.lod===6);
      assert.notEqual(low.actor,entry.actor);
      await tapNative(page,cdp,'m02_lod13',touch);
      const high=await wait(page,()=>window.__tarvokaM02Entry?.lod===13);
      assert.notEqual(high.actor,low.actor);
      await tapNative(page,cdp,'damage_2',touch);
      const damage2=await wait(page,()=>window.__tarvokaM02Entry?.stage===2&&!window.__tarvokaM02Entry?.playing);
      assert.equal(damage2.lod,13);assert.equal(damage2.sink_phase,0);
      frames.damage2=await capture(page,alias+'-damage2');
      await tapNative(page,cdp,'damage_3',touch);
      const damage3=await wait(page,()=>window.__tarvokaM02Entry?.stage===3&&!window.__tarvokaM02Entry?.playing);
      assert.equal(damage3.lod,13);assert.equal(damage3.sink_phase,0);
      frames.damage3=await capture(page,alias+'-damage3');
      assert.notEqual(frames.damage2.viewport,frames.damage3.viewport,'D3 must alter real viewport pixels');
      assert(frames.damage3.warm>frames.damage2.warm,'D3 must expose warm fire pixels');
      await audioBegin();
      await tapNative(page,cdp,'damage_4',touch);
      const sink=await wait(page,()=>window.__tarvokaM02Entry?.stage===4&&window.__tarvokaM02Entry?.sink_y< -1.0);
      frames.sink=await capture(page,alias+'-sink');
      const settled=await wait(page,()=>window.__tarvokaM02Entry?.stage===4&&window.__tarvokaM02Entry?.sink_phase===1&&!window.__tarvokaM02Entry?.playing);
      assert(settled.sink_y< -2.0,'complete native sink');
      await page.waitForTimeout(250);await audioEnd('sink',true);
      await tapNative(page,cdp,'stop',touch);
      await page.waitForTimeout(250);
      const stopped=await state(page);
      assert.equal(stopped.sink_phase,1);assert.equal(stopped.sink_y,settled.sink_y);
      assert.equal(stopped.foam,false);
      await audioBegin();
      await tapNative(page,cdp,'m02_attack',touch);
      await page.waitForTimeout(450);await audioEnd('wreck-blocked-attack',false,true);
      const blocked=await state(page);
      assert.equal(blocked.playing,false);assert.equal(blocked.attack,false);
      assert.equal(blocked.sink_phase,1);assert.equal(blocked.sink_y,settled.sink_y);
      await tapNative(page,cdp,'m02_lod6',touch);
      const wreckLow=await wait(page,()=>window.__tarvokaM02Entry?.lod===6);
      assert.notEqual(wreckLow.actor,settled.actor);assert.equal(wreckLow.stage,4);assert.equal(wreckLow.sink_phase,1);assert.equal(wreckLow.sink_y,settled.sink_y);
      await tapNative(page,cdp,'m02_lod13',touch);
      const wreckHigh=await wait(page,()=>window.__tarvokaM02Entry?.lod===13);
      assert.notEqual(wreckHigh.actor,wreckLow.actor);assert.equal(wreckHigh.stage,4);assert.equal(wreckHigh.sink_phase,1);assert.equal(wreckHigh.sink_y,settled.sink_y);
      await tapNative(page,cdp,'damage_0',touch);
      const repaired=await wait(page,()=>window.__tarvokaM02Entry?.stage===0&&!window.__tarvokaM02Entry?.playing);
      assert.equal(repaired.sink_phase,0);assert.equal(repaired.wake,false);assert.equal(repaired.foam,false);assert.equal(repaired.sink_y,0);
      frames.restored=await capture(page,alias+'-restored');
      await audioBegin();await page.waitForTimeout(450);await audioEnd('restored-idle',false,true);
      assert.notEqual(frames.idle.viewport,frames.sink.viewport,'sinking must alter real model pixels');
      const pixelProof={};
      for(const [action,first,second] of [
        ['move','idle','move'],['attack','idle','attack'],['impact','idle','impact'],
        ['damage3','damage2','damage3'],['sink','damage3','sink'],['restoration','sink','restored']
      ]){
        const proof=rasterChange(rasterEvidence.get(alias+'-'+first),rasterEvidence.get(alias+'-'+second));
        assert(proof.changed_pixels>=35,action+' has insufficient real viewport pixel changes: '+proof.changed_pixels);
        if(action==='damage3') assert(proof.warm_changed_pixels>=20,'D3 must reveal actual warm changed pixels');
        pixelProof[action]=proof;
      }
      rasterEvidence.clear();
      assert.deepEqual(errors,[]);
      reports.push({alias,width,height,touch,entry,render,transfer,low,high,damage2,damage3,sink,settled,stopped,blocked,wreckLow,wreckHigh,repaired,frames,pixelProof,audio,audio_hashes,catalog_link:target});
      await cdp.detach();await page.close();
      }catch(error){
        await saveFailure(page,'assertion',JSON.stringify({error:String(error),errors}));
        throw error;
      }
    }
  }finally{await browser.close();}
  fs.writeFileSync(path.join(out,'receipt.json'),JSON.stringify({manifest,reports,tapTrace,audioOnly},null,2));
  console.log(audioOnly?'PASS M02 WEB AUDIO: exact shared bundle, native desktop/touch actions, nonzero destination signal and motor silence':'PASS M02 REAL SHARED WEBGL: exact bundle, native desktop/touch controls, reversible naval FX');
})().catch(e=>{console.error(e);process.exitCode=1;});
