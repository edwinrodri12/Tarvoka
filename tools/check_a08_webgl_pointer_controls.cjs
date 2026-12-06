// Black-box controls in the actual exported Godot WebGL bundle.
// No injected native commands or synthetic runtime receipts.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const crypto=require('node:crypto');
const need=(v,m)=>{if(!v)throw Error(m)};
const out='build/qa/a08-webgl-pointer';
const sha=b=>crypto.createHash('sha256').update(b).digest('hex');
const modelArea={x:45,y:75,w:875,h:600};
function delta(a,b){
  need(a.width===1280&&a.height===720&&b.width===1280&&b.height===720,'Unexpected viewport');
  let changed=0;
  for(let y=modelArea.y;y<modelArea.y+modelArea.h;y++)
    for(let x=modelArea.x;x<modelArea.x+modelArea.w;x++){
      const i=(y*a.width+x)*4;
      if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>18)changed++;
    }
  return changed;
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const base=process.env.A08_POINTER_BASE||'http://127.0.0.1:8129/';
  const expected=process.env.A08_POINTER_SOURCE;
  const model=process.env.A08_POINTER_MODEL;
  const revision=process.env.A08_POINTER_REVISION;
  need(/^[0-9a-f]{40}$/.test(expected||'')&&/^[0-9a-f]{64}$/.test(model||'')&&/^[0-9.]+$/.test(revision||''),'Missing independent source identity');
  const served=await fetch(new URL('studio-version.json',base));
  need(served.ok,'Missing manifest');
  const manifest=await served.json();
  need(manifest.source_commit===expected&&manifest.a08_source_sha256===model&&manifest.a08==='V'+revision+' EN REVISION','Unexpected exported model');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const hashes={},frames={},receipts={},differences={},errors=[];
  try {
    const page=await browser.newPage({viewport:{width:1280,height:720},deviceScaleFactor:1});
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text())});
    const url=new URL(base);url.searchParams.set('unidad','a08');url.searchParams.set('rev',expected);
    await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:90000});
    const canvas=page.locator('canvas').first();
    await canvas.waitFor({state:'visible',timeout:180000});
    await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
    const rect=await canvas.boundingBox();
    need(rect&&rect.x===0&&rect.y===0&&rect.width===1280&&rect.height===720,'Review real layout before updating coordinates');
    async function receipt(lod,stage){
      await page.waitForFunction(({lod,stage,revision})=>{const v=window.__tarvokaA08Entry;return v?.role==='bomber'&&v.revision===revision&&v.lod===lod&&v.stage===stage&&v.same_selector===true},{lod,stage,revision},{timeout:20000});
      const v=await page.evaluate(()=>window.__tarvokaA08Entry);
      need(v.transparent===0&&v.factions===8&&v.damage_states===5&&v.triangles>0&&v.visible_meshes>0,'Invalid actual model receipt');
      return v;
    }
    async function capture(name){
      const b=await page.screenshot({path:out+'/'+name+'.png'});
      frames[name]=PNG.sync.read(b);hashes[name]=sha(b);return frames[name];
    }
    function compare(a,b,min){let d=delta(frames[a],frames[b]);differences[a+' -> '+b]=d;need(d>=min,'Model-only difference too small: '+a+' -> '+b+' = '+d)}
    async function click(y){await page.mouse.click(1115,y);await page.mouse.move(940,50)}
    // Real archived 1280x720 screenshot from run 47595152251.
    // Buttons: LOD6 y505, LOD8 y552, LOD13 y600, D0 y648, D1 y694.
    // Fail on layout drift; never fall back to invoking GDScript/JS.
    receipts.initial=await receipt(13,0);await page.waitForTimeout(1000);await capture('initial');await capture('initial-repeat');
    need(delta(frames.initial,frames['initial-repeat'])<=100,'Initial viewport is not stable');
    await click(505);receipts.lod6=await receipt(6,0);await capture('lod6');
    await click(552);receipts.lod8=await receipt(8,0);await capture('lod8');
    await click(600);receipts.lod13=await receipt(13,0);await capture('lod13');
    need(receipts.lod6.triangles<receipts.lod8.triangles&&receipts.lod8.triangles<receipts.lod13.triangles,'LOD geometry budget ordering');
    need(receipts.lod13.triangles===receipts.initial.triangles&&receipts.lod13.visible_meshes===receipts.initial.visible_meshes,'High detail did not restore');
    compare('initial','lod6',100);compare('lod6','lod8',100);compare('lod8','lod13',100);
    // Damage buttons do not themselves republish the entry receipt.
    // Rebuild another LOD via actual mouse to prove stage preservation.
    await click(694);await page.waitForTimeout(350);await capture('damage1');
    await click(505);receipts.damage1lod6=await receipt(6,1);await capture('damage1lod6');
    await click(648);await page.waitForTimeout(350);await capture('restored-lod6');
    await click(600);receipts.restored=await receipt(13,0);await capture('restored');
    compare('lod13','damage1',20);compare('lod6','damage1lod6',20);compare('damage1lod6','restored-lod6',20);
    need(delta(frames.lod13,frames.restored)<=100,'D0/LOD13 model did not restore');
    need(errors.length===0,errors.join('\n'));
    fs.writeFileSync(out+'/report.json',JSON.stringify({source:expected,revision,model,manifest,receipts,differences,hashes,errors,modelArea},null,2));
    console.log('PASS A08 WEBGL POINTER CONTROLS',JSON.stringify({receipts,differences}));
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
