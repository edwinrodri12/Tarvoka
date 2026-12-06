const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const fs=require('node:fs');
(async()=>{
  const base=process.env.A08_STUDIO_BASE||'http://127.0.0.1:8129/';
  const out=process.env.A08_EVIDENCE_DIR||'build/qa/a08-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.A08_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^V[0-9.]+ EN REVISION$/.test(manifest.a08||''))throw Error('Missing A08 manifest');
  if(!/^[0-9a-f]{64}$/.test(manifest.a08_source_sha256||''))throw Error('Missing model digest');
  if(process.env.EXPECTED_A08&&manifest.a08!==process.env.EXPECTED_A08)throw Error('Wrong A08 revision');
  if(process.env.EXPECTED_A08_SOURCE&&manifest.a08_source_sha256!==process.env.EXPECTED_A08_SOURCE)throw Error('Wrong A08 model digest');
  const finish=manifest.a08_finish_source_sha256;
  if(finish!==undefined&&!/^[0-9a-f]{64}$/.test(finish))throw Error('Invalid A08 finish digest');
  if(process.env.EXPECTED_A08_FINISH&&finish!==process.env.EXPECTED_A08_FINISH)throw Error('Wrong A08 finish digest');
  const revision=manifest.a08.split(' ')[0].slice(1);
  const manifestUrl=new URL('studio-version.json',base);
  manifestUrl.searchParams.set('rev',manifest.source_commit);
  const res=await fetch(manifestUrl,{headers:{'Cache-Control':'no-cache'}});
  if(!res.ok)throw Error('Manifest HTTP '+res.status);
  const served=await res.json();
  for(const key of ['source_commit','bundle_sha256','a08','a08_source_sha256','a08_finish_source_sha256'])
    if(served[key]!==manifest[key])throw Error('Wrong served '+key);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      const url=new URL(base);
      url.searchParams.set('unidad',alias);
      url.searchParams.set('rev',manifest.source_commit);
      await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const info=await page.evaluate(()=>window.__tarvokaA08Entry);
      if(info.revision!==revision||!info.same_selector||info.lod!==13||info.stage!==0||info.factions!==8||info.damage_states!==5||info.visible_meshes<20||info.triangles<500||info.transparent!==0||info.width_ratio>0.84||info.height_ratio>0.80)throw Error(JSON.stringify(info));
      for(const a of ['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop'])if(!info.actions.includes(a))throw Error('Missing '+a);
      const menu=page.locator('#tarvoka-a02-compact-nav');
      await menu.locator('summary').click();
      if(!(await menu.locator('a[href="?unidad=a08"]').isVisible()))throw Error('Missing shared A08 link');
      await menu.locator('summary').click();
      await page.waitForTimeout(1000);
      const canvas=page.locator('canvas').first();
      if(!(await canvas.isVisible()))throw Error('Missing actual Godot canvas');
      const shot=await page.screenshot({path:out+'/a08-'+alias+'.png'});
      const {PNG}=require(process.cwd()+'/node_modules/pngjs');
      const png=PNG.sync.read(shot);
      if(png.width!==width||png.height!==height)throw Error('Wrong screenshot dimensions');
      if(errors.length)throw Error(errors.join('\n'));
      reports.push({alias,width,height,url:page.url(),info,errors});
      await page.close();
    }
    fs.writeFileSync(out+'/report.json',JSON.stringify({manifest,served,base,reports},null,2));
    console.log('PASS A08 REAL UNIFIED WEBGL',revision);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
