// Black-box public Studio test: no deep-link selection, no injected Godot commands.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const crypto=require('node:crypto');
const base='https://edwinrodri12.github.io/Tarvoka/';
const out='build/qa/a08-public-selector';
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
  const expectedRevision=process.env.A08_EXPECTED_REVISION;
  const expectedModel=process.env.A08_EXPECTED_MODEL;
  need(/^[0-9]+(?:\.[0-9]+)+$/.test(expectedRevision||''),'Missing reviewed revision');
  need(/^[0-9a-f]{64}$/.test(expectedModel||''),'Missing reviewed source digest');
  need(manifest.a08==='V'+expectedRevision+' EN REVISION','A08 absent/stale in live manifest');
  need(/^[0-9a-f]{40}$/.test(manifest.source_commit)&&/^[0-9a-f]{64}$/.test(manifest.bundle_sha256),'invalid source identity');
  const publishedCommit=process.env.A08_EXPECTED_PUBLIC_COMMIT;
  if(publishedCommit)need(manifest.source_commit===publishedCommit,'live deployment is not the triggering commit; do not certify a different build');
  // Expected identity is independently derived from a reviewed Git source.
  // Never take the expected hash or revision from the live manifest itself.
  need(manifest.a08_source_sha256===expectedModel,'current A08 source differs from integrated candidate; audit fresh version instead');
  const url=new URL(base);
  url.searchParams.set('rev',manifest.source_commit);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try{
    const ctx=await browser.newContext({viewport:{width:1280,height:720},deviceScaleFactor:1});
    // Use the published deep link ONLY as a read-only image reference in a
    // separate page; the test page always starts with no unidad query.
    const reference=await ctx.newPage();
    const direct=new URL(url);
    direct.searchParams.set('unidad','a08');
    await reference.goto(direct.href,{waitUntil:'domcontentloaded',timeout:90000});
    await reference.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
    const directInfo=await reference.evaluate(()=>window.__tarvokaA08Entry);
    need(directInfo.revision===expectedRevision&&directInfo.same_selector===true&&directInfo.lod===13&&directInfo.stage===0,'direct reference is not the reviewed model');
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
    // Archived real public framebuffer from 47042415494 (15689696315):
    // at 1280x720 the model picker opens at (1140,138); its A08 row,
    // immediately following M01, is centered at (1035,676).
    // Use actual pointer input instead of End/Up; Godot PopupMenu keyboard
    // focus was not established by the original test. Fail if layout moves.
    need(rect.width===1280&&rect.height===720,'catalog viewport layout changed');
    await page.mouse.click(rect.x+1140,rect.y+138);
    await page.waitForTimeout(500);
    const open=await capture(page,'catalog-open');
    const changed=delta(initial,open);
    need(changed>10000,'model popup did not open');
    // Pointer lands on the real menu row, above the HTML footer at y691.
    await page.mouse.move(rect.x+1035,rect.y+676);
    await page.waitForTimeout(200);
    await capture(page,'catalog-hover-a08');
    await page.mouse.click(rect.x+1035,rect.y+676);
    await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber'&&window.__tarvokaA08Entry?.same_selector===true,null,{timeout:25000});
    const info=await page.evaluate(()=>window.__tarvokaA08Entry);
    const success={picker:[1140,138],row:[1035,676],changed,info};
    // Record the native receipt and the actual visible result, with no
    // unidad query or JS calls mutating the model selection.
    fs.writeFileSync(out+'/attempts.json',JSON.stringify([success],null,2));
    need(success.changed>1000,'no visible popup change');
    need(success.info.revision===expectedRevision&&success.info.lod===13&&success.info.stage===0&&success.info.visible_meshes>=20,'wrong native selection');
    need(info.transparent===0&&info.factions===8&&info.damage_states===5&&info.triangles>=500,'incomplete model or controls');
    need(info.width_ratio>0&&info.width_ratio<=0.84&&info.height_ratio>0&&info.height_ratio<=0.80,'invalid framing');
    need(!new URL(page.url()).searchParams.has('unidad'),'unexpected alias navigation');
    const chosen=await capture(page,'catalog-selected-a08');
    need(delta(initial,chosen)>1000,'selector did not change frame');
    need(errors.length===0,errors.join('\n'));
    const hashes={};
    for(const name of ['catalog-default','catalog-open','catalog-selected-a08','a08-reference'])
      hashes[name]=crypto.createHash('sha256').update(fs.readFileSync(out+'/'+name+'.png')).digest('hex');
    fs.writeFileSync(out+'/catalog-report.json',JSON.stringify({manifest,reviewedSource:process.env.A08_REVIEWED_SOURCE,expectedRevision,expectedModel,directInfo,selection:success,defaultUrl:url.href,actualUrl:page.url(),hashes,referencePixelDifference:delta(ref,chosen),errors},null,2));
    console.log('PASS A08 PUBLIC NATIVE CATALOG SELECTION',JSON.stringify(success));
    await ctx.close();
  }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1});
