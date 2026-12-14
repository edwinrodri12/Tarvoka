'use strict';
// Browser-only regression against an already exported, audited Godot PCK.
// It never invokes Godot actions through JavaScript; the snapshots are
// read-only evidence and input goes through the actual canvas/keyboard.
const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const manifestPath=process.env.NAVAL_MANIFEST||'build/web/studio-version.json';
const base=process.env.NAVAL_BASE||'http://127.0.0.1:8127/';
const out=process.env.NAVAL_EVIDENCE||'build/qa/three-naval-roundtrip';
const validId=x=>typeof x==='string'&&/^[0-9]+$/.test(x);
function selector(s){
  assert(s&&Number.isInteger(s.selected)&&Number.isInteger(s.items)&&s.items>0);
  assert(s.selected>=0&&s.selected<s.items&&Number.isInteger(s.frigate_index)&&s.frigate_index>=0&&s.frigate_index<s.items);
  assert(validId(s.model_id)&&validId(s.viewport_id)&&s.same_viewport===true);
  assert(Number.isFinite(s.picker_x)&&s.picker_x>0&&s.picker_x<1&&Number.isFinite(s.picker_y)&&s.picker_y>0&&s.picker_y<1);
  return s;
}
function transition(before,after,target,role){
  selector(before);selector(after);
  assert.equal(after.selected,target);
  assert.equal(after.role,role);
  assert.equal(after.menu_open,false);
  assert.notEqual(after.model_id,before.model_id);
  assert.equal(after.viewport_id,before.viewport_id);
  assert.equal(after.items,before.items);
  assert.equal(after.frigate,role==='m04_frigate');
  if(role!=='m04_frigate')assert(!after.model,'previous M04 model receipt leaked');
}
function selfTest(){
  const b={selected:30,items:31,frigate_index:30,model_id:'123',viewport_id:'999',same_viewport:true,picker_x:.8,picker_y:.2,role:'m04_frigate',frigate:true,menu_open:false};
  const a={...b,selected:25,model_id:'124',role:'submarine',frigate:false};
  transition(b,a,25,'submarine');
  for(const bad of [{selected:26},{role:'m08_usv'},{menu_open:true},{model_id:'123'},{viewport_id:'1000'},{items:32},{same_viewport:false},{frigate:true},{model:{stage:3}}])assert.throws(()=>transition(b,{...a,...bad},25,'submarine'));
  console.log('PASS three-unit roundtrip receipt fixtures: 9 invalid transitions rejected');
}
async function choose(page,target,role){
  const before=selector(await page.evaluate(()=>window.__tarvokaM04Selector));
  assert.equal(before.menu_open,false);assert(Number.isInteger(target)&&target>=0&&target<before.items);
  const box=await page.locator('#canvas').boundingBox();
  assert(box&&box.width>0&&box.height>0);
  await page.mouse.click(box.x+box.width*before.picker_x,box.y+box.height*before.picker_y);
  await page.waitForFunction(()=>window.__tarvokaM04Selector?.menu_open===true,null,{timeout:15000});
  let current=await page.evaluate(()=>window.__tarvokaM04Selector),focus=[current.focused];
  for(let n=0;current.focused!==target&&n<before.items+2;n++){
    const prior=current.focused;
    await page.keyboard.press(prior<0||prior<target?'ArrowDown':'ArrowUp');
    await page.waitForFunction(last=>window.__tarvokaM04Selector?.menu_open===true&&window.__tarvokaM04Selector.focused!==last,prior,{timeout:10000});
    current=await page.evaluate(()=>window.__tarvokaM04Selector);focus.push(current.focused);
  }
  assert.equal(current.focused,target);
  await page.keyboard.press('Enter');
  await page.waitForFunction(({target,role,id})=>{
    const s=window.__tarvokaM04Selector;return s&&!s.menu_open&&s.selected===target&&s.role===role&&s.model_id!==id;
  },{target,role,id:before.model_id},{timeout:30000});
  const after=await page.evaluate(()=>window.__tarvokaM04Selector);
  transition(before,after,target,role);
  return {before,after,focus};
}
async function main(){
  selfTest();
  const {chromium}=require(process.cwd()+'/node_modules/playwright-core'),{PNG}=require(process.cwd()+'/node_modules/pngjs');
  const m=JSON.parse(fs.readFileSync(manifestPath,'utf8'));
  assert.equal(m.source_commit,process.env.EXPECTED_SOURCE);
  assert.equal(m.m04_revision,'V1.3');assert.equal(m.m06_revision,'1.5.8');assert.equal(m.m08_revision,'V1.5');
  assert.equal(m.status,'isolated-preview-not-deployed');
  assert(/^[a-f0-9]{64}$/.test(m.bundle_sha256));
  assert.equal(sha(fs.readFileSync(path.join(path.dirname(manifestPath),'index.pck'))),m.bundle_sha256);
  const manifestURL=new URL('studio-version.json',base);
  assert.deepEqual(await (await fetch(manifestURL)).json(),m);
  const response=await fetch(new URL('index.pck',base));
  assert(response.ok&&response.body);
  const digest=crypto.createHash('sha256');let size=0;
  for await(const chunk of response.body){size+=chunk.length;assert(size<=512*1024*1024);digest.update(chunk);}
  assert.equal(digest.digest('hex'),m.bundle_sha256);
  fs.mkdirSync(out,{recursive:true});
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height] of [[1280,720],[844,390]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',msg=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(msg.text()))errors.push(msg.text());});
      const url=(role,qa,stage)=>{const u=new URL(base);for(const [k,v] of Object.entries({unidad:role,rev:m.source_commit,dano:String(stage),[qa]:'1'}))u.searchParams.set(k,v);return u.href;};
      // Derive M08's real index from its own direct native selector receipt.
      await page.goto(url('m08','m08_qa',0),{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaM08Selector?.usv===true,null,{timeout:180000});
      const drone=await page.evaluate(()=>window.__tarvokaM08Selector);
      assert(drone.same_viewport&&drone.selected===drone.usv_index&&Number.isInteger(drone.usv_index));
      await page.goto(url('m04','m04_qa',3),{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaM04Selector?.model?.stage===3,null,{timeout:180000});
      const first=selector(await page.evaluate(()=>window.__tarvokaM04Selector));
      assert.equal(first.role,'m04_frigate');assert.equal(first.selected,first.frigate_index);assert.equal(first.items,drone.items);
      assert.equal(first.frigate_index,drone.usv_index+1,'preserved additive order');
      const captures=[];
      async function shot(label){
        await page.waitForTimeout(450);
        const data=await page.screenshot({path:path.join(out,width+'-'+label+'.png')});
        const png=PNG.sync.read(data);assert.equal(png.width,width);assert.equal(png.height,height);
        const rgb=Buffer.alloc(width*height*3);let j=0;
        for(let i=0;i<png.data.length;i+=4){assert.equal(png.data[i+3],255);rgb[j++]=png.data[i];rgb[j++]=png.data[i+1];rgb[j++]=png.data[i+2];}
        const colors=new Set();for(let i=0;i<rgb.length;i+=3*17)colors.add(rgb.readUIntBE(i,3));
        assert(colors.size>=16,'blank framebuffer');captures.push({label,png:sha(data),rgb:sha(rgb)});
      }
      await shot('m04-D3');
      // M06 preserves the existing factory role index 25. Confirm its live
      // native actor and controls rather than infer the model from the index.
      const toSub=await choose(page,25,'submarine');
      await page.waitForFunction(()=>window.__tarvokaM06Entry?.native_viewport===true,null,{timeout:30000});
      const sub=await page.evaluate(()=>window.__tarvokaM06Entry);
      assert.equal(sub.role,'submarine');assert.equal(sub.revision,'1.5.8');assert.equal(sub.selector,25);
      assert.equal(sub.actor,toSub.after.model_id);assert.equal(sub.same_selector,true);assert.equal(sub.stage,0);
      assert.equal(sub.playing,false);assert.equal(sub.paused,false);assert(sub.buttons.m06_attack);
      await shot('m06-D0');
      const toDrone=await choose(page,drone.usv_index,'m08_usv');
      await page.waitForFunction(()=>typeof window.__tarvokaM06Entry==='undefined',null,{timeout:10000});
      await shot('m08-return');
      const toFrigate=await choose(page,first.frigate_index,'m04_frigate');
      assert.equal(toFrigate.after.model.stage,0);assert.equal(toFrigate.after.model.revision,'1.3');
      assert.equal(toFrigate.after.model.visible_fire,false);assert.equal(toFrigate.after.model.visible_smoke,false);
      assert.equal(toFrigate.after.model.controls_visible,true);assert.equal(toFrigate.after.model.same_viewport,true);
      await shot('m04-D0');
      assert.equal(new Set(captures.map(x=>x.rgb)).size,4,'all three real roles and healthy return must differ');
      assert.deepEqual(errors,[]);
      reports.push({width,height,source_commit:m.source_commit,bundle_sha256:m.bundle_sha256,viewport:first.viewport_id,
        route:['m04_frigate','submarine','m08_usv','m04_frigate'],transitions:[toSub,toDrone,toFrigate],captures,
        input:'actual canvas mouse and keyboard in desktop and landscape viewport'});
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2)+'\n');
    console.log('PASS three naval native selector roundtrip: one viewport, released actor, no stale submarine receipt, healthy M04 return');
  }finally{await browser.close();}
}
if(require.main===module){if(process.argv.includes('--self-test'))selfTest();else main().catch(e=>{console.error(e);process.exitCode=1;});}
module.exports={selector,transition,selfTest};
