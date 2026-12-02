'use strict';
// Identical browser test is archived at build time and replayed after Pages deployment.
const {chromium}=require(process.cwd()+'/node_modules/playwright-core');
const {PNG}=require(process.cwd()+'/node_modules/pngjs');
const fs=require('node:fs');
const path=require('node:path');
const crypto=require('node:crypto');
const hash=data=>crypto.createHash('sha256').update(data).digest('hex');
(async()=>{
  const base=process.env.M01_STUDIO_BASE||'http://127.0.0.1:8126/';
  const out=process.env.M01_EVIDENCE_DIR||'build/qa/patrol-browser';
  fs.mkdirSync(out,{recursive:true});
  const studioManifest=JSON.parse(fs.readFileSync(process.env.M01_MANIFEST||'build/web/studio-version.json','utf8'));
  const identityFields=['source_commit','bundle_sha256','patrol','patrol_source_sha256','patrol_entry','patrol_status'];
  if(!/^V[0-9]+\.[0-9]+$/.test(studioManifest.patrol)||studioManifest.patrol_entry!=='?unidad=patrol'||studioManifest.patrol_status!=='EN REVISION'||
     !/^[a-f0-9]{40}$/.test(studioManifest.source_commit)||!(/^[a-f0-9]{64}$/.test(studioManifest.bundle_sha256))||!(/^[a-f0-9]{64}$/.test(studioManifest.patrol_source_sha256)))
    throw Error('Invalid M01 expected identity');
  for(const [env,key] of [['EXPECTED_M01','patrol'],['EXPECTED_SOURCE','source_commit'],['EXPECTED_BUNDLE','bundle_sha256'],['EXPECTED_PATROL_SOURCE','patrol_source_sha256']])
    if(process.env[env]&&process.env[env]!==studioManifest[key])throw Error('M01 expected identity mismatch: '+key);
  const identity=Object.fromEntries(identityFields.map(key=>[key,studioManifest[key]]));
  const entryURL=(alias,stage)=>{
    const url=new URL(base);
    url.searchParams.set('unidad',alias);
    url.searchParams.set('rev',studioManifest.source_commit);
    if(stage)url.searchParams.set('dano',String(stage));
    return url.href;
  };
  // Record the final browser URL, never a caller-supplied URL that could
  // hide an unexpected redirect to a different origin or stale alias.
  const exactNavigation=(actual,expected)=>{
    const a=new URL(actual),e=new URL(expected);
    a.searchParams.sort(); e.searchParams.sort();
    if(a.href!==e.href)throw Error('Unexpected M01 navigation: '+a.href);
    return actual;
  };
  const checkFrame=info=>{
    const f=info.framing||{};
    const ratios=[f.width_ratio,f.height_ratio,f.center_x_ratio,f.center_y_ratio];
    if(!ratios.every(Number.isFinite)||!(f.viewport_width>0)||!(f.viewport_height>0)||f.zoom!==1||f.underwater!==false||
       f.width_ratio<=0||f.height_ratio<=0||f.width_ratio>0.88||f.height_ratio>0.82||
       Math.max(f.width_ratio,f.height_ratio)<0.69||Math.abs(f.center_x_ratio)>0.035||Math.abs(f.center_y_ratio)>0.035)
      throw Error('M01 unsafe or undersized actual frame: '+JSON.stringify(f));
  };
  const checkCompactPanel=info=>{
    const panel=info.compact_panel||{};
    if(panel.state_row!==true||panel.same_height!==true||panel.quick_actions!==2||
       !Number.isFinite(panel.min_visible_ratio)||panel.min_visible_ratio<0.97||
       !Number.isFinite(panel.min_touch_height)||panel.min_touch_height<44)
      throw Error("M01 quick actions clipped or undersized: "+JSON.stringify(panel));
  };
  const browser=await chromium.launch({headless:true,executablePath:'/usr/bin/google-chrome',
    args:['--no-sandbox','--disable-dev-shm-usage','--enable-webgl','--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']});
  try {
    const patrolReports=[];
    const patrolDamageReports=[];
    for(const [width,height] of [[1280,720],[844,390]]){
      const page=await browser.newPage({viewport:{width,height},deviceScaleFactor:1});
      const errors=[];
      page.on('pageerror',e=>errors.push(String(e)));
      page.on('console',m=>{if(/SCRIPT ERROR:|Parse Error:|Could not create render|Shader compilation failed|Shader error/.test(m.text())) errors.push(m.text());});
      // Exercise the canonical and short-code links in the SAME native studio.
      const patrolAlias=width===1280?'patrol':'m01';
      const manifestURL=new URL('studio-version.json',base);
      manifestURL.searchParams.set('rev',studioManifest.source_commit);
      const served=await page.request.get(manifestURL.href,{headers:{'Cache-Control':'no-cache'},timeout:45000});
      if(!served.ok())throw Error('M01 served manifest HTTP '+served.status());
      exactNavigation(served.url(),manifestURL.href);
      const actualManifest=await served.json();
      for(const key of identityFields)
        if(actualManifest[key]!==studioManifest[key])throw Error('M01 served manifest differs: '+key);
      const entry=entryURL(patrolAlias,0);
      await page.goto(entry,{waitUntil:'domcontentloaded',timeout:60000});
      if(!(await page.content()).includes(studioManifest.source_commit.slice(0,12)))
        throw Error('M01 served HTML source differs');
      await page.waitForFunction(()=>window.__tarvokaPatrolEntry!==undefined,null,{timeout:180000});
      const info=await page.evaluate(()=>window.__tarvokaPatrolEntry);
      if(info.role!=='patrol'||'V'+info.revision!==studioManifest.patrol||info.lod!==13||info.stage!==0||
          info.factions!==9||info.damage_states!==5||!info.controls_visible||!info.water_visible||
          !info.controls_in_quick_panel||!info.generic_animation_hidden||!info.generic_faction_hidden||
          info.visible_smoke!==0||info.visible_fire!==0||info.unexpected_alpha!==0)
        throw Error('Incorrect native patrol entry: '+JSON.stringify(info));
      checkFrame(info);
      checkCompactPanel(info);
      if(['1.20','1.21'].includes(info.revision)&&(info.soft_smoke!==2||info.visible_soft_smoke!==0))throw Error('M01 D0 intentional shader inventory');
      const menu=page.locator('#tarvoka-a02-compact-nav');
      const summary=menu.locator('summary');
      if(await menu.count()!==1||!(await summary.isVisible())||await menu.getAttribute('open')!==null)
        throw Error('Patrol compact menu missing');
      await summary.click();
      const patrolLink=menu.locator('#tarvoka-engineer-build a[href="?unidad=patrol"]');
      if(!(await patrolLink.isVisible())||(await patrolLink.innerText())!=='M01 Patrullero '+studioManifest.patrol)
        throw Error('Patrol accessible navigation link/version missing');
      await summary.click();
      if(await menu.getAttribute('open')!==null||await patrolLink.isVisible())
        throw Error('M01 compact menu did not close');
      await page.waitForTimeout(1200);
      const shot=await page.screenshot({path:path.join(out,'patrol-'+width+'.png')});
      const png=PNG.sync.read(shot);
      if(png.width!==width||png.height!==height)throw Error('Wrong patrol screenshot size');
      if(errors.length)throw Error(errors.join('\n'));
      patrolReports.push({width,height,info,errors:[...errors],identity,entry_url:exactNavigation(page.url(),entry),png_sha256:hash(shot)});
      const damageEntry=entryURL('patrol',3);
      await page.goto(damageEntry,{waitUntil:'domcontentloaded',timeout:60000});
      if(!(await page.content()).includes(studioManifest.source_commit.slice(0,12)))
        throw Error('M01 D3 served HTML source differs');
      await page.waitForFunction(()=>window.__tarvokaPatrolEntry?.stage===3,null,{timeout:180000});
      const damage=await page.evaluate(()=>window.__tarvokaPatrolEntry);
      if(damage.role!=='patrol'||'V'+damage.revision!==studioManifest.patrol||damage.lod!==13||damage.stage!==3||
          damage.visible_smoke!==(['1.18','1.19','1.20','1.21'].includes(damage.revision)?2:6)||damage.visible_fire!==6||damage.unexpected_alpha!==0||
          damage.factions!==9||damage.damage_states!==5||!damage.controls_visible||!damage.water_visible||
          !damage.controls_in_quick_panel||!damage.generic_animation_hidden||!damage.generic_faction_hidden)
        throw Error('Incorrect native patrol damage: '+JSON.stringify(damage));
      checkFrame(damage);
      checkCompactPanel(damage);
      if(['1.20','1.21'].includes(damage.revision)&&(damage.soft_smoke!==2||damage.visible_soft_smoke!==2))throw Error('M01 D3 intentional shader inventory');
      await page.waitForTimeout(1200);
      const damageShot=await page.screenshot({path:path.join(out,'patrol-'+width+'-D3.png')});
      const damagePng=PNG.sync.read(damageShot);
      if(damagePng.width!==width||damagePng.height!==height)throw Error('Wrong patrol damage screenshot size');
      if(errors.length)throw Error(errors.join('\n'));
      if(hash(shot)===hash(damageShot))throw Error('M01 D0 and D3 screenshots identical');
      patrolDamageReports.push({width,height,info:damage,errors:[...errors],identity,entry_url:exactNavigation(page.url(),damageEntry),png_sha256:hash(damageShot)});
      await page.close();
    }
    fs.writeFileSync(path.join(out,'report.json'),JSON.stringify(patrolReports,null,2));
    fs.writeFileSync(path.join(out,'damage-report.json'),JSON.stringify(patrolDamageReports,null,2));
    console.log('PASS M01 REAL WEBGL',base,studioManifest.patrol,studioManifest.source_commit);
  } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
