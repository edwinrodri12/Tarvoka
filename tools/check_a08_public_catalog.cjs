// Black-box public Studio test: no deep-link selection, no injected Godot commands.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const crypto=require('node:crypto');
const base='https://edwinrodri12.github.io/Tarvoka/';
const out='build/qa/a08-public-selector';
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const need=(v,m)=>{if(!v)throw Error(m)};
async function capture(page,name){return PNG.sync.read(await page.screenshot({path:out+'/'+name+'.png'}))}
function delta(a,b){
  need(a.width===b.width&&a.height===b.height,'viewport changed');
  let n=0;
  for(let i=0;i<a.data.length;i+=4)if(Math.max(Math.abs(a.data[i]-b.data[i]),Math.abs(a.data[i+1]-b.data[i+1]),Math.abs(a.data[i+2]-b.data[i+2]))>18)n++;
  return n;
}
(async()=>{
  fs.mkdirSync(out,{recursive:true});
  const manifestResponse=await fetch(new URL('studio-version.json?qa='+Date.now(),base),{headers:{'Cache-Control':'no-cache'}});
  need(manifestResponse.ok,'manifest not public');
  const manifest=await manifestResponse.json();
  need(/^V1\.6 EN REVISION$/.test(manifest.a08),'A08 absent/stale in live manifest');
  need(/^[0-9a-f]{40}$/.test(manifest.source_commit)&&/^[0-9a-f]{64}$/.test(manifest.bundle_sha256),'invalid source identity');
  const expected=JSON.parse(fs.readFileSync('/tmp/a08-public-proof/browser/studio-version.json','utf8'));
  need(manifest.a08_source_sha256===expected.a08_source_sha256,'current A08 source differs from integrated candidate; audit fresh version instead');
  const url=new URL(base);
  url.searchParams.set('rev',manifest.source_commit);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const attempts=[];
  try{
    const ctx=await browser.newContext({viewport:{width:1280,height:720},deviceScaleFactor:1});
    // Use the published deep link ONLY as a read-only image reference in a
    // separate page; the test page always starts with no unidad query.
    const reference=await ctx.newPage();
    const direct=new URL(url);
    direct.searchParams.set('unidad','a08');
    await reference.goto(direct.href,{waitUntil:'domcontentloaded',timeout:90000});
    await reference.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
    const ref=await capture(reference,'a08-reference');
    await reference.close();
    const page=await ctx.newPage();
    const errors=[];
    page.on('pageerror',e=>errors.push(String(e)));
    page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
    await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:90000});
    const canvas=page.locator('canvas').first();
    await canvas.waitFor({state:'visible',timeout:180000});
    // The native scene is asynchronous. Allow the visible canvas to settle;
    // no navigation alias is present and no runtime selection is injected.
    await page.waitForTimeout(12000);
    const initial=await capture(page,'catalog-default');
    need(!(await page.evaluate(()=>window.__tarvokaA08Entry?.role==='bomber')),'default unexpectedly preselected A08');
    const rect=await canvas.boundingBox();
    need(rect&&rect.width>500&&rect.height>300,'missing canvas rect');
    // Sidebar is 306 logical px, title/overview, category then actual role
    // OptionButton. Search bounded centers; require a native popup and
    // successful actual A08 receipt, not just screenshot differences.
    const s=rect.height/720;
    const x=rect.x+rect.width-140*s;
    let success=null;
    for(const logicalY of [138,146,122,158,170,110,182,194]){
      await page.mouse.click(x,rect.y+logicalY*s);
      await page.waitForTimeout(400);
      const open=await capture(page,'attempt-'+logicalY+'-popup');
      const changed=delta(initial,open);
      await page.keyboard.press('End');
      await page.keyboard.press('ArrowUp');
      await page.keyboard.press('Enter');
      await page.waitForTimeout(800);
      let info=await page.evaluate(()=>window.__tarvokaA08Entry||null);
      attempts.push({logicalY,changed,role:info?.role||null});
      if(info?.role==='bomber'&&info.same_selector===true){
        success={logicalY,changed,info};
        fs.copyFileSync(out+'/attempt-'+logicalY+'-popup.png',out+'/catalog-open.png');
        break;
      }
      await page.keyboard.press('Escape');
      // Restore initial scene for every independent attempt. Browser cache
      // reuses the native package; still start without a unidad query.
      await page.reload({waitUntil:'domcontentloaded',timeout:90000});
      await canvas.waitFor({state:'visible',timeout:180000});
      await page.waitForTimeout(5500);
    }
    fs.writeFileSync(out+'/attempts.json',JSON.stringify(attempts,null,2));
    need(success,'Could not select A08 through actual native catalog; inspect attempts');
    need(success.changed>1000,'no visible popup change');
    need(success.info.revision==='1.6'&&success.info.lod===13&&success.info.stage===0&&success.info.visible_meshes>=20,'wrong native selection');
    need(!new URL(page.url()).searchParams.has('unidad'),'unexpected alias navigation');
    const chosen=await capture(page,'catalog-selected-a08');
    need(delta(initial,chosen)>1000,'selector did not change frame');
    need(errors.length===0,errors.join('\n'));
    const hashes={};
    for(const name of ['catalog-default','catalog-open','catalog-selected-a08','a08-reference'])
      hashes[name]=crypto.createHash('sha256').update(fs.readFileSync(out+'/'+name+'.png')).digest('hex');
    fs.writeFileSync(out+'/catalog-report.json',JSON.stringify({manifest,selection:success,defaultUrl:url.href,actualUrl:page.url(),hashes,referencePixelDifference:delta(ref,chosen),errors},null,2));
    console.log('PASS A08 PUBLIC NATIVE CATALOG SELECTION',JSON.stringify(success));
    await ctx.close();
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
