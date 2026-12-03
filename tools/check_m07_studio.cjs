'use strict';
// Native M07 candidate smoke test in the existing Godot WebGL export.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const sha=data=>crypto.createHash('sha256').update(data).digest('hex');
(async()=>{
  const base=process.env.M07_STUDIO_BASE||'http://127.0.0.1:8127/';
  const out=process.env.M07_EVIDENCE_DIR||'build/qa/m07-browser';
  fs.mkdirSync(out,{recursive:true});
  const manifest=JSON.parse(fs.readFileSync(process.env.M07_MANIFEST||'build/web/studio-version.json','utf8'));
  if(!/^[a-f0-9]{40}$/.test(manifest.source_commit)||!(/^[a-f0-9]{64}$/.test(manifest.bundle_sha256)))
    throw Error('M07 missing shared source/bundle identity');
  if(process.env.EXPECTED_SOURCE&&process.env.EXPECTED_SOURCE!==manifest.source_commit)
    throw Error('M07 source identity differs');
  if(process.env.EXPECTED_BUNDLE&&process.env.EXPECTED_BUNDLE!==manifest.bundle_sha256)
    throw Error('M07 bundle identity differs');
  const localArtSha=sha(fs.readFileSync(process.env.M07_ART_SOURCE||'scripts/ui/M07LandingShipV1.gd'));
  const localControlsSha=sha(fs.readFileSync(process.env.M07_CONTROLS_SOURCE||'scripts/ui/M07StudioControlsV1.gd'));
  const identity=['source_commit','bundle_sha256','m07','m07_entry','m07_status','m07_source_sha256','m07_controls_sha256'];
  if(!/^V[0-9]+\.[0-9]+$/.test(manifest.m07)||manifest.m07_entry!=='?unidad=m07'||manifest.m07_status!=='EN REVISION'||
    localArtSha!==manifest.m07_source_sha256||localControlsSha!==manifest.m07_controls_sha256)
    throw Error('M07 manifest revision/source mismatch');
  for(const [env,key] of [['EXPECTED_M07','m07'],['EXPECTED_M07_SOURCE','m07_source_sha256'],['EXPECTED_M07_CONTROLS','m07_controls_sha256']])
    if(process.env[env]&&process.env[env]!==manifest[key])throw Error('M07 expected identity mismatch: '+key);
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  const reports=[];
  try{
    for(const [width,height,alias] of [[1280,720,'m07'],[844,390,'landing_ship']]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(m.text()))errors.push(m.text());});
      const manifestURL=new URL('studio-version.json',base);
      manifestURL.searchParams.set('rev',manifest.source_commit);
      const served=await page.request.get(manifestURL.href,{headers:{'Cache-Control':'no-cache'},timeout:45000});
      if(!served.ok())throw Error('M07 served manifest HTTP '+served.status());
      const actual=await served.json();
      for(const key of identity)
        if(actual[key]!==manifest[key])throw Error('M07 served identity differs: '+key);
      const hashes=[];
      for(const stage of [0,3]){
        const url=new URL(base);
        url.searchParams.set('unidad',alias);
        url.searchParams.set('rev',manifest.source_commit);
        url.searchParams.set('dano',String(stage));
        await page.goto(url.href,{waitUntil:'domcontentloaded',timeout:60000});
        await page.waitForFunction(stage=>window.__tarvokaM07Entry?.stage===stage,stage,{timeout:180000});
        const info=await page.evaluate(()=>window.__tarvokaM07Entry);
        if(info.role!=='m07_landing'||'V'+info.revision!==manifest.m07||info.lod!==13||
          info.stage!==stage||!info.same_selector||!info.same_viewport||
          info.factions!==9||info.damage_states!==5||info.lod_states!==3||
          !info.controls_visible||!info.controls_in_quick_panel||
          !info.generic_animation_hidden||!info.generic_faction_hidden||!info.water_visible||
          info.visible_smoke!==(stage===3)||info.visible_fire!==(stage===3)||
          info.unexpected_alpha!==0||!Number.isFinite(info.triangles)||info.triangles<=0||
          info.visible_meshes<=0)
          throw Error('Incorrect real M07 model/controls: '+JSON.stringify(info));
        const panel=info.compact_panel||{};
        if(panel.state_row!==true||panel.quick_actions!==2||panel.min_touch_height<44||
          !Number.isFinite(panel.min_visible_ratio)||panel.min_visible_ratio<0.97||
          !Number.isFinite(info.frame_points)||info.frame_points<=0)
          throw Error('M07 quick controls or camera envelope invalid: '+JSON.stringify(info));
        const nums=[info.width_ratio,info.height_ratio,info.center_x,info.center_y];
        if(!nums.every(Number.isFinite)||info.viewport_width<=0||info.viewport_height<=0||
          info.width_ratio<=0||info.height_ratio<=0||Math.max(info.width_ratio,info.height_ratio)<0.4||info.width_ratio>0.98||info.height_ratio>0.98||
          info.center_x-info.width_ratio/2<0||info.center_x+info.width_ratio/2>1||
          info.center_y-info.height_ratio/2<0||info.center_y+info.height_ratio/2>1)
          throw Error('M07 actual frame clipped: '+JSON.stringify(info));
        if(new URL(page.url()).href!==url.href)throw Error('M07 navigation differs');
        if(!(await page.content()).includes(manifest.source_commit.slice(0,12)))throw Error('M07 served HTML source differs');
        const menu=page.locator('#tarvoka-a02-compact-nav');
        const summary=menu.locator('summary');
        if(await menu.count()!==1||!(await summary.isVisible())||await menu.getAttribute('open')!==null)
          throw Error('M07 compact menu missing');
        await summary.click();
        const entryLink=menu.locator('#tarvoka-engineer-build a[href="?unidad=m07"]');
        if(!(await entryLink.isVisible())||(await entryLink.innerText())!=='M07 Desembarco '+manifest.m07)
          throw Error('M07 versioned navigation link missing');
        await summary.click();
        if(await menu.getAttribute('open')!==null||await entryLink.isVisible())
          throw Error('M07 compact menu did not close');
        await page.waitForTimeout(1000);
        const shot=await page.screenshot({path:path.join(out,'m07-'+width+'-D'+stage+'.png')});
        const png=PNG.sync.read(shot);
        if(png.width!==width||png.height!==height)throw Error('M07 capture dimensions differ');
        if(errors.length)throw Error(errors.join('\n'));
        hashes.push(sha(shot));
        reports.push({width,height,stage,info,errors:[...errors],url:page.url(),source_commit:manifest.source_commit,bundle_sha256:manifest.bundle_sha256,art_sha256:localArtSha,controls_sha256:localControlsSha,png_sha256:sha(shot)});
      }
      if(hashes[0]===hashes[1])throw Error('M07 D0 and D3 screenshots identical');
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(reports,null,2));
    console.log('PASS M07 REAL WEBGL',manifest.source_commit,localArtSha);
  }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
