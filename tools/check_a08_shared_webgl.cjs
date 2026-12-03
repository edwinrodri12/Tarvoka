const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const fs=require('node:fs');
(async()=>{
  const manifest=JSON.parse(fs.readFileSync('build/web/studio-version.json','utf8'));
  const revision=manifest.a08?.split(' ')[0].slice(1);
  if(!revision)throw Error('Missing A08 manifest');
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [alias,width,height] of [['a08',1280,720],['bombardero',844,390]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render/.test(m.text()))errors.push(m.text());});
      await page.goto('http://127.0.0.1:8129/?unidad='+alias,{waitUntil:'domcontentloaded',timeout:60000});
      await page.waitForFunction(()=>window.__tarvokaA08Entry?.role==='bomber',null,{timeout:180000});
      const info=await page.evaluate(()=>window.__tarvokaA08Entry);
      if(info.revision!==revision||!info.same_selector||info.lod!==13||info.stage!==0||info.factions!==8||info.damage_states!==5||info.visible_meshes<20||info.triangles<500||info.transparent!==0||info.width_ratio>0.84||info.height_ratio>0.80)throw Error(JSON.stringify(info));
      for(const a of ['a08_move','a08_attack','a08_impact','a08_lod6','a08_lod8','a08_lod13','damage_4','stop'])if(!info.actions.includes(a))throw Error('Missing '+a);
      const menu=page.locator('#tarvoka-a02-compact-nav');
      await menu.locator('summary').click();
      if(!(await menu.locator('a[href="?unidad=a08"]').isVisible()))throw Error('Missing shared A08 link');
      await menu.locator('summary').click();
      await page.screenshot({path:'build/qa/a08-browser/a08-'+alias+'.png'});
      if(errors.length)throw Error(errors.join('\n'));
      reports.push({alias,width,height,info});
      await page.close();
    }
    fs.writeFileSync('build/qa/a08-browser/report.json',JSON.stringify(reports,null,2));
    console.log('PASS A08 REAL UNIFIED WEBGL',revision);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
